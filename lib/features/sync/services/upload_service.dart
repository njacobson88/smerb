import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart' show Value;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../../core/config/environment_config.dart';
import '../../storage/database/database.dart';

/// Service that syncs local data to Firebase
/// A wall-clock budget for one sync stage.
///
/// Every stage drains its queue with `do { batch } while (batch was full)`.
/// Without a budget, a stage whose queue refills as fast as it drains (a
/// screenshot every 3 s vs. ~3 s per upload on a slow network) never exits:
/// the cycle never finishes, the stages after it never run, and the next
/// cycle never starts. Seen in the field 2026-10-21: OCR stopped minutes into
/// every session, HTML snapshots never synced, and completed check-ins took a
/// median 14 h to reach Firestore (the EMA stage only runs at cycle start).
/// Decides when a Storage upload has stalled: no bytes moved for [stall], or
/// the whole thing has run longer than [hardCap]. Replaces the fixed 30 s
/// timeout that cut off slow-but-moving uploads and, worse, let a stuck one
/// hold a sync cycle for the full 30 s (322475615, 2026-11-24: whole browsing
/// sessions with zero pages uploaded). Pure; unit-tested.
class UploadStallDetector {
  UploadStallDetector({
    required DateTime startedAt,
    this.stall = const Duration(seconds: 30),
    this.hardCap = const Duration(minutes: 3),
    this.serverWait = const Duration(seconds: 60),
    this.minBytesPerSecond = 1000,
  })  : _startedAt = startedAt,
        _lastProgressAt = startedAt;

  /// Longest gap between two byte-count increases while the body is still
  /// being handed to the network. Was 10 s (2026-11-24 → 2026-12-21): on a
  /// slow uplink iOS reports the whole body as "sent" the moment it enters
  /// the socket buffer, so no further increase is possible while the bytes
  /// actually drain, and every page over ~140 KB was cancelled and retried
  /// forever (359982605, 750302968; reproduced on a 64 kbps link).
  final Duration stall;
  final Duration hardCap;

  /// Once every byte has been handed off, how long to wait for the server's
  /// response before calling it stalled — at least [serverWait], or the time
  /// the body needs at [minBytesPerSecond], whichever is longer.
  final Duration serverWait;
  final int minBytesPerSecond;

  final DateTime _startedAt;
  DateTime _lastProgressAt;
  int _bytes = 0;
  int? _total;
  int get bytesTransferred => _bytes;

  /// Record a progress snapshot. Only a strictly higher byte count counts.
  void progress(int bytesTransferred, DateTime now, {int? totalBytes}) {
    if (totalBytes != null && totalBytes > 0) _total = totalBytes;
    if (bytesTransferred > _bytes) {
      _bytes = bytesTransferred;
      _lastProgressAt = now;
    }
  }

  bool get _allBytesHandedOff => _total != null && _bytes >= _total!;

  /// Longest any single upload may run. [hardCap] (3 min) for an unknown or
  /// small body; a body that needs longer at [minBytesPerSecond] gets that
  /// long, up to [maxHardCap]. A 320 KB page on a 64 kbps link shared three
  /// ways was still moving when the fixed 3-minute cap cut it (2026-12-21).
  Duration get effectiveHardCap {
    if (_total == null) return hardCap;
    final needed = Duration(seconds: (_total! / minBytesPerSecond).ceil());
    if (needed <= hardCap) return hardCap;
    return needed > maxHardCap ? maxHardCap : needed;
  }

  static const Duration maxHardCap = Duration(minutes: 10);

  /// Non-null when the upload should be cancelled: the reason to report.
  String? stalledReason(DateTime now) {
    final cap = effectiveHardCap;
    if (now.difference(_startedAt) >= cap) {
      return 'exceeded ${cap.inSeconds}s ($_bytes bytes sent)';
    }
    final sinceProgress = now.difference(_lastProgressAt);
    if (_allBytesHandedOff) {
      final needed = Duration(seconds: (_total! / minBytesPerSecond).ceil());
      final allow = needed > serverWait ? needed : serverWait;
      if (sinceProgress >= allow) {
        return 'no response for ${allow.inSeconds}s after all $_bytes bytes sent';
      }
      return null;
    }
    if (sinceProgress >= stall) {
      return 'no progress for ${stall.inSeconds}s ($_bytes bytes sent)';
    }
    return null;
  }
}

/// Await [task] with the stall guard; cancels it and throws when stalled.
Future<TaskSnapshot> awaitUploadWithStallGuard(UploadTask task, String what) async {
  final detector = UploadStallDetector(startedAt: DateTime.now());
  final sub = task.snapshotEvents.listen(
      (s) => detector.progress(s.bytesTransferred, DateTime.now(), totalBytes: s.totalBytes),
      onError: (_) {});
  Timer? ticker;
  final stalled = Completer<String>();
  ticker = Timer.periodic(const Duration(seconds: 2), (_) {
    final reason = detector.stalledReason(DateTime.now());
    if (reason != null && !stalled.isCompleted) stalled.complete(reason);
  });
  try {
    final result = await Future.any<Object>([task, stalled.future]);
    if (result is TaskSnapshot) return result;
    try {
      await task.cancel();
    } catch (_) {}
    throw Exception('$what stalled: $result');
  } finally {
    ticker.cancel();
    await sub.cancel();
  }
}

class StageBudget {
  StageBudget(Duration limit) : _deadline = DateTime.now().add(limit);
  StageBudget.unlimited() : _deadline = null;
  final DateTime? _deadline;
  bool exceeded = false;
  /// True while the stage may start another batch.
  bool get hasTime {
    if (_deadline == null) return true;
    if (DateTime.now().isBefore(_deadline!)) return true;
    exceeded = true;
    return false;
  }

  /// Time left before the deadline (zero once passed; unbounded stays zero too).
  Duration get remaining {
    if (_deadline == null) return Duration.zero;
    final left = _deadline!.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }
}

/// Bound a single network call. Firestore writes have no built-in timeout and
/// on a poor link the SDK waits indefinitely for an ack — which no stage budget
/// can interrupt (2026-10-21: a cycle sat in its first batch for 5+ minutes).
/// A timed-out write is treated as a failure and retried on a later cycle;
/// Firestore keeps the queued write locally, so a late success is harmless
/// (doc ids are stable, sets are idempotent).
const Duration _netTimeout = Duration(seconds: 20);
Future<T> _net<T>(Future<T> f, String what) =>
    f.timeout(_netTimeout, onTimeout: () => throw TimeoutException('$what timed out after ${_netTimeout.inSeconds}s'));

/// Firestore offline persistence is ON (SDK default on iOS/Android): a write
/// is appended to the durable local queue BEFORE the network attempt, and
/// `commit()`/`set()` only complete on the server ack. A write that merely
/// timed out is therefore already guaranteed delivery; re-sending it would
/// only duplicate it in that queue (and on a slow link grow the queue without
/// bound). Storage uploads are different — their timeout cancels the transfer.
bool _isQueuedFirestoreTimeout(Object e) => e is TimeoutException;

/// The canonical URL Firebase Storage serves [storagePath] at — with [token]
/// it is exactly what getDownloadURL() hands back; without one it is the same
/// object, readable only by whoever the rules allow (the backend and the hourly
/// Cloud Functions read by path through the Admin SDK and never need it).
///
/// Why this exists: getDownloadURL() is a READ, and the Storage rules only
/// grant reads to a signed-in participant, so a phone whose Firebase session
/// has lapsed can upload but never learn the URL (963177422, 2026-11-12 →
/// 11-25: 1,900 screenshots reached Storage, not one event doc was written).
/// 1.0.29 tried to mint the token on the phone and send it as custom
/// metadata — Storage rejects that with HTTP 400 "Not allowed to set custom
/// metadata for firebaseStorageDownloadTokens", which stopped EVERY screenshot
/// and HTML upload on every 1.0.29 phone for five days (2026-11-25 → 11-30).
/// The token is therefore never set by the app: see [resolveDownloadUrl].
/// Pure; unit-tested.
String firebaseDownloadUrl(String bucket, String storagePath, [String? token]) =>
    'https://firebasestorage.googleapis.com/v0/b/$bucket/o/'
    '${Uri.encodeComponent(storagePath)}?alt=media'
    '${token == null || token.isEmpty ? '' : '&token=$token'}';

/// The URL to record for an object the phone just uploaded.
///
/// Signed in: ask Storage for the real tokened URL (one read, as before
/// 1.0.29 — this is what every phone with a live session has always done).
/// Signed out, or the read fails: fall back to the token-less canonical URL
/// instead of failing the upload. The event document still carries the
/// durable `screenshotStoragePath`; within ~1–2 h the hourly JXL conversion
/// mints a token server-side and repoints the document at the dashboard proxy,
/// so the image appears on the dashboard then. Exports read by path and are
/// unaffected. The screenshot itself is never lost or re-uploaded either way.
Future<String> resolveDownloadUrl(String bucket, String storagePath,
    {required Future<String> Function() fetchTokenedUrl,
    bool Function() signedIn = firebaseSignedIn,
    Duration timeout = const Duration(seconds: 10)}) async {
  if (signedIn()) {
    try {
      return await fetchTokenedUrl().timeout(timeout);
    } catch (e) {
      print('[UploadService] getDownloadURL failed for $storagePath, recording path-only URL: $e');
    }
  }
  return firebaseDownloadUrl(bucket, storagePath);
}

/// Whether this process holds a Firebase Auth session (enrollment-link sign-in).
/// Only the Storage READ rules depend on it; reported in the diagnostics events
/// so a lapsed session is visible instead of inferred.
bool firebaseSignedIn() {
  try {
    return FirebaseAuth.instance.currentUser != null;
  } catch (_) {
    return false;
  }
}

/// Commit a batch, bounded by [_netTimeout]. True when the writes are
/// guaranteed to land (server ack, or timeout = durably queued); false on a
/// real failure (rules rejection, serialization, ...), which the caller
/// retries later.
Future<bool> _commitQueued(WriteBatch batch, String what) async {
  try {
    await _net(batch.commit(), what);
    return true;
  } catch (e) {
    if (_isQueuedFirestoreTimeout(e)) {
      print('[UploadService] $what timed out — queued by the SDK, treated as synced');
      return true;
    }
    print('[UploadService] $what failed: $e');
    return false;
  }
}

class UploadService {
  final AppDatabase database;
  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;

  bool _isSyncing = false;
  bool _isSyncingOcr = false;
  bool _isSyncingHtml = false;
  bool _isSyncingEma = false;
  bool _isSyncingContent = false;

  // Stuck-event requeue is time-gated so it rescues transient-outage casualties
  // without hammering a genuinely-bad event every cycle.
  DateTime? _lastStuckRequeue;
  static const Duration _stuckRequeueInterval = Duration(hours: 2);

  // Track upload stats
  int _screenshotsUploaded = 0;
  int _totalBytesUploaded = 0;

  /// Why the most recent screenshot event failed to sync (null after a
  /// success), and when the last screenshot_upload_failed event was written.
  String? _lastScreenshotError;
  DateTime? _lastScreenshotFailureEventAt;
  /// Minimum spacing between screenshot_upload_failed events.
  static const Duration screenshotFailureEventInterval = Duration(minutes: 30);

  // Storage paths already uploaded (deduped events share one object).
  //
  // Entries EXPIRE. The hourly Cloud Function rewrites screenshots from .jpg to
  // .jxl and deletes the original, repointing every event that references the
  // old object. A cached .jpg URL handed out after that pass would be recorded
  // on a late-syncing deduped sibling and never repointed again — the function
  // only lists objects that still exist, so a URL that goes stale this way stays
  // stale forever. Expiring the cache well inside the conversion interval forces
  // a re-resolve, which falls through to the .jxl-twin lookup below.
  final Map<String, ({String url, DateTime at})> _uploadedUrlCache = {};
  static const Duration _uploadedUrlCacheTtl = Duration(minutes: 10);

  String? _cachedUploadUrl(String storagePath) {
    final hit = _uploadedUrlCache[storagePath];
    if (hit == null) return null;
    if (DateTime.now().difference(hit.at) > _uploadedUrlCacheTtl) {
      _uploadedUrlCache.remove(storagePath);
      return null;
    }
    return hit.url;
  }

  void _cacheUploadUrl(String storagePath, String url) {
    _uploadedUrlCache[storagePath] = (url: url, at: DateTime.now());
  }

  // Local files whose upload succeeded — deleted only after the event doc
  // write lands, so a crash in between can't strand the event unsyncable
  final Map<String, bool> _pendingLocalDeletes = {};

  /// Total bytes uploaded in the current/last sync cycle
  int get totalBytesUploaded => _totalBytesUploaded;

  UploadService({
    required this.database,
    FirebaseFirestore? firestore,
    FirebaseStorage? storage,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _storage = storage ?? FirebaseStorage.instance;

  /// Sync all unsynced events to Firebase
  /// Returns the number of events synced
  Future<int> syncEvents({int batchSize = 50, StageBudget? budget}) async {
    if (_isSyncing) {
      print('[UploadService] Sync already in progress, skipping');
      return 0;
    }

    _isSyncing = true;
    int totalSynced = 0;

    try {
      // Get unsynced events in batches
      List<Event> unsyncedEvents;

      do {
        unsyncedEvents = await database.getUnsyncedEvents(limit: batchSize);

        if (unsyncedEvents.isEmpty) break;

        print('[UploadService] Processing batch of ${unsyncedEvents.length} events');

        final syncedIds = <String>[];
        final failedIds = <String>[];

        // Separate screenshot events (need file upload) from others (can batch)
        final screenshotEvents = unsyncedEvents.where((e) => e.eventType == 'screenshot').toList();
        final otherEvents = unsyncedEvents.where((e) => e.eventType != 'screenshot').toList();

        // Batch-upload non-screenshot events via WriteBatch
        if (otherEvents.isNotEmpty) {
          WriteBatch? batch;
          int batchCount = 0;
          final chunkIds = <String>[];
          const maxBatch = 450;

          for (final event in otherEvents) {
            try {
              batch ??= _firestore.batch();
              final docRef = _firestore
                  .collection(EnvConfig.col('participants'))
                  .doc(event.participantId)
                  .collection('events')
                  .doc(event.id);

              Map<String, dynamic> eventData;
              try {
                eventData = jsonDecode(event.data) as Map<String, dynamic>;
              } catch (_) {
                eventData = {'raw': event.data};
              }

              batch.set(docRef, {
                'id': event.id,
                'sessionId': event.sessionId,
                'participantId': event.participantId,
                'eventType': event.eventType,
                'timestamp': Timestamp.fromDate(event.timestamp),
                'platform': event.platform,
                'url': event.url,
                'data': eventData,
                'createdAt': Timestamp.fromDate(event.createdAt),
                'syncedAt': FieldValue.serverTimestamp(),
              });

              syncedIds.add(event.id);

              chunkIds.add(event.id);
              batchCount++;

              if (batchCount >= maxBatch) {
                final committing = batch;
                final committingIds = List<String>.from(chunkIds);
                batch = null;
                batchCount = 0;
                chunkIds.clear();
                if (!await _commitQueued(committing, 'event batch commit')) {
                  syncedIds.removeWhere(committingIds.contains);
                  failedIds.addAll(committingIds);
                }
              }
            } catch (e) {
              print('[UploadService] Failed to batch event ${event.id}: $e');
              failedIds.add(event.id);
            }
          }

          if (batch != null && batchCount > 0) {
            if (!await _commitQueued(batch, 'event batch commit')) {
              syncedIds.removeWhere(chunkIds.contains);
              failedIds.addAll(chunkIds);
            }
            chunkIds.clear();
          }
        }

        // Upload screenshot events individually (each needs a file upload).
        // Check the budget per file: on a slow link one 25-event batch can
        // take over a minute, and anything not attempted simply stays queued.
        var screenshotFailures = 0;
        for (final event in screenshotEvents) {
          if (budget != null && !budget.hasTime) break;
          try {
            await _uploadEvent(event);
            syncedIds.add(event.id);
          } catch (e) {
            print('[UploadService] Failed to sync event ${event.id} '
                '(retry ${event.syncRetryCount + 1}/${AppDatabase.maxSyncRetries}): $e');
            _lastScreenshotError ??= e.toString();
            screenshotFailures++;
            failedIds.add(event.id);
          }
        }
        if (screenshotFailures > 0) {
          await _recordScreenshotUploadFailures(screenshotFailures, screenshotEvents.length);
        }

        // Mark successfully synced events
        if (syncedIds.isNotEmpty) {
          await database.markEventsAsSynced(syncedIds);
          totalSynced += syncedIds.length;
          print('[UploadService] Marked ${syncedIds.length} events as synced');
        }

        // Increment retry count for failed events
        if (failedIds.isNotEmpty) {
          await database.incrementSyncRetryCount(failedIds);
          print('[UploadService] Incremented retry count for ${failedIds.length} failed events');
        }

      } while (unsyncedEvents.length == batchSize && (budget?.hasTime ?? true));

      print('[UploadService] Sync complete. Total synced: $totalSynced');
      return totalSynced;

    } catch (e) {
      print('[UploadService] Sync error: $e');
      rethrow;
    } finally {
      _isSyncing = false;
    }
  }

  /// Upload a single event to Firebase
  Future<void> _uploadEvent(Event event) async {
    // Parse the event data
    Map<String, dynamic> eventData;
    try {
      eventData = jsonDecode(event.data) as Map<String, dynamic>;
    } catch (e) {
      eventData = {'raw': event.data};
    }

    // Handle screenshot events specially - upload file to Storage and include OCR
    String? storageUrl;
    Map<String, dynamic>? ocrData;

    if (event.eventType == 'screenshot') {
      storageUrl = await _uploadScreenshot(event, eventData);
      if (storageUrl != null) {
        _screenshotsUploaded++;
        _lastScreenshotError = null;
      } else {
        // Screenshot file missing or upload failed — don't mark as synced
        // so it can be retried (up to maxSyncRetries)
        throw Exception('Screenshot upload failed for event ${event.id} — file missing or upload error');
      }

      // Get OCR result if available. An event with MORE than one row used to
      // throw here (Drift getSingleOrNull), after the image had already been
      // uploaded — so the same screenshot was re-sent on every retry and its
      // document never reached Firestore (7 phones, 2026-12-03). Pick one row
      // and record the duplicate once so the cause can be found from the field.
      final ocrRows = await database.getOcrResultsForEvent(event.id);
      if (ocrRows.length > 1) await _recordDuplicateOcrRows(event, eventData, ocrRows);
      final ocrResult = AppDatabase.preferredOcrResult(ocrRows);
      if (ocrResult != null) {
        ocrData = {
          'extractedText': ocrResult.extractedText,
          'wordCount': ocrResult.wordCount,
          'processingTimeMs': ocrResult.processingTimeMs,
          'processedAt': Timestamp.fromDate(ocrResult.processedAt),
        };
      }
    }

    // Prepare Firestore document
    final docData = <String, dynamic>{
      'id': event.id,
      'sessionId': event.sessionId,
      'participantId': event.participantId,
      'eventType': event.eventType,
      'timestamp': Timestamp.fromDate(event.timestamp),
      'platform': event.platform,
      'url': event.url,
      'data': eventData,
      'createdAt': Timestamp.fromDate(event.createdAt),
      'syncedAt': FieldValue.serverTimestamp(),
    };

    // Add storage URL + durable path for screenshots
    if (storageUrl != null) {
      docData['screenshotUrl'] = storageUrl;
      final sp = eventData['filePath'] as String?;
      if (sp != null) {
        docData['screenshotStoragePath'] =
            'screenshots/${event.participantId}/${event.sessionId}/${sp.split('/').last}';
      }
      // The token the hourly transcode and the backend proxy key on.
      final token = Uri.tryParse(storageUrl)?.queryParameters['token'];
      if (token != null && token.isNotEmpty) docData['screenshotToken'] = token;
    }

    // Add OCR data for screenshots
    if (ocrData != null) {
      docData['ocr'] = ocrData;
    }

    // Upload to Firestore
    // Structure: participants/{participantId}/events/{eventId}
    try {
      await _net(_firestore
          .collection(EnvConfig.col('participants'))
          .doc(event.participantId)
          .collection('events')
          .doc(event.id)
          // merge: the HTML stages may already have created this document
          // (see eventSkeleton) — a plain set() would wipe their `html` map
          // and lose the page capture after its local file was deleted.
          .set(docData, SetOptions(merge: true)), 'event doc set');
    } catch (e) {
      // The file is already in Storage; the doc write is durably queued.
      if (!_isQueuedFirestoreTimeout(e)) rethrow;
      print('[UploadService] event doc set timed out for ${event.id} — queued by the SDK');
    }

    // The event doc is durable, but the local screenshot file may still be
    // needed: on-device OCR reads it from disk. Delete it ONLY once OCR has run
    // for this event (ocrData != null). If OCR is still pending, keep the file —
    // the OCR service deletes it when it finishes (the event is synced by then).
    // Deleting here unconditionally (the old behavior) permanently lost the OCR
    // text whenever a screenshot synced before OCR caught up.
    final uploadedPath = eventData['filePath'] as String?;
    if (uploadedPath != null) {
      final hadPending = _pendingLocalDeletes.remove(uploadedPath) == true;
      if (hadPending && ocrData != null) {
        try {
          await File(uploadedPath).delete();
        } catch (e) {
          print('[UploadService] Warning: could not delete local screenshot: $e');
        }
      }
    }

    print('[UploadService] Uploaded event: ${event.eventType} (${event.id})');
  }

  /// Upload screenshot file to Firebase Storage
  Future<String?> _uploadScreenshot(Event event, Map<String, dynamic> eventData) async {
    final filePath = eventData['filePath'] as String?;
    if (filePath == null) {
      print('[UploadService] Screenshot event missing filePath');
      return null;
    }

    // Deduped events share a filePath — the same storage object backs all of
    // them. Reuse the URL if this path was already uploaded this run.
    final filename = filePath.split('/').last;
    final storagePath = 'screenshots/${event.participantId}/${event.sessionId}/$filename';
    final cachedUrl = _cachedUploadUrl(storagePath);
    if (cachedUrl != null) {
      return cachedUrl;
    }

    final file = File(filePath);
    if (!await file.exists()) {
      // The shared file may have been deleted after its first upload (or
      // pruned after sync) — reuse the existing Storage object if present.
      final candidates = <String>[
        storagePath,
        if (storagePath.endsWith('.jpg'))
          // The hourly Cloud Function converts .jpg to .jxl and removes the
          // original — the bytes live on under the twin path.
          '${storagePath.substring(0, storagePath.length - 4)}.jxl',
      ];
      for (final candidate in candidates) {
        try {
          final url = await _storage
              .ref()
              .child(candidate)
              .getDownloadURL()
              .timeout(const Duration(seconds: 10));
          _cacheUploadUrl(storagePath, url);
          print('[UploadService] Reusing existing storage object: $candidate');
          return url;
        } catch (_) {
          // try next candidate
        }
      }
      print('[UploadService] Screenshot file not found: $filePath');
      _lastScreenshotError = 'file missing: $filename';
      return null;
    }

    try {
      final ref = _storage.ref().child(storagePath);

      // Upload with metadata. Screenshots are immutable — long cache lifetime
      // lets dashboard browsers cache them, cutting repeat-view egress.
      //
      // NEVER put `firebaseStorageDownloadTokens` in customMetadata: Storage
      // answers HTTP 400 "Not allowed to set custom metadata for
      // firebaseStorageDownloadTokens" and the whole upload fails. 1.0.29 did
      // exactly that and no 1.0.29 phone uploaded a single screenshot or HTML
      // page for five days (2026-11-25 → 11-30). The URL is resolved after the
      // upload by resolveDownloadUrl, which copes with a signed-out phone.
      final metadata = SettableMetadata(
        contentType: 'image/jpeg',
        cacheControl: 'private, max-age=31536000, immutable',
        customMetadata: {
          'eventId': event.id,
          'sessionId': event.sessionId,
          'participantId': event.participantId,
          'timestamp': event.timestamp.toIso8601String(),
        },
      );

      final uploadTask = ref.putFile(file, metadata);

      // Stall-based guard (see UploadStallDetector): cut only when no bytes
      // move for 10 s, or after a 3-minute hard cap.
      final snapshot = await awaitUploadWithStallGuard(uploadTask, 'Screenshot upload');

      final downloadUrl = await resolveDownloadUrl(snapshot.ref.bucket, storagePath,
          fetchTokenedUrl: ref.getDownloadURL);
      _totalBytesUploaded += snapshot.totalBytes;
      _cacheUploadUrl(storagePath, downloadUrl);
      _pendingLocalDeletes[filePath] = true;

      print('[UploadService] Uploaded screenshot: $storagePath (${snapshot.totalBytes} bytes)');

      return downloadUrl;
    } catch (e) {
      print('[UploadService] Failed to upload screenshot: $e');
      _lastScreenshotError = e.toString();
      return null;
    }
  }

  /// Sync OCR results to Firebase (updates existing events with OCR data)
  /// Returns the number of OCR results synced
  Future<int> syncOcrResults({int batchSize = 50, StageBudget? budget}) async {
    if (_isSyncingOcr) {
      print('[UploadService] OCR sync already in progress, skipping');
      return 0;
    }

    _isSyncingOcr = true;
    int totalSynced = 0;

    try {
      List<OcrResult> unsyncedResults;

      do {
        unsyncedResults = await database.getUnsyncedOcrResults(limit: batchSize);

        if (unsyncedResults.isEmpty) break;

        print('[UploadService] Processing batch of ${unsyncedResults.length} OCR results');

        final syncedIds = <String>[];

        // Batch OCR updates (up to 500 per Firestore batch)
        WriteBatch? batch;
        int batchCount = 0;
        final chunkIds = <String>[];
        const maxBatchSize = 450; // Leave margin below Firestore's 500 limit

        for (final result in unsyncedResults) {
          try {
            batch ??= _firestore.batch();
            final docRef = _firestore
                .collection(EnvConfig.col('participants'))
                .doc(result.participantId)
                .collection('events')
                .doc(result.eventId);

            // Use set/merge instead of update — event doc may have been pruned
            batch.set(docRef, {
              'ocr': {
                'extractedText': result.extractedText,
                'wordCount': result.wordCount,
                'processingTimeMs': result.processingTimeMs,
                'processedAt': Timestamp.fromDate(result.processedAt),
                'capturedAt': Timestamp.fromDate(result.capturedAt),
              },
              'ocrSyncedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
            syncedIds.add(result.id);
            chunkIds.add(result.id);
            batchCount++;

            // Commit batch when it reaches the limit
            if (batchCount >= maxBatchSize) {
              final committing = batch;
              final committingIds = List<String>.from(chunkIds);
              batch = null;
              batchCount = 0;
              chunkIds.clear();
              if (!await _commitQueued(committing, 'ocr batch commit')) {
                syncedIds.removeWhere(committingIds.contains);
              }
            }
          } catch (e) {
            print('[UploadService] Failed to add OCR result ${result.id} to batch: $e');
          }
        }

        // Commit remaining batch
        if (batch != null && batchCount > 0) {
          if (!await _commitQueued(batch, 'ocr batch commit')) {
            syncedIds.removeWhere(chunkIds.contains);
          }
          chunkIds.clear();
        }

        if (syncedIds.isNotEmpty) {
          await database.markOcrResultsAsSynced(syncedIds);
          totalSynced += syncedIds.length;
          print('[UploadService] Batch-synced ${syncedIds.length} OCR results');
        }

      } while (unsyncedResults.length == batchSize && (budget?.hasTime ?? true));

      print('[UploadService] OCR sync complete. Total: $totalSynced');
      return totalSynced;

    } catch (e) {
      print('[UploadService] OCR sync error: $e');
      rethrow;
    } finally {
      _isSyncingOcr = false;
    }
  }

  // OCR results are now batch-synced in syncOcrResults() above

  /// Sync HTML captures to Firebase (uploads HTML files and updates event docs)
  /// Returns the number of HTML captures synced.
  ///
  /// Queue discipline (2026-11-03): oldest first; a row whose file no longer
  /// exists can never upload and is retired on the spot (and counted in an
  /// `html_capture_unsyncable` event); a row that fails for any other reason
  /// is skipped for the rest of this stage run so it cannot pin the head of
  /// the queue; each row is marked synced BEFORE its file is deleted, so an
  /// app kill between the two can no longer strand a row pointing at a
  /// missing file. Uploads run a few at a time — they are small and
  /// latency-bound.
  Future<int> syncHtmlCaptures({int batchSize = 50, StageBudget? budget}) async {
    if (_isSyncingHtml) {
      print('[UploadService] HTML sync already in progress, skipping');
      return 0;
    }

    _isSyncingHtml = true;
    await _loadSlowLinkHint();
    int totalSynced = 0;
    // Captures that failed repeatedly this process are left out of every
    // batch: one poison file must never block everything captured after it.
    final skip = <String>{
      for (final e in _htmlFailures.entries)
        if (shouldSetAsideForSession(e.value)) e.key,
    };
    final failuresBefore = _htmlFailures.values.fold<int>(0, (a, b) => a + b);
    final retired = <HtmlCapture>[];

    try {
      List<HtmlCapture> unsyncedCaptures;
      do {
        unsyncedCaptures = await database.getUnsyncedHtmlCaptures(
            limit: batchSize, excludeIds: skip.toList());
        if (unsyncedCaptures.isEmpty) break;

        print('[UploadService] Processing batch of ${unsyncedCaptures.length} HTML captures');

        int attempted = 0;
        for (var i = 0; i < unsyncedCaptures.length; i += _htmlParallelism) {
          if (budget != null && !budget.hasTime) break; // per-chunk: each upload can take up to 30 s
          final chunk = unsyncedCaptures.sublist(
              i, math.min(i + _htmlParallelism, unsyncedCaptures.length));
          attempted += chunk.length;
          final results = await Future.wait(
              chunk.map((c) => _syncOneHtmlCapture(c, skip, retired)));
          totalSynced += results.where((ok) => ok).length;
        }
        if (attempted == 0) break;
      } while (budget?.hasTime ?? true);

      if (retired.isNotEmpty) {
        print('[UploadService] Retired ${retired.length} HTML captures whose file no longer exists');
        await _recordUnsyncableHtml(retired);
      }
      if (_htmlFailures.values.fold<int>(0, (a, b) => a + b) > failuresBefore) {
        await _recordHtmlUploadFailures();
      }
      _htmlUploadedSinceProgress += totalSynced;
      _htmlUploadedThisProcess += totalSynced;
      await _recordHtmlSyncProgress();
      print('[UploadService] HTML capture sync complete. Total: $totalSynced');
      return totalSynced;

    } catch (e) {
      print('[UploadService] HTML capture sync error: $e');
      rethrow;
    } finally {
      _isSyncingHtml = false;
    }
  }

  /// How many HTML uploads run concurrently within one chunk.
  static const int htmlUploadParallelism = 3;

  /// Three uploads share the uplink. After the first stall in this process the
  /// link is treated as slow and pages go one at a time: the same bytes per
  /// second, but each page finishes three times sooner, so a page is marked
  /// synced (and freed from the cache) every few seconds instead of three
  /// every minute or none at all.
  int _htmlParallelism = htmlUploadParallelism;

  /// Persisted across launches: a stall marks the link slow for 24 h, so the
  /// next launch does not spend its first cycle on three parallel uploads
  /// that share the pipe and all time out (seen 2026-12-21 at 64 kbps).
  static const String slowLinkUntilKey = 'html_slow_link_until_ms';
  static const Duration slowLinkMemory = Duration(hours: 24);
  bool _slowLinkLoaded = false;

  Future<void> _loadSlowLinkHint() async {
    if (_slowLinkLoaded) return;
    _slowLinkLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final until = prefs.getInt(slowLinkUntilKey) ?? 0;
      if (DateTime.now().millisecondsSinceEpoch < until) {
        _htmlParallelism = 1;
        print('[UploadService] Slow link remembered — HTML uploads one at a time');
      }
    } catch (_) {}
  }

  Future<void> _rememberSlowLink() async {
    _htmlParallelism = 1;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(slowLinkUntilKey,
          DateTime.now().add(slowLinkMemory).millisecondsSinceEpoch);
    } catch (_) {}
  }

  /// Upload failures per capture id in this process (reset on restart, so a
  /// transient cause gets a fresh chance next launch).
  final Map<String, int> _htmlFailures = {};
  String? _lastHtmlError;
  DateTime? _lastHtmlFailureEventAt;
  /// Failures in this process by [classifyHtmlError] kind, and the capture
  /// time of the most recent failure per capture (for the diagnostics event).
  final Map<String, int> _htmlErrorKinds = {};
  final Map<String, DateTime> _lastHtmlFailedCaptures = {};
  /// Throughput since the last html_sync_progress event, and in this process.
  int _htmlUploadedSinceProgress = 0;
  int _htmlUploadedThisProcess = 0;
  DateTime? _lastHtmlProgressEventAt;

  /// After this many failed attempts in one process a capture is set aside
  /// (still on disk, still unsynced — retried after the next app restart).
  static const int htmlMaxFailuresPerSession = 3;
  static bool shouldSetAsideForSession(int failures) => failures >= htmlMaxFailuresPerSession;

  /// Minimum spacing between html_upload_failed events (the stage runs every
  /// 30 s; a persistently broken device must not write thousands of these).
  static const Duration htmlFailureEventInterval = Duration(minutes: 30);

  /// Minimum spacing between html_sync_progress events.
  static const Duration htmlProgressEventInterval = Duration(minutes: 30);

  /// "wifi" / "mobile" / "ethernet" / "none" / "other", or several joined
  /// with "+", for the diagnostics events (2026-11-24: a backlog that only
  /// moves on some sessions — is it the cellular ones?). Pure; unit-tested.
  static String connectivityLabel(List<ConnectivityResult> results) {
    const names = {
      ConnectivityResult.wifi: 'wifi',
      ConnectivityResult.mobile: 'mobile',
      ConnectivityResult.ethernet: 'ethernet',
      ConnectivityResult.vpn: 'vpn',
      ConnectivityResult.none: 'none',
    };
    final labels = results.map((r) => names[r] ?? 'other').toSet().toList()..sort();
    return labels.isEmpty ? 'unknown' : labels.join('+');
  }

  Future<String> _currentConnection() async {
    try {
      return connectivityLabel(await Connectivity().checkConnectivity());
    } catch (_) {
      return 'unknown';
    }
  }

  /// Coarse class of an HTML upload failure, for the diagnostics event. Plain
  /// strings on purpose: the dashboard shows them verbatim.
  static String classifyHtmlError(Object e) {
    final s = e.toString();
    if (s.contains('permission-denied') || s.contains('PERMISSION_DENIED')) return 'permission_denied';
    if (s.contains('HTML file not found')) return 'file_missing';
    if (e is TimeoutException || s.contains('timed out') || s.contains('stalled')) return 'timeout';
    if (s.contains('firebase_storage') || s.contains('storage/')) return 'storage';
    if (s.contains('unavailable') || s.contains('network') || s.contains('SocketException')) return 'network';
    if (s.contains('cloud_firestore')) return 'firestore';
    return 'other';
  }

  /// The identity fields of an event document, for the HTML stages' merge
  /// writes. The Firestore rules accept a create only when id, sessionId,
  /// participantId, eventType and timestamp are present, and set(merge) on a
  /// document that does not exist yet IS a create. Values come from the local
  /// event row when it still exists (byte-identical to what the events stage
  /// writes, so merging onto an existing document changes nothing); otherwise
  /// from the capture itself. Pure; unit-tested.
  static Map<String, dynamic> eventSkeleton(
    Event? localEvent, {
    required String eventId,
    required String sessionId,
    required String participantId,
    String? platform,
    String? url,
    required DateTime fallbackTimestamp,
  }) {
    if (localEvent != null) {
      return {
        'id': localEvent.id,
        'sessionId': localEvent.sessionId,
        'participantId': localEvent.participantId,
        'eventType': localEvent.eventType,
        'timestamp': Timestamp.fromDate(localEvent.timestamp),
        'platform': localEvent.platform,
        if (localEvent.url != null) 'url': localEvent.url,
        'createdAt': Timestamp.fromDate(localEvent.createdAt),
      };
    }
    return {
      'id': eventId,
      'sessionId': sessionId,
      'participantId': participantId,
      // HTML is only ever captured alongside a screenshot.
      'eventType': 'screenshot',
      'timestamp': Timestamp.fromDate(fallbackTimestamp),
      if (platform != null) 'platform': platform,
      if (url != null) 'url': url,
    };
  }

  /// One event per [htmlProgressEventInterval] saying how the HTML queue is
  /// moving: uploaded since the last one, still pending, and how old the
  /// oldest pending page is. Written only when there is something to say.
  Future<void> _recordHtmlSyncProgress() async {
    try {
      final now = DateTime.now();
      if (_lastHtmlProgressEventAt != null &&
          now.difference(_lastHtmlProgressEventAt!) < htmlProgressEventInterval) return;
      final pending = await database.getUnsyncedHtmlCaptureCount();
      if (_htmlUploadedSinceProgress == 0 && pending == 0) return;
      final pid = await database.getLatestParticipantId();
      if (pid == null) return;
      final oldest = await database.getOldestUnsyncedHtmlCaptureAt();
      _lastHtmlProgressEventAt = now;
      final uploaded = _htmlUploadedSinceProgress;
      _htmlUploadedSinceProgress = 0;
      await database.insertEvent(EventsCompanion(
        id: Value(const Uuid().v4()),
        sessionId: const Value('system'),
        participantId: Value(pid),
        eventType: const Value('html_sync_progress'),
        timestamp: Value(now),
        platform: const Value('system'),
        data: Value(jsonEncode({
          'uploadedSinceLast': uploaded,
          'pendingHtml': pending,
          'oldestPendingCapturedAt': oldest?.toIso8601String(),
          'pendingStatusLogs': await database.getUnsyncedHtmlStatusLogCount(),
          'failingCaptures': _htmlFailures.length,
          'connection': await _currentConnection(),
          'signedIn': firebaseSignedIn(),
        })),
      ));
      print('[UploadService] Recorded html_sync_progress: +$uploaded, pending $pending, oldest ${oldest?.toIso8601String()}');
    } catch (e) {
      print('[UploadService] could not record html_sync_progress: $e');
    }
  }

  /// One event naming why screenshot events are not reaching Firestore, so
  /// the dashboard can show the reason instead of only "no screenshots".
  /// 963177422 went 13 days (2026-11-12 → 11-25) with every screenshot event
  /// failing and nothing on the dashboard but an empty gallery.
  Future<void> _recordScreenshotUploadFailures(int failedThisBatch, int attempted) async {
    try {
      final now = DateTime.now();
      if (_lastScreenshotFailureEventAt != null &&
          now.difference(_lastScreenshotFailureEventAt!) < screenshotFailureEventInterval) return;
      final pid = await database.getLatestParticipantId();
      if (pid == null) return;
      _lastScreenshotFailureEventAt = now;
      final err = _lastScreenshotError ?? '';
      await database.insertEvent(EventsCompanion(
        id: Value(const Uuid().v4()),
        sessionId: const Value('system'),
        participantId: Value(pid),
        eventType: const Value('screenshot_upload_failed'),
        timestamp: Value(now),
        platform: const Value('system'),
        data: Value(jsonEncode({
          'failedThisBatch': failedThisBatch,
          'attemptedThisBatch': attempted,
          'lastError': err.substring(0, math.min(300, err.length)),
          'pendingEvents': await database.getUnsyncedEventCount(),
          'stuckEvents': await database.getStuckEventCount(),
          'signedIn': firebaseSignedIn(),
          'connection': await _currentConnection(),
        })),
      ));
      print('[UploadService] Recorded screenshot_upload_failed: $failedThisBatch/$attempted, last: $err');
    } catch (e) {
      print('[UploadService] could not record screenshot_upload_failed: $e');
    }
  }

  /// Event ids already reported this session (one diagnostic per event).
  final Set<String> _duplicateOcrReported = <String>{};

  /// Diagnostic: an event with several ocr_results rows. What the rows look
  /// like (same second → two OCR passes raced; days apart → re-OCR after the
  /// first row was pruned; one empty placeholder + one real → the deferral
  /// path) tells us how they came to exist. Local insert; uploaded with the
  /// next event batch.
  Future<void> _recordDuplicateOcrRows(
      Event event, Map<String, dynamic> eventData, List<OcrResult> rows) async {
    if (!_duplicateOcrReported.add(event.id)) return;
    try {
      await database.insertEvent(EventsCompanion(
        id: Value(const Uuid().v4()),
        sessionId: const Value('system'),
        participantId: Value(event.participantId),
        eventType: const Value('ocr_duplicate_rows'),
        timestamp: Value(DateTime.now()),
        platform: const Value('system'),
        data: Value(jsonEncode({
          'eventId': event.id,
          'eventTimestamp': event.timestamp.toIso8601String(),
          'eventSynced': event.synced,
          'eventRetryCount': event.syncRetryCount,
          'dedupOfEventId': eventData['dedupOfEventId'],
          'rowCount': rows.length,
          'rows': rows
              .map((r) => {
                    'id': r.id,
                    'processedAt': r.processedAt.toIso8601String(),
                    'processingTimeMs': r.processingTimeMs,
                    'wordCount': r.wordCount,
                    'textLength': r.extractedText.length,
                    'synced': r.synced,
                  })
              .toList(),
        })),
      ));
      print('[UploadService] Recorded ocr_duplicate_rows for ${event.id}: ${rows.length} rows');
    } catch (e) {
      print('[UploadService] could not record ocr_duplicate_rows: $e');
    }
  }

  /// One event naming what is going wrong, so the dashboard can show the
  /// reason instead of only "HTML not uploading".
  Future<void> _recordHtmlUploadFailures() async {
    try {
      final now = DateTime.now();
      if (_lastHtmlFailureEventAt != null &&
          now.difference(_lastHtmlFailureEventAt!) < htmlFailureEventInterval) return;
      final pid = await database.getLatestParticipantId();
      if (pid == null) return;
      final setAside = _htmlFailures.values.where(shouldSetAsideForSession).length;
      _lastHtmlFailureEventAt = now;
      await database.insertEvent(EventsCompanion(
        id: Value(const Uuid().v4()),
        sessionId: const Value('system'),
        participantId: Value(pid),
        eventType: const Value('html_upload_failed'),
        timestamp: Value(now),
        platform: const Value('system'),
        data: Value(jsonEncode({
          'failingCaptures': _htmlFailures.length,
          'setAsideThisSession': setAside,
          'lastError': (_lastHtmlError ?? '').substring(0, math.min(300, (_lastHtmlError ?? '').length)),
          'pendingHtml': await database.getUnsyncedHtmlCaptureCount(),
          // Diagnostics (2026-11-24): which kind of failure, how old the
          // failing pages are, and whether the queue behind them is moving.
          'errorKinds': Map<String, int>.from(_htmlErrorKinds),
          'oldestPendingCapturedAt': (await database.getOldestUnsyncedHtmlCaptureAt())?.toIso8601String(),
          'failingCapturedAt': (_lastHtmlFailedCaptures.values.map((d) => d.toIso8601String()).toList()..sort())
              .take(20).toList(),
          'uploadedThisProcess': _htmlUploadedThisProcess,
          'connection': await _currentConnection(),
          'signedIn': firebaseSignedIn(),
        })),
      ));
      print('[UploadService] Recorded html_upload_failed: ${_htmlFailures.length} failing, $setAside set aside, last: $_lastHtmlError');
    } catch (e) {
      print('[UploadService] could not record html_upload_failed: $e');
    }
  }

  /// Upload one capture, mark its row synced, then delete its file.
  /// Returns true on success. Failures are recorded in [skip] (retry next
  /// stage run) or [retired] (file gone: never retried).
  Future<bool> _syncOneHtmlCapture(
      HtmlCapture capture, Set<String> skip, List<HtmlCapture> retired) async {
    try {
      if (!await File(capture.filePath).exists()) {
        await database.markHtmlCapturesAsSynced([capture.id]);
        retired.add(capture);
        return false;
      }
      await _uploadHtmlCapture(capture);
      await database.markHtmlCapturesAsSynced([capture.id]);
      try {
        await File(capture.filePath).delete();
      } catch (e) {
        print('[UploadService] Warning: could not delete local HTML file: $e');
      }
      return true;
    } catch (e) {
      skip.add(capture.id);
      _htmlFailures[capture.id] = (_htmlFailures[capture.id] ?? 0) + 1;
      _lastHtmlError = e.toString();
      final kind = classifyHtmlError(e);
      _htmlErrorKinds[kind] = (_htmlErrorKinds[kind] ?? 0) + 1;
      if (kind == 'timeout') await _rememberSlowLink();
      // Persist the failure so this page sinks behind fresh ones in the queue
      // (ordering: failure_count, captured_at). In-process counts reset on
      // every relaunch, which is how three stuck pages blocked 6,000 newer
      // ones for days. Nothing is ever given up on: the page stays on disk.
      try {
        await database.incrementHtmlCaptureFailure(capture.id);
      } catch (dbErr) {
        print('[UploadService] could not record HTML failure count: $dbErr');
      }
      _lastHtmlFailedCaptures[capture.id] = capture.capturedAt;
      print('[UploadService] Failed to sync HTML capture ${capture.id} '
          '(attempt ${_htmlFailures[capture.id]}, $kind): $e');
      return false;
    }
  }

  /// One local event per stage run naming the captures that could never be
  /// uploaded, so the loss is visible in Firestore rather than only in logs.
  Future<void> _recordUnsyncableHtml(List<HtmlCapture> retired) async {
    try {
      final first = retired.first;
      final times = retired.map((c) => c.capturedAt).toList()..sort();
      await database.insertEvent(EventsCompanion(
        id: Value(const Uuid().v4()),
        sessionId: Value(first.sessionId),
        participantId: Value(first.participantId),
        eventType: const Value('html_capture_unsyncable'),
        timestamp: Value(DateTime.now()),
        platform: Value(first.platform),
        data: Value(jsonEncode({
          'count': retired.length,
          'reason': 'file_missing',
          'oldestCapturedAt': times.first.toIso8601String(),
          'newestCapturedAt': times.last.toIso8601String(),
          'eventIds': retired.take(50).map((c) => c.eventId).toList(),
        })),
      ));
    } catch (e) {
      print('[UploadService] Could not record unsyncable HTML captures: $e');
    }
  }

  /// Upload a single HTML capture to Firebase Storage and update event document
  Future<void> _uploadHtmlCapture(HtmlCapture capture) async {
    final file = File(capture.filePath);
    if (!await file.exists()) {
      print('[UploadService] HTML file not found: ${capture.filePath}');
      throw Exception('HTML file not found: ${capture.filePath}');
    }

    print('[UploadService] Uploading HTML file: ${capture.filePath} (${capture.charCount} chars)');

    // Upload HTML file to Storage
    final filename = capture.filePath.split('/').last;
    final storagePath = 'html/${capture.participantId}/${capture.sessionId}/$filename';

    final ref = _storage.ref().child(storagePath);
    final isGzipped = capture.filePath.endsWith('.gz');
    final metadata = SettableMetadata(
      contentType: isGzipped ? 'application/gzip' : 'text/html',
      contentEncoding: isGzipped ? 'gzip' : null,
      cacheControl: 'private, max-age=31536000, immutable',
      // No `firebaseStorageDownloadTokens` here — Storage rejects the upload
      // with HTTP 400 if the app sets it (see firebaseDownloadUrl).
      customMetadata: {
        'eventId': capture.eventId,
        'sessionId': capture.sessionId,
        'participantId': capture.participantId,
        'htmlHash': capture.htmlHash,
      },
    );

    final uploadTask = ref.putFile(file, metadata);
    // Stall-based, not a fixed 30 s: a slow link that is still moving bytes
    // gets to finish; a stuck transfer is cut after 10 s without progress.
    final snapshot = await awaitUploadWithStallGuard(uploadTask, 'HTML upload');
    // Path-only URL, no read: nothing downstream needs a tokened URL for HTML
    // (the dashboard and the hourly brotli transcode go by html.storagePath,
    // and the transcode mints a token server-side when it rewrites the URL).
    final String? downloadUrl = firebaseDownloadUrl(snapshot.ref.bucket, storagePath);

    // Record the upload on the event document. A timed-out write is already
    // in the SDK's durable queue and WILL land (see _isQueuedFirestoreTimeout);
    // treating it as a failure made one phone re-upload the same 25 pages
    // every cycle for four weeks (322475615, 2026-10-14 → 11-09: every ack
    // took longer than the timeout, the row was never marked synced, and
    // nothing captured after that date ever left the device).
    //
    // The write also carries the event's identity fields (eventSkeleton). The
    // rules only accept a CREATE that has id/sessionId/participantId/eventType/
    // timestamp, and set(merge) on a document that does not exist yet is a
    // create: when the screenshot event itself has not reached Firestore (its
    // file upload kept failing), this write was rejected with permission-denied
    // on every cycle and the same pages were pushed to Storage again and again
    // (686175383, 2026-11-20 → 11-24: 22 pages, ~40 re-uploads a day).
    final localEvent = (await database.getEventsByIds([capture.eventId]))[capture.eventId];
    try {
      await _net(_firestore
          .collection(EnvConfig.col('participants'))
          .doc(capture.participantId)
          .collection('events')
          .doc(capture.eventId)
          .set({
        ...eventSkeleton(localEvent,
            eventId: capture.eventId,
            sessionId: capture.sessionId,
            participantId: capture.participantId,
            platform: capture.platform,
            url: capture.url,
            fallbackTimestamp: capture.capturedAt),
        // Nested map, NOT dotted keys: set(merge) treats dotted keys as literal
        // field names, which breaks the Cloud Functions' update("html.x") calls
        'html': {
          'storageUrl': downloadUrl,
          'storagePath': storagePath,
          'charCount': capture.charCount,
          'hash': capture.htmlHash,
          'changed': true,
          'capturedAt': Timestamp.fromDate(capture.capturedAt),
        },
        'htmlSyncedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)), 'html event set');
    } catch (e) {
      if (!_isQueuedFirestoreTimeout(e)) rethrow;
      print('[UploadService] html event set timed out for ${capture.eventId} — queued by the SDK');
    }

    print('[UploadService] Uploaded HTML capture: $storagePath');
    // The caller marks the row synced and only then deletes the file.
  }

  /// Sync HTML status logs to Firebase (updates event docs with HTML status)
  /// Returns the number of status logs synced
  Future<int> syncHtmlStatusLogs({int batchSize = 50, StageBudget? budget}) async {
    int totalSynced = 0;

    try {
      List<HtmlStatusLog> unsyncedLogs;

      do {
        unsyncedLogs = await database.getUnsyncedHtmlStatusLogs(limit: batchSize);

        if (unsyncedLogs.isEmpty) break;

        print('[UploadService] Processing batch of ${unsyncedLogs.length} HTML status logs');

        final syncedIds = <String>[];
        // Identity fields for each event, so a merge that lands before the
        // event document exists is a rules-valid create (see eventSkeleton).
        // One rejected document fails the whole batch, and the same 50 oldest
        // logs would then be retried forever (head-of-line blocking).
        final localEvents = await database.getEventsByIds(
            unsyncedLogs.map((l) => l.eventId).toSet().toList());

        // Batch HTML status log updates
        WriteBatch? batch;
        int batchCount = 0;
        final chunkIds = <String>[];
        const maxBatchSize = 450;

        for (final log in unsyncedLogs) {
          try {
            batch ??= _firestore.batch();
            final docRef = _firestore
                .collection(EnvConfig.col('participants'))
                .doc(log.participantId)
                .collection('events')
                .doc(log.eventId);

            // Nested map, NOT dotted keys: with set(merge) a dotted string key
            // is a literal field name, not a path. A nested map deep-merges
            // into the existing `html` map and touches only these fields.
            final htmlFields = <String, dynamic>{
              'changed': log.htmlChanged,
              'hash': log.htmlHash,
              'capturedAt': Timestamp.fromDate(log.capturedAt),
            };
            if (log.htmlCaptureId != null) {
              htmlFields['htmlCaptureId'] = log.htmlCaptureId;
            }
            final updates = <String, dynamic>{
              ...eventSkeleton(localEvents[log.eventId],
                  eventId: log.eventId,
                  sessionId: log.sessionId,
                  participantId: log.participantId,
                  fallbackTimestamp: log.capturedAt),
              'html': htmlFields,
              'htmlSyncedAt': FieldValue.serverTimestamp(),
            };

            // Use set/merge — event doc may have been pruned
            batch.set(docRef, updates, SetOptions(merge: true));
            syncedIds.add(log.id);
            chunkIds.add(log.id);
            batchCount++;

            if (batchCount >= maxBatchSize) {
              final committing = batch;
              final committingIds = List<String>.from(chunkIds);
              batch = null;
              batchCount = 0;
              chunkIds.clear();
              if (!await _commitQueued(committing, 'html-log batch commit')) {
                syncedIds.removeWhere(committingIds.contains);
              }
            }
          } catch (e) {
            print('[UploadService] Failed to add HTML status log ${log.id} to batch: $e');
          }
        }

        // Commit remaining batch
        if (batch != null && batchCount > 0) {
          if (!await _commitQueued(batch, 'html-log batch commit')) {
            syncedIds.removeWhere(chunkIds.contains);
          }
          chunkIds.clear();
        }

        if (syncedIds.isNotEmpty) {
          await database.markHtmlStatusLogsSynced(syncedIds);
          totalSynced += syncedIds.length;
          print('[UploadService] Batch-synced ${syncedIds.length} HTML status logs');
        }

      } while (unsyncedLogs.length == batchSize && (budget?.hasTime ?? true));

      print('[UploadService] HTML status log sync complete. Total: $totalSynced');
      return totalSynced;

    } catch (e) {
      print('[UploadService] HTML status log sync error: $e');
      rethrow;
    }
  }

  // HTML status logs are now batch-synced in syncHtmlStatusLogs() above

  /// Sync locally-persisted safety alerts to Firestore.
  /// These are written locally first to ensure no alert is ever lost.
  Future<int> syncSafetyAlerts() async {
    int totalSynced = 0;

    try {
      final unsyncedAlerts = await database.getUnsyncedSafetyAlerts();
      if (unsyncedAlerts.isEmpty) return 0;

      print('[UploadService] Syncing ${unsyncedAlerts.length} safety alerts');

      final syncedIds = <String>[];
      for (final alert in unsyncedAlerts) {
        try {
          Map<String, dynamic> responses;
          try {
            responses = jsonDecode(alert.responses) as Map<String, dynamic>;
          } catch (_) {
            responses = {'raw': alert.responses};
          }

          await _firestore
              .collection(EnvConfig.col('participants'))
              .doc(alert.participantId)
              .collection('safety_alerts')
              .doc(alert.id)
              .set({
            'participantId': alert.participantId,
            'sessionId': alert.sessionId,
            'alertType': alert.alertType,
            'responses': responses,
            'triggerQuestion': alert.triggerQuestion,
            'confirmationNumber': alert.confirmationNumber,
            'confirmedDanger': alert.alertType == 'confirmed_danger',
            'triggeredAt': Timestamp.fromDate(alert.createdAt),
            'handled': false,
            'syncedFromLocal': true,
          }).timeout(const Duration(seconds: 10));

          syncedIds.add(alert.id);
          print('[UploadService] Safety alert synced: ${alert.id} (${alert.alertType})');
        } catch (e) {
          print('[UploadService] Failed to sync safety alert ${alert.id}: $e');
        }
      }

      if (syncedIds.isNotEmpty) {
        await database.markSafetyAlertsSynced(syncedIds);
        totalSynced = syncedIds.length;
      }
    } catch (e) {
      print('[UploadService] Safety alert sync error: $e');
    }

    return totalSynced;
  }

  /// Sync all data (events + OCR results + HTML) efficiently
  /// Returns a map with counts of synced items
  /// Sync EMA check-in responses to Firebase
  Future<int> syncEmaResponses({int batchSize = 50, StageBudget? budget}) async {
    if (_isSyncingEma) {
      print('[UploadService] EMA sync already in progress, skipping');
      return 0;
    }

    _isSyncingEma = true;
    int totalSynced = 0;

    try {
      // Paginate so a backlog of >batchSize check-ins (safety-relevant data)
      // fully drains, instead of only the first batch per cycle.
      List<EmaResponse> unsyncedResponses;
      do {
        unsyncedResponses = await database.getUnsyncedEmaResponses(limit: batchSize);
        if (unsyncedResponses.isEmpty) break;

        print('[UploadService] Processing batch of ${unsyncedResponses.length} EMA responses');

        final syncedIds = <String>[];
        for (final response in unsyncedResponses) {
          if (budget != null && !budget.hasTime) break; // per-item: each set can take up to 10 s
          try {
            await _uploadEmaResponse(response);
            syncedIds.add(response.id);
          } catch (e) {
            print('[UploadService] Failed to sync EMA response ${response.id}: $e');
          }
        }

        if (syncedIds.isNotEmpty) {
          await database.markEmaResponsesAsSynced(syncedIds);
          totalSynced += syncedIds.length;
        }

        // If none of this batch synced, stop — don't spin on a persistently
        // failing batch within a single cycle (it retries next cycle).
        if (syncedIds.isEmpty) break;
      } while (unsyncedResponses.length == batchSize && (budget?.hasTime ?? true));

      if (totalSynced > 0) print('[UploadService] EMA sync complete. Total: $totalSynced');
    } finally {
      _isSyncingEma = false;
    }

    return totalSynced;
  }

  Future<void> _uploadEmaResponse(EmaResponse response) async {
    final docRef = _firestore
        .collection(EnvConfig.col('participants'))
        .doc(response.participantId)
        .collection('ema_responses')
        .doc(response.id);

    final data = <String, dynamic>{
      'id': response.id,
      'participantId': response.participantId,
      'sessionId': response.sessionId,
      'responses': (() {
        try { return jsonDecode(response.responses); }
        catch (_) { return response.responses; }
      })(),
      'startedAt': Timestamp.fromDate(response.startedAt),
      'completedAt': Timestamp.fromDate(response.completedAt),
      'selfInitiated': response.selfInitiated,
      'syncedAt': FieldValue.serverTimestamp(),
    };

    try {
      await _net(docRef.set(data), 'ema doc set');
    } catch (e) {
      if (!_isQueuedFirestoreTimeout(e)) rethrow;
      print('[UploadService] ema doc set timed out for ${response.id} — queued by the SDK');
    }
    print('[UploadService] Uploaded EMA response: ${response.id}');
  }

  /// Offload the high-frequency analytics event types (content_visible /
  /// content_exposure) to compressed object storage instead of one Firestore
  /// doc each. These are ~63% of all event docs; at study scale that is the
  /// single largest Firestore cost driver.
  ///
  /// Memory discipline (older devices OOM easily):
  ///   - Reads a BOUNDED batch (default 300 rows) from local SQLite, never the
  ///     whole backlog. Loops batch-by-batch and releases each before the next.
  ///   - Builds one small per-session JSONL string at a time (≤ batch rows),
  ///     gzips it with dart:io's streaming codec (already proven safe on-device
  ///     in screenshot_service), and uploads ~5–15 KB.
  ///   - Holds no decoded image/HTML buffers; the largest live allocation is a
  ///     few hundred short JSON lines.
  ///
  /// Non-destructive: a row is only marked synced AFTER its object lands. Upload
  /// failures bump syncRetryCount and leave the rows local for the next cycle.
  /// Object path: content_events/{participantId}/{sessionId}/{firstTsMs}_{uuid8}.jsonl.gz
  Future<int> syncContentEvents({int batchSize = 300, StageBudget? budget}) async {
    if (_isSyncingContent) return 0;
    _isSyncingContent = true;
    int totalSynced = 0;
    try {
      const uuid = Uuid();
      List<Event> batch;
      do {
        batch = await database.getUnsyncedContentEvents(limit: batchSize);
        if (batch.isEmpty) break;

        final syncedIds = <String>[];
        final failedIds = <String>[];

        // Walk the batch grouping consecutive rows by (participantId, sessionId)
        // — the query is ordered by sessionId then timestamp so a group is a
        // contiguous run. One GCS object per group.
        int i = 0;
        while (i < batch.length) {
          if (budget != null && !budget.hasTime) break; // per-group: each upload can take up to 45 s
          final pid = batch[i].participantId;
          final sid = batch[i].sessionId;
          final start = i;
          final buffer = StringBuffer();
          while (i < batch.length &&
              batch[i].participantId == pid &&
              batch[i].sessionId == sid) {
            final e = batch[i];
            dynamic decoded;
            try {
              decoded = jsonDecode(e.data);
            } catch (_) {
              decoded = {'raw': e.data};
            }
            buffer.writeln(jsonEncode({
              'id': e.id,
              'sessionId': e.sessionId,
              'participantId': e.participantId,
              'eventType': e.eventType,
              'timestamp': e.timestamp.toUtc().toIso8601String(),
              'platform': e.platform,
              'url': e.url,
              'data': decoded,
              'createdAt': e.createdAt.toUtc().toIso8601String(),
            }));
            i++;
          }
          final groupIds = [for (var k = start; k < i; k++) batch[k].id];

          if (pid.isEmpty || sid.isEmpty) {
            // Can't address an object without both ids. Don't mark synced (that
            // would let prune delete them — we never delete data). Bump retry so
            // after maxSyncRetries they fall out of the queue but stay on-device.
            print('[UploadService] content event missing pid/sid, deferring ${groupIds.length} rows');
            failedIds.addAll(groupIds);
            continue;
          }

          try {
            final gz = gzip.encode(utf8.encode(buffer.toString()));
            final firstMs = batch[start].timestamp.toUtc().millisecondsSinceEpoch;
            final objName = '${firstMs}_${uuid.v4().substring(0, 8)}.jsonl.gz';
            final path = 'content_events/$pid/$sid/$objName';
            await _storage
                .ref()
                .child(path)
                .putData(
                  Uint8List.fromList(gz),
                  // NOTE: deliberately do NOT set contentEncoding:'gzip'. That
                  // would make GCS decompressive-transcode on download, so the
                  // backend's manual gzip.decompress would fail and silently
                  // drop the events. We store an opaque gzip blob and decompress
                  // it ourselves backend-side.
                  SettableMetadata(
                    contentType: 'application/gzip',
                    customMetadata: {
                      'participantId': pid,
                      'sessionId': sid,
                      'eventCount': '${groupIds.length}',
                    },
                  ),
                )
                .timeout(const Duration(seconds: 45));
            _totalBytesUploaded += gz.length;
            syncedIds.addAll(groupIds);
          } catch (e) {
            print('[UploadService] content-event group upload failed: $e');
            failedIds.addAll(groupIds);
          }
        }

        if (syncedIds.isNotEmpty) {
          await database.markEventsAsSynced(syncedIds);
          totalSynced += syncedIds.length;
        }
        if (failedIds.isNotEmpty) {
          await database.incrementSyncRetryCount(failedIds);
        }

        // If nothing in this batch could be synced, stop — a persistent failure
        // (offline, permission) shouldn't spin. Next sync cycle retries.
        if (syncedIds.isEmpty) break;
      } while (batch.length == batchSize && (budget?.hasTime ?? true));
    } finally {
      _isSyncingContent = false;
    }
    if (totalSynced > 0) {
      print('[UploadService] Offloaded $totalSynced content events to GCS');
    }
    return totalSynced;
  }

  /// Run one sync stage in isolation.
  ///
  /// Each stage is independently guarded so a failure in one can never prevent
  /// the stages after it from running. syncAll was previously a bare sequential
  /// chain, so a single throw (syncEvents rethrows) silently skipped everything
  /// downstream — including check-in responses and safety alerts.
  Future<int> _syncStage(String name, Future<int> Function() run) async {
    try {
      return await run();
    } catch (e) {
      print('[UploadService] Sync stage "$name" failed (continuing): $e');
      return 0;
    }
  }

  /// Per-stage wall-clock budgets. Events get the most (file uploads); the
  /// rest are cheap Firestore writes. A cycle therefore ends within ~45 s even
  /// on a slow network, and `truncated` tells the caller to run another one
  /// soon rather than wait for the next timer tick.
  static const Duration eventsStageBudget = Duration(seconds: 20);
  static const Duration otherStageBudget = Duration(seconds: 5);
  // HTML pages are the second-largest stream (~125 KB gzipped per capture,
  // up to one per screenshot) and get their own, larger slice. Any time the
  // screenshot stage leaves unused is handed to it as well.
  static const Duration htmlStageBudget = Duration(seconds: 10);

  ///
  /// [budgetScale] shrinks every stage budget proportionally so one cycle fits
  /// a short OS-granted background window (an iOS refresh task gets ~30 s;
  /// see BackgroundSyncPlan.budgetScale). 1.0 = the normal ~50 s cycle.
  Future<Map<String, int>> syncAll({int eventBatchSize = 50, int ocrBatchSize = 50, double budgetScale = 1.0}) async {
    Duration scaled(Duration d) =>
        budgetScale >= 1.0 ? d : Duration(milliseconds: math.max(1000, (d.inMilliseconds * budgetScale).round()));
    // Reset counters
    _screenshotsUploaded = 0;
    _totalBytesUploaded = 0;

    // Before syncing, periodically requeue events that exhausted their retries
    // (e.g. casualties of a transient outage) so they aren't silently abandoned.
    final now = DateTime.now();
    if (_lastStuckRequeue == null ||
        now.difference(_lastStuckRequeue!) >= _stuckRequeueInterval) {
      _lastStuckRequeue = now;
      try {
        final requeued = await database.requeueStuckEvents();
        if (requeued > 0) {
          print('[UploadService] Requeued $requeued stuck events for retry');
        }
      } catch (e) {
        print('[UploadService] Stuck-event requeue failed: $e');
      }
    }

    // ORDER MATTERS. Safety alerts and check-in responses go FIRST.
    //
    // These are the study's safety-critical and primary-outcome data, and they
    // are tiny (a few hundred bytes each). They used to run LAST, after five
    // large, failure-prone media stages — and because every stage was awaited in
    // a bare sequential chain (syncEvents rethrows), any upstream failure
    // aborted syncAll and these two never ran at all. Heavy-capture participants
    // therefore completed check-ins that never left the device: confirmed in the
    // live study, where a participant had 3 completed check-ins recorded in
    // pending_safety_confirmations but 0 documents in ema_responses.
    //
    // Every stage is now isolated via _syncStage so one failure can never starve
    // the ones after it, and the two that must never be lost run before the
    // bulk uploads can fail.
    // Each budget is started the moment ITS stage starts. 1.0.23 created all
    // six up front with fixed deadlines, so by the time the screenshot stage
    // had used its 20 s every later stage's 5 s window had already closed:
    // any stage that checks the budget before its first item (HTML captures,
    // content events) then uploaded nothing, cycle after cycle. Reproduced on
    // the emulator 2026-11-03; in the live study it stopped HTML page uploads
    // for a heavy participant on 10-29 and filled their 2 GB cache.
    final safetyAlertsSynced =
        await _syncStage('safetyAlerts', () => syncSafetyAlerts());
    final emaBudget = StageBudget(scaled(otherStageBudget));
    final emaSynced = await _syncStage(
        'emaResponses', () => syncEmaResponses(batchSize: eventBatchSize, budget: emaBudget));

    // Bulk data. Relative order preserved: events must sync before the OCR/HTML
    // stages that update those same event docs.
    final eventsBudget = StageBudget(scaled(eventsStageBudget));
    final eventsSynced =
        await _syncStage('events', () => syncEvents(batchSize: eventBatchSize, budget: eventsBudget));

    // Offload high-frequency analytics events to compressed GCS objects
    // (content_visible / content_exposure) — not individual Firestore docs.
    final contentBudget = StageBudget(scaled(otherStageBudget));
    final contentEventsSynced =
        await _syncStage('contentEvents', () => syncContentEvents(budget: contentBudget));

    // Sync any remaining OCR results (for events that were synced before OCR was done)
    final ocrBudget = StageBudget(scaled(otherStageBudget));
    final ocrSynced =
        await _syncStage('ocrResults', () => syncOcrResults(batchSize: ocrBatchSize, budget: ocrBudget));

    // Sync HTML captures (upload files + update events). Gets its own slice
    // plus whatever the screenshot stage did not use.
    final htmlBudget = StageBudget(scaled(htmlStageBudget) + eventsBudget.remaining);
    final htmlCapturesSynced = await _syncStage(
        'htmlCaptures', () => syncHtmlCaptures(batchSize: eventBatchSize, budget: htmlBudget));

    // Sync HTML status logs (update events with unchanged status)
    final htmlLogBudget = StageBudget(scaled(otherStageBudget));
    final htmlStatusLogsSynced = await _syncStage(
        'htmlStatusLogs', () => syncHtmlStatusLogs(batchSize: eventBatchSize, budget: htmlLogBudget));

    return {
      'events': eventsSynced,
      'contentEvents': contentEventsSynced,
      'ocrResults': ocrSynced,
      'screenshots': _screenshotsUploaded,
      'htmlCaptures': htmlCapturesSynced,
      'htmlStatusLogs': htmlStatusLogsSynced,
      'emaResponses': emaSynced,
      'safetyAlerts': safetyAlertsSynced,
      'bytesUploaded': _totalBytesUploaded,
      // 1 if any stage ran out of time with work left — the caller should
      // start another cycle promptly instead of waiting for the timer.
      'truncated': [emaBudget, eventsBudget, contentBudget, ocrBudget, htmlBudget, htmlLogBudget]
              .any((b) => b.exceeded) ? 1 : 0,
    };
  }

  /// Get sync status
  Future<Map<String, int>> getSyncStatus() async {
    final total = await database.getEventCount();
    final unsyncedCount = await database.getUnsyncedEventCount();
    final stuckCount = await database.getStuckEventCount();
    final totalOcr = await database.getOcrResultCount();
    final unsyncedOcrCount = await database.getUnsyncedOcrCount();
    final pendingHtml = await database.getPendingHtmlSyncCount();
    final unsyncedEmaCount = await database.getUnsyncedEmaCount();

    return {
      'totalEvents': total,
      'syncedEvents': total - unsyncedCount,
      'pendingEvents': unsyncedCount,
      // Events that exhausted retries — retained locally, requeued every 2h,
      // but flagged so a persistent backlog is visible rather than silent.
      'stuckEvents': stuckCount,
      'totalOcr': totalOcr,
      'pendingOcr': unsyncedOcrCount,
      'pendingHtml': pendingHtml,
      'pendingEma': unsyncedEmaCount,
    };
  }

  /// Check if currently syncing
  bool get isSyncing => _isSyncing;

  /// Register a new participant in Firebase
  Future<void> registerParticipant({
    required String participantId,
    required String visitorId,
    required DateTime enrolledAt,
  }) async {
    try {
      await _net(_firestore.collection(EnvConfig.col('participants')).doc(participantId).set({
        'participantId': participantId,
        'visitorId': visitorId,
        'enrolledAt': Timestamp.fromDate(enrolledAt),
        'registeredAt': FieldValue.serverTimestamp(),
        'redditLoggedIn': false,
        'twitterLoggedIn': false,
      }, SetOptions(merge: true)), 'status set');

      print('[UploadService] Registered participant: $participantId');
    } catch (e) {
      print('[UploadService] Failed to register participant: $e');
      rethrow;
    }
  }
}

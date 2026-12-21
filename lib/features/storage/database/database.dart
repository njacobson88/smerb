import 'dart:io';
import 'dart:math' as math;
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import '../services/local_path_rebase.dart';

part 'database.g.dart';

// ============================================================================
// TABLES
// ============================================================================

/// Events table - stores all captured events
class Events extends Table {
  TextColumn get id => text()();
  TextColumn get sessionId => text()();
  TextColumn get participantId => text()();
  TextColumn get eventType => text()();
  DateTimeColumn get timestamp => dateTime()();
  TextColumn get platform => text()();
  TextColumn get url => text().nullable()();
  TextColumn get data => text()(); // JSON string
  BoolColumn get synced => boolean().withDefault(const Constant(false))();
  IntColumn get syncRetryCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// Sessions table - tracks browsing sessions
class Sessions extends Table {
  TextColumn get id => text()();
  TextColumn get participantId => text()();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get endedAt => dateTime().nullable()();
  IntColumn get eventCount => integer().withDefault(const Constant(0))();
  TextColumn get deviceInfo => text().nullable()(); // JSON string

  @override
  Set<Column> get primaryKey => {id};
}

/// HTML Captures table - stores full page HTML when it changes
class HtmlCaptures extends Table {
  TextColumn get id => text()();
  TextColumn get eventId => text()(); // Links to screenshot event
  TextColumn get participantId => text()();
  TextColumn get sessionId => text()();
  TextColumn get htmlHash => text()(); // SHA-256 hash for change detection
  TextColumn get filePath => text()(); // Path to saved .html file
  IntColumn get charCount => integer().withDefault(const Constant(0))();
  TextColumn get url => text().nullable()();
  TextColumn get platform => text()();
  DateTimeColumn get capturedAt => dateTime()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();
  /// Upload attempts that failed, across launches. Orders the unsent queue so
  /// a page that keeps failing stops blocking newer ones (2026-12-21).
  IntColumn get failureCount => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

/// HTML Status Log table - logs whether HTML changed for each capture
class HtmlStatusLogs extends Table {
  TextColumn get id => text()();
  TextColumn get eventId => text()(); // Links to screenshot event
  TextColumn get participantId => text()();
  TextColumn get sessionId => text()();
  BoolColumn get htmlChanged => boolean()(); // true if new HTML was stored
  TextColumn get htmlCaptureId => text().nullable()(); // References HtmlCapture
  TextColumn get htmlHash => text()(); // Hash at this point in time
  DateTimeColumn get capturedAt => dateTime()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// EMA Responses table - stores check-in survey responses
class EmaResponses extends Table {
  TextColumn get id => text()();
  TextColumn get participantId => text()();
  TextColumn get sessionId => text()();
  TextColumn get responses => text()(); // JSON string of all question responses
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get completedAt => dateTime()();
  BoolColumn get selfInitiated => boolean().withDefault(const Constant(true))();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Local Safety Alerts table - persists alerts locally before syncing to Firestore.
/// Ensures alerts are never lost even if the network is down.
class LocalSafetyAlerts extends Table {
  TextColumn get id => text()();
  TextColumn get participantId => text()();
  TextColumn get sessionId => text()();
  TextColumn get alertType => text()(); // "confirmed_danger", "incomplete_checkin_fallback"
  TextColumn get responses => text()(); // JSON string
  TextColumn get triggerQuestion => text().nullable()();
  IntColumn get confirmationNumber => integer().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// OCR Results table - stores extracted text from screenshots
class OcrResults extends Table {
  TextColumn get id => text()();
  TextColumn get eventId => text()(); // Links to screenshot event
  TextColumn get participantId => text()();
  TextColumn get sessionId => text()();
  TextColumn get extractedText => text()();
  IntColumn get wordCount => integer().withDefault(const Constant(0))();
  IntColumn get processingTimeMs => integer().nullable()();
  DateTimeColumn get capturedAt => dateTime()(); // Original screenshot timestamp
  DateTimeColumn get processedAt => dateTime().withDefault(currentDateAndTime)();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

// ============================================================================
// DATABASE
// ============================================================================

@DriftDatabase(tables: [Events, Sessions, OcrResults, HtmlCaptures, HtmlStatusLogs, EmaResponses, LocalSafetyAlerts])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// For unit tests: run the real schema on any executor (in-memory sqlite).
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 8;

  static const int maxSyncRetries = 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await _createIndexes(m);
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        await m.createTable(ocrResults);
      }
      if (from < 3) {
        await m.createTable(htmlCaptures);
        await m.createTable(htmlStatusLogs);
      }
      if (from < 4) {
        await m.createTable(emaResponses);
      }
      if (from < 5) {
        await m.addColumn(events, events.syncRetryCount);
      }
      if (from < 6) {
        await _createIndexes(m);
      }
      if (from < 7) {
        await m.createTable(localSafetyAlerts);
      }
      if (from < 8) {
        await m.addColumn(htmlCaptures, htmlCaptures.failureCount);
      }
    },
  );

  Future<void> _createIndexes(Migrator m) async {
    // Events: queried by synced status every 30 seconds
    await customStatement('CREATE INDEX IF NOT EXISTS idx_events_synced ON events (synced, sync_retry_count)');
    await customStatement('CREATE INDEX IF NOT EXISTS idx_events_type ON events (event_type)');
    await customStatement('CREATE INDEX IF NOT EXISTS idx_events_participant ON events (participant_id)');
    // OCR: queried for unsynced results
    await customStatement('CREATE INDEX IF NOT EXISTS idx_ocr_synced ON ocr_results (synced)');
    await customStatement('CREATE INDEX IF NOT EXISTS idx_ocr_event ON ocr_results (event_id)');
    // HTML: queried for unsynced captures and logs
    await customStatement('CREATE INDEX IF NOT EXISTS idx_html_captures_synced ON html_captures (synced)');
    await customStatement('CREATE INDEX IF NOT EXISTS idx_html_status_synced ON html_status_logs (synced)');
    // EMA: queried for unsynced responses
    await customStatement('CREATE INDEX IF NOT EXISTS idx_ema_synced ON ema_responses (synced)');
  }

  // ==========================================================================
  // EVENT QUERIES
  // ==========================================================================

  /// Insert a new event
  Future<int> insertEvent(EventsCompanion event) {
    return into(events).insert(event);
  }

  /// Get all events
  Future<List<Event>> getAllEvents() {
    return select(events).get();
  }

  /// Get events by type
  Future<List<Event>> getEventsByType(String type) {
    return (select(events)..where((e) => e.eventType.equals(type))).get();
  }

  /// High-frequency, analytics-only event types that are offloaded to compressed
  /// object storage (GCS) in batches instead of becoming individual Firestore
  /// docs. Everything else (screenshot, page_view, post_click, ...) stays in
  /// Firestore. Kept in one place so the two queries below can't drift apart.
  static const List<String> offloadedEventTypes = ['content_visible', 'content_exposure'];

  /// Get unsynced events for the Firestore path — EXCLUDES the high-frequency
  /// content event types (those are handled by getUnsyncedContentEvents).
  /// Ordered newest-first so recent data syncs before old backlog.
  Future<List<Event>> getUnsyncedEvents({int? limit}) {
    final query = select(events)
      ..where((e) =>
          e.synced.equals(false) &
          e.syncRetryCount.isSmallerThanValue(maxSyncRetries) &
          e.eventType.isNotIn(offloadedEventTypes))
      ..orderBy([(e) => OrderingTerm.desc(e.timestamp)]);
    if (limit != null) {
      query.limit(limit);
    }
    return query.get();
  }

  /// Get a BOUNDED batch of unsynced content events (the offloaded types) for
  /// the GCS path. Ordered by session then time so a batch groups cleanly into
  /// per-session files. Caller processes one bounded batch at a time (OOM-safe).
  Future<List<Event>> getUnsyncedContentEvents({int limit = 300}) {
    return (select(events)
          ..where((e) =>
              e.synced.equals(false) &
              e.syncRetryCount.isSmallerThanValue(maxSyncRetries) &
              e.eventType.isIn(offloadedEventTypes))
          ..orderBy([
            (e) => OrderingTerm.asc(e.sessionId),
            (e) => OrderingTerm.asc(e.timestamp),
          ])
          ..limit(limit))
        .get();
  }

  /// Mark events as synced
  Future<int> markEventsAsSynced(List<String> eventIds) {
    return (update(events)..where((e) => e.id.isIn(eventIds)))
        .write(const EventsCompanion(synced: Value(true)));
  }

  /// Increment sync retry count for failed events
  Future<void> incrementSyncRetryCount(List<String> eventIds) async {
    for (final id in eventIds) {
      await customStatement(
        'UPDATE events SET sync_retry_count = sync_retry_count + 1 WHERE id = ?',
        [id],
      );
    }
  }

  /// Events that have exhausted [maxSyncRetries] and are excluded from every
  /// unsynced query — they are NOT lost (still synced=false on disk, never
  /// pruned) but are no longer being uploaded. Surfaced so the app can report
  /// and requeue them instead of silently abandoning research data.
  Future<int> getStuckEventCount() async {
    final count = countAll();
    final query = selectOnly(events)
      ..addColumns([count])
      ..where(events.synced.equals(false) &
          events.syncRetryCount.isBiggerOrEqualValue(maxSyncRetries));
    final result = await query.getSingle();
    return result.read(count) ?? 0;
  }

  /// Reset the retry counter on stuck events so they get another full round of
  /// attempts. Called on a slow time-gated cadence: this is what rescues events
  /// that hit the cap during a transient outage (e.g. >2.5 min offline makes
  /// every in-flight event exhaust its 5 retries). Returns rows requeued.
  Future<int> requeueStuckEvents() async {
    return (update(events)
          ..where((e) =>
              e.synced.equals(false) &
              e.syncRetryCount.isBiggerOrEqualValue(maxSyncRetries)))
        .write(const EventsCompanion(syncRetryCount: Value(0)));
  }

  /// Get event count
  Future<int> getEventCount() async {
    final count = countAll();
    final query = selectOnly(events)..addColumns([count]);
    final result = await query.getSingle();
    return result.read(count) ?? 0;
  }

  /// Get event count by type
  Future<Map<String, int>> getEventCountByType() async {
    final query = selectOnly(events)
      ..addColumns([events.eventType, countAll()])
      ..groupBy([events.eventType]);

    final results = await query.get();
    return {
      for (var row in results)
        row.read(events.eventType)!: row.read(countAll()) ?? 0,
    };
  }

  /// Delete all events
  Future<int> deleteAllEvents() {
    return delete(events).go();
  }

  // ==========================================================================
  // SESSION QUERIES
  // ==========================================================================

  /// Insert a new session
  Future<int> insertSession(SessionsCompanion session) {
    return into(sessions).insert(session);
  }

  /// Get current session (not ended)
  Future<Session?> getCurrentSession(String participantId) {
    return (select(sessions)
          ..where((s) =>
              s.participantId.equals(participantId) & s.endedAt.isNull())
          ..limit(1))
        .getSingleOrNull();
  }

  /// End a session
  Future<int> endSession(String sessionId, DateTime endTime) {
    return (update(sessions)..where((s) => s.id.equals(sessionId)))
        .write(SessionsCompanion(endedAt: Value(endTime)));
  }

  /// Increment session event count
  Future<void> incrementSessionEventCount(String sessionId) async {
    final session = await (select(sessions)
          ..where((s) => s.id.equals(sessionId)))
        .getSingle();

    await (update(sessions)..where((s) => s.id.equals(sessionId))).write(
      SessionsCompanion(
        eventCount: Value(session.eventCount + 1),
      ),
    );
  }

  // ==========================================================================
  // OCR RESULTS QUERIES
  // ==========================================================================

  /// Insert a new OCR result — at most ONE row per event.
  ///
  /// 2026-12-03: seven phones (Android and iOS, app 1.0.30) had two ocr_results
  /// rows for some screenshot events. The upload path read the row with
  /// getSingleOrNull(), which throws Drift's "Expected exactly one result, but
  /// found more than one!" — so every upload of those screenshots failed, the
  /// image was re-sent on each retry and the event document never reached
  /// Firestore. Nothing in the current code should insert twice for one event;
  /// until the cause is known the table is kept single-row here: a second
  /// result upgrades the existing row in place when it adds text, otherwise it
  /// is dropped.
  Future<int> insertOcrResult(OcrResultsCompanion result) async {
    final eventId = result.eventId.present ? result.eventId.value : null;
    if (eventId == null) return into(ocrResults).insert(result);
    final existing = await getOcrResultsForEvent(eventId);
    if (existing.isEmpty) return into(ocrResults).insert(result);
    final keep = preferredOcrResult(existing)!;
    final newText = result.extractedText.present ? result.extractedText.value : '';
    if (newText.isNotEmpty && keep.extractedText.isEmpty) {
      await (update(ocrResults)..where((o) => o.id.equals(keep.id))).write(OcrResultsCompanion(
        extractedText: result.extractedText,
        wordCount: result.wordCount,
        processingTimeMs: result.processingTimeMs,
        processedAt: Value(DateTime.now()),
        synced: const Value(false),
      ));
    }
    print('[Database] ocr_results already has ${existing.length} row(s) for event $eventId — not inserting another');
    return 0;
  }

  /// Every OCR row for an event (expected: one; see [insertOcrResult]).
  Future<List<OcrResult>> getOcrResultsForEvent(String eventId) {
    return (select(ocrResults)..where((o) => o.eventId.equals(eventId))).get();
  }

  /// Get OCR result for an event. Never throws on duplicates: when an event
  /// has several rows the one with recognised text wins (see
  /// [preferredOcrResult]).
  Future<OcrResult?> getOcrResultForEvent(String eventId) async {
    return preferredOcrResult(await getOcrResultsForEvent(eventId));
  }

  /// Pure: the row an upload should carry when an event has more than one.
  /// Real recognition (processingTimeMs >= 0) beats the -1 "not recognised"
  /// placeholder, more text beats less, then the most recently processed.
  static OcrResult? preferredOcrResult(List<OcrResult> rows) {
    if (rows.isEmpty) return null;
    final sorted = List<OcrResult>.of(rows)
      ..sort((a, b) {
        final aReal = (a.processingTimeMs ?? 0) >= 0 ? 1 : 0;
        final bReal = (b.processingTimeMs ?? 0) >= 0 ? 1 : 0;
        if (aReal != bReal) return bReal - aReal;
        if (a.extractedText.length != b.extractedText.length) {
          return b.extractedText.length - a.extractedText.length;
        }
        return b.processedAt.compareTo(a.processedAt);
      });
    return sorted.first;
  }

  /// Get count of unsynced events (efficient — no row loading)
  Future<int> getUnsyncedEventCount() async {
    final result = await customSelect(
      'SELECT COUNT(*) AS c FROM events WHERE synced = 0 AND sync_retry_count < ?',
      variables: [Variable.withInt(maxSyncRetries)],
    ).getSingle();
    return result.data['c'] as int;
  }

  /// Get count of unsynced OCR results (efficient)
  Future<int> getUnsyncedOcrCount() async {
    final result = await customSelect(
      'SELECT COUNT(*) AS c FROM ocr_results WHERE synced = 0',
    ).getSingle();
    return result.data['c'] as int;
  }

  /// Get count of unsynced EMA responses (efficient)
  Future<int> getUnsyncedEmaCount() async {
    final result = await customSelect(
      'SELECT COUNT(*) AS c FROM ema_responses WHERE synced = 0',
    ).getSingle();
    return result.data['c'] as int;
  }

  /// Get unsynced OCR results
  Future<List<OcrResult>> getUnsyncedOcrResults({int? limit}) {
    final query = select(ocrResults)..where((o) => o.synced.equals(false));
    if (limit != null) {
      query.limit(limit);
    }
    return query.get();
  }

  /// Mark OCR results as synced
  Future<int> markOcrResultsAsSynced(List<String> resultIds) {
    return (update(ocrResults)..where((o) => o.id.isIn(resultIds)))
        .write(const OcrResultsCompanion(synced: Value(true)));
  }

  /// Get OCR result count
  Future<int> getOcrResultCount() async {
    final count = countAll();
    final query = selectOnly(ocrResults)..addColumns([count]);
    final result = await query.getSingle();
    return result.read(count) ?? 0;
  }

  /// Every screenshot file path an event row still references, with whether
  /// EVERY referencing event is synced and has an OCR result (deduped events
  /// share one file, so the file is only done when all of them are). Used by
  /// the local-media sweep; the file path lives in the event's JSON data.
  Future<Map<String, ({bool synced, bool ocrDone})>> getReferencedScreenshotFiles() async {
    final rows = await customSelect(
      "SELECT json_extract(e.data, '\$.filePath') AS fp, "
      '       MIN(e.synced) AS all_synced, '
      '       MIN(CASE WHEN o.id IS NULL THEN 0 ELSE 1 END) AS all_ocr '
      'FROM events e LEFT JOIN ocr_results o ON e.id = o.event_id '
      "WHERE e.event_type = 'screenshot' AND json_extract(e.data, '\$.filePath') IS NOT NULL "
      'GROUP BY fp',
      readsFrom: {events, ocrResults},
    ).get();
    final out = <String, ({bool synced, bool ocrDone})>{};
    for (final r in rows) {
      final fp = r.data['fp'] as String?;
      if (fp == null) continue;
      out[fp] = (synced: (r.data['all_synced'] as int? ?? 0) == 1,
                 ocrDone: (r.data['all_ocr'] as int? ?? 0) == 1);
    }
    return out;
  }

  /// Rewrite every stored screenshot / HTML file path whose prefix is not the
  /// current documents directory (iOS renames the app container on every
  /// update — see LocalPathRebase). Returns (screenshotRows, htmlRows,
  /// oldPrefixes). Must run before anything that opens those files: the
  /// launch sweep, OCR, uploads, the cache valve.
  Future<({int screenshotRows, int htmlRows, Set<String> oldPrefixes})> rebaseStoredPaths(String docsDir) async {
    final root = docsDir.endsWith('/') ? docsDir.substring(0, docsDir.length - 1) : docsDir;
    final prefix = '$root/';
    final prefixes = <String>{};
    int shots = 0, html = 0;

    final shotRows = await customSelect(
      "SELECT id, json_extract(data, '\$.filePath') AS fp FROM events "
      "WHERE event_type = 'screenshot' AND json_extract(data, '\$.filePath') IS NOT NULL "
      'AND substr(json_extract(data, \'\$.filePath\'), 1, ?) != ?',
      variables: [Variable.withInt(prefix.length), Variable.withString(prefix)],
      readsFrom: {events},
    ).get();
    final htmlRows = await customSelect(
      'SELECT id, file_path FROM html_captures WHERE substr(file_path, 1, ?) != ?',
      variables: [Variable.withInt(prefix.length), Variable.withString(prefix)],
      readsFrom: {htmlCaptures},
    ).get();
    if (shotRows.isEmpty && htmlRows.isEmpty) {
      return (screenshotRows: 0, htmlRows: 0, oldPrefixes: prefixes);
    }

    await transaction(() async {
      for (final r in shotRows) {
        final fp = r.data['fp'] as String?;
        final np = fp == null ? null : LocalPathRebase.rebase(fp, root);
        if (np == null) continue;
        prefixes.add(LocalPathRebase.prefixOf(fp!) ?? '?');
        await customStatement(
          "UPDATE events SET data = json_set(data, '\$.filePath', ?) WHERE id = ?",
          [np, r.data['id'] as String],
        );
        shots++;
      }
      for (final r in htmlRows) {
        final fp = r.data['file_path'] as String;
        final np = LocalPathRebase.rebase(fp, root);
        if (np == null) continue;
        prefixes.add(LocalPathRebase.prefixOf(fp) ?? '?');
        await customStatement('UPDATE html_captures SET file_path = ? WHERE id = ?', [np, r.data['id'] as String]);
        html++;
      }
    });
    return (screenshotRows: shots, htmlRows: html, oldPrefixes: prefixes);
  }

  /// The participant id on the most recent event row, if any (for system
  /// events that are not tied to a session).
  Future<String?> getLatestParticipantId() async {
    final r = await customSelect('SELECT participant_id FROM events ORDER BY timestamp DESC LIMIT 1',
        readsFrom: {events}).getSingleOrNull();
    return r?.data['participant_id'] as String?;
  }

  /// Every HTML file path still referenced by an html_captures row.
  Future<Set<String>> getReferencedHtmlFiles() async {
    final rows = await customSelect('SELECT file_path FROM html_captures', readsFrom: {htmlCaptures}).get();
    return rows.map((r) => r.data['file_path'] as String).toSet();
  }

  /// Get pending OCR count (screenshot events without OCR results)
  Future<int> getPendingOcrCount() async {
    final result = await customSelect(
      'SELECT COUNT(*) AS c FROM events e '
      'LEFT JOIN ocr_results o ON e.id = o.event_id '
      'WHERE e.event_type = ? AND o.id IS NULL',
      variables: [Variable.withString('screenshot')],
    ).getSingle();
    return result.data['c'] as int;
  }

  // ==========================================================================
  // HTML CAPTURE QUERIES
  // ==========================================================================

  /// Insert a new HTML capture
  Future<int> insertHtmlCapture(HtmlCapturesCompanion capture) {
    return into(htmlCaptures).insert(capture);
  }

  /// Get unsynced HTML captures, oldest first. [excludeIds] (rows that failed
  /// earlier in the same stage run) are skipped so they cannot pin the head
  /// of the queue; the list is capped well below SQLite's variable limit.
  Future<List<HtmlCapture>> getUnsyncedHtmlCaptures({int? limit, List<String> excludeIds = const []}) {
    final ids = excludeIds.take(900).toList();
    final query = select(htmlCaptures)
      ..where((h) => ids.isEmpty ? h.synced.equals(false) : (h.synced.equals(false) & h.id.isNotIn(ids)))
      // Least-failed first, then oldest: a page that keeps failing (slow link,
      // oversized page) sinks behind fresh ones instead of heading the queue
      // on every launch. Pages are never dropped; they just wait their turn.
      ..orderBy([(h) => OrderingTerm.asc(h.failureCount), (h) => OrderingTerm.asc(h.capturedAt)]);
    if (limit != null) {
      query.limit(limit);
    }
    return query.get();
  }

  /// Count of unsynced HTML captures (COUNT, not a row load).
  Future<int> getUnsyncedHtmlCaptureCount() async {
    final c = countAll();
    final q = selectOnly(htmlCaptures)..addColumns([c])..where(htmlCaptures.synced.equals(false));
    return (await q.getSingle()).read(c) ?? 0;
  }

  /// When the oldest still-unsent HTML page was captured (null when none).
  /// Reported in the sync diagnostics so a growing backlog is visible from
  /// the dashboard, not only from the phone.
  Future<DateTime?> getOldestUnsyncedHtmlCaptureAt() async {
    final q = select(htmlCaptures)
      ..where((h) => h.synced.equals(false))
      ..orderBy([(h) => OrderingTerm.asc(h.capturedAt)])
      ..limit(1);
    return (await q.getSingleOrNull())?.capturedAt;
  }

  /// The local event rows for [ids] (missing ids are simply absent). Used by
  /// the HTML stages to copy the event's own identity fields into their
  /// merge-writes, so a write that lands before the screenshot event itself
  /// creates a rules-valid document instead of being rejected.
  Future<Map<String, Event>> getEventsByIds(List<String> ids) async {
    final out = <String, Event>{};
    for (var i = 0; i < ids.length; i += 500) {
      final chunk = ids.sublist(i, math.min(i + 500, ids.length));
      final rows = await (select(events)..where((e) => e.id.isIn(chunk))).get();
      for (final r in rows) out[r.id] = r;
    }
    return out;
  }

  /// Count of unsynced HTML status logs (COUNT, not a row load).
  Future<int> getUnsyncedHtmlStatusLogCount() async {
    final c = countAll();
    final q = selectOnly(htmlStatusLogs)..addColumns([c])..where(htmlStatusLogs.synced.equals(false));
    return (await q.getSingle()).read(c) ?? 0;
  }

  /// Mark HTML captures as synced
  /// One more failed upload attempt for this capture (persisted; see
  /// getUnsyncedHtmlCaptures ordering).
  Future<void> incrementHtmlCaptureFailure(String captureId) async {
    await customUpdate(
      'UPDATE html_captures SET failure_count = failure_count + 1 WHERE id = ?',
      variables: [Variable.withString(captureId)],
      updates: {htmlCaptures},
    );
  }

  Future<int> markHtmlCapturesAsSynced(List<String> captureIds) {
    return (update(htmlCaptures)..where((h) => h.id.isIn(captureIds)))
        .write(const HtmlCapturesCompanion(synced: Value(true)));
  }

  // ==========================================================================
  // HTML STATUS LOG QUERIES
  // ==========================================================================

  /// Insert a new HTML status log entry
  Future<int> insertHtmlStatusLog(HtmlStatusLogsCompanion log) {
    return into(htmlStatusLogs).insert(log);
  }

  /// Get unsynced HTML status logs
  Future<List<HtmlStatusLog>> getUnsyncedHtmlStatusLogs({int? limit}) {
    final query = select(htmlStatusLogs)..where((h) => h.synced.equals(false));
    if (limit != null) {
      query.limit(limit);
    }
    return query.get();
  }

  /// Mark HTML status logs as synced
  Future<int> markHtmlStatusLogsSynced(List<String> logIds) {
    return (update(htmlStatusLogs)..where((h) => h.id.isIn(logIds)))
        .write(const HtmlStatusLogsCompanion(synced: Value(true)));
  }

  /// Get pending HTML sync count (captures + status logs). Used every sync
  /// cycle — it used to load every pending row (11k on a backlogged device)
  /// just to count them.
  Future<int> getPendingHtmlSyncCount() async {
    return await getUnsyncedHtmlCaptureCount() + await getUnsyncedHtmlStatusLogCount();
  }

  // ==========================================================================
  // EMA RESPONSE QUERIES
  // ==========================================================================

  /// Insert a new EMA response
  Future<int> insertEmaResponse(EmaResponsesCompanion response) {
    return into(emaResponses).insert(response);
  }

  /// Get unsynced EMA responses
  Future<List<EmaResponse>> getUnsyncedEmaResponses({int? limit}) {
    final query = select(emaResponses)..where((e) => e.synced.equals(false));
    if (limit != null) {
      query.limit(limit);
    }
    return query.get();
  }

  /// Mark EMA responses as synced
  Future<int> markEmaResponsesAsSynced(List<String> responseIds) {
    return (update(emaResponses)..where((e) => e.id.isIn(responseIds)))
        .write(const EmaResponsesCompanion(synced: Value(true)));
  }

  /// Get screenshot events pending OCR processing
  Future<List<Event>> getScreenshotsPendingOcr({int? limit, List<String> excludeIds = const []}) async {
    final limitClause = limit != null ? 'LIMIT $limit' : '';
    // Ids deferred this session are skipped so they cannot pin the head of
    // the oldest-first queue (SQLite's variable limit is far above this list).
    final ids = excludeIds.take(900).toList();
    final excludeClause = ids.isEmpty ? '' : 'AND e.id NOT IN (${List.filled(ids.length, '?').join(',')}) ';
    final rows = await customSelect(
      'SELECT e.* FROM events e '
      'LEFT JOIN ocr_results o ON e.id = o.event_id '
      'WHERE e.event_type = ? AND o.id IS NULL '
      '$excludeClause'
      'ORDER BY e.timestamp ASC $limitClause',
      variables: [Variable.withString('screenshot'), ...ids.map(Variable.withString)],
      readsFrom: {events, ocrResults},
    ).get();

    return rows.map((row) => Event(
      id: row.data['id'] as String,
      sessionId: row.data['session_id'] as String,
      participantId: row.data['participant_id'] as String,
      eventType: row.data['event_type'] as String,
      timestamp: DateTime.fromMillisecondsSinceEpoch((row.data['timestamp'] as int) * 1000),
      platform: row.data['platform'] as String,
      url: row.data['url'] as String?,
      data: row.data['data'] as String,
      synced: (row.data['synced'] as int) == 1,
      syncRetryCount: row.data['sync_retry_count'] as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch((row.data['created_at'] as int) * 1000),
    )).toList();
  }

  // ==========================================================================
  // LOCAL SAFETY ALERTS (persisted locally, synced through upload pipeline)
  // ==========================================================================

  Future<int> insertLocalSafetyAlert(LocalSafetyAlertsCompanion alert) {
    return into(localSafetyAlerts).insert(alert);
  }

  Future<List<LocalSafetyAlert>> getUnsyncedSafetyAlerts({int? limit}) {
    final query = select(localSafetyAlerts)
      ..where((a) => a.synced.equals(false));
    if (limit != null) query.limit(limit);
    return query.get();
  }

  Future<int> markSafetyAlertsSynced(List<String> alertIds) {
    return (update(localSafetyAlerts)..where((a) => a.id.isIn(alertIds)))
        .write(const LocalSafetyAlertsCompanion(synced: Value(true)));
  }

  // ==========================================================================
  // DATA RETENTION
  // ==========================================================================

  /// Prune synced local data older than [retentionDays] to prevent
  /// unbounded database growth. Only deletes rows that have been
  /// successfully synced. Returns total rows deleted.
  Future<int> pruneOldSyncedData({int retentionDays = 7}) async {
    final cutoff = DateTime.now().subtract(Duration(days: retentionDays));
    int totalDeleted = 0;

    // Prune synced events — but DON'T prune a screenshot event that still has
    // no OCR result yet (OCR runs on-device and can lag behind capture; pruning
    // the event + its already-deleted local file would permanently lose the
    // extracted text). A 30-day hard cap prevents retaining an OCR-less
    // screenshot forever. Non-screenshot events prune at the normal cutoff.
    final ocrHardCap = DateTime.now().subtract(const Duration(days: 30));
    final eventsDeleted = await (delete(events)
          ..where((e) =>
              e.synced.equals(true) &
              e.createdAt.isSmallerThanValue(cutoff) &
              (e.eventType.equals('screenshot').not() |
                  e.createdAt.isSmallerThanValue(ocrHardCap) |
                  existsQuery(select(ocrResults)..where((o) => o.eventId.equalsExp(e.id))))))
        .go();
    totalDeleted += eventsDeleted;

    // Prune synced HTML status logs (fastest-growing table: 1 row/sec)
    final htmlLogsDeleted = await (delete(htmlStatusLogs)
          ..where((h) => h.synced.equals(true) & h.capturedAt.isSmallerThanValue(cutoff)))
        .go();
    totalDeleted += htmlLogsDeleted;

    // Prune synced HTML captures
    final htmlCapturesDeleted = await (delete(htmlCaptures)
          ..where((h) => h.synced.equals(true) & h.capturedAt.isSmallerThanValue(cutoff)))
        .go();
    totalDeleted += htmlCapturesDeleted;

    // Prune synced OCR results
    final ocrDeleted = await (delete(ocrResults)
          ..where((o) => o.synced.equals(true) & o.processedAt.isSmallerThanValue(cutoff)))
        .go();
    totalDeleted += ocrDeleted;

    // Prune synced EMA responses
    final emaDeleted = await (delete(emaResponses)
          ..where((e) => e.synced.equals(true) & e.completedAt.isSmallerThanValue(cutoff)))
        .go();
    totalDeleted += emaDeleted;

    if (totalDeleted > 0) {
      print('[Database] Pruned $totalDeleted synced rows older than $retentionDays days '
          '(events: $eventsDeleted, htmlLogs: $htmlLogsDeleted, htmlCaptures: $htmlCapturesDeleted, '
          'ocr: $ocrDeleted, ema: $emaDeleted)');
    }

    return totalDeleted;
  }
}

// ============================================================================
// DATABASE CONNECTION
// ============================================================================

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(path.join(dbFolder.path, 'smerb.db'));
    // Since 2026-11-24 a background isolate (OS-scheduled upload, see
    // background_upload_scheduler.dart) can hold a second connection to this
    // file while the app is launching or shutting down. SQLite serialises the
    // writers; without a busy timeout the loser would get SQLITE_BUSY at once
    // instead of waiting its turn.
    return NativeDatabase(file, setup: (raw) => raw.execute('PRAGMA busy_timeout = 5000;'));
  });
}

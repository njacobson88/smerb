import 'dart:async';
import 'dart:io' show Platform;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:app_links/app_links.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'firebase_options.dart';
import 'core/config/environment_config.dart';
import 'features/browser/screens/browser_screen.dart';
import 'features/debug/screens/debug_screen.dart';
import 'features/storage/database/database.dart';
import 'features/capture/services/capture_service.dart';
import 'features/settings/services/pause_service.dart';
import 'features/sync/services/upload_service.dart';
import 'features/sync/services/background_sync_service.dart';
import 'features/sync/services/background_upload_scheduler.dart';
import 'features/ocr/services/ocr_service.dart';
import 'features/onboarding/services/participant_service.dart';
import 'features/onboarding/services/enrollment_link_service.dart';
import 'features/onboarding/screens/enrollment_screen.dart';
import 'features/onboarding/screens/study_inactive_screen.dart';
import 'features/onboarding/services/participant_status_service.dart';
import 'features/checkin/services/checkin_service.dart';
import 'features/notifications/services/push_notification_service.dart';
import 'features/notifications/services/app_update_service.dart';

/// Background message handler for FCM (must be top-level)
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  print('[Push] Background message: ${message.notification?.title}');
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Activate Firebase App Check — device attestation for the app's direct
  // Firestore/Storage writes (safety alerts, EMA responses, events).
  // App Check runs in MONITORING mode until enforcement is turned on in the
  // Firebase console, so attestation failures never block participants.
  // Debug builds use the debug provider (register its token in the console).
  //
  // CRITICAL: do NOT await this. The Play Integrity / App Attest handshake can
  // stall on a real release device, and awaiting it here would prevent
  // runApp() from ever running — halting all screenshot capture and sync.
  // Token fetch is lazy and unenforced, so firing it in the background loses
  // nothing. (A previous build awaited this and could hang at launch.)
  if (!kIsWeb) {
    FirebaseAppCheck.instance
        .activate(
          androidProvider:
              kDebugMode ? AndroidProvider.debug : AndroidProvider.playIntegrity,
          appleProvider: kDebugMode
              ? AppleProvider.debug
              : AppleProvider.appAttestWithDeviceCheckFallback,
        )
        .then((_) => print('[AppCheck] Activated'))
        .catchError((e) => print('[AppCheck] Activation failed (non-fatal): $e'));
  }

  // Register background message handler
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  runApp(const SmerbApp());
}

class SmerbApp extends StatelessWidget {
  const SmerbApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SocialScope',
      navigatorKey: appNavigatorKey,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4A6CF7),
          primary: const Color(0xFF4A6CF7),
          secondary: const Color(0xFF7B61FF),
          brightness: Brightness.light,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Color(0xFF1A1A2E),
          elevation: 0.5,
          surfaceTintColor: Colors.transparent,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF4A6CF7),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
      home: const AppInitializer(),
      builder: (context, child) {
        if (!EnvConfig.isDev) return child!;
        // Show bright orange DEV banner at the top of the app
        return Column(
          children: [
            Container(
              color: Colors.orange,
              width: double.infinity,
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: const SafeArea(
                bottom: false,
                child: Text(
                  'DEV ENVIRONMENT',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
            Expanded(child: child!),
          ],
        );
      },
    );
  }
}

/// Initializes services and shows main screen or enrollment
class AppInitializer extends StatefulWidget {
  const AppInitializer({super.key});

  @override
  State<AppInitializer> createState() => _AppInitializerState();
}

class _AppInitializerState extends State<AppInitializer> with WidgetsBindingObserver {
  late final AppDatabase _database;
  late final ParticipantService _participantService;
  EnrollmentLinkService? _enrollLinkService;
  AppLinks? _appLinks;
  StreamSubscription<Uri>? _linkSub;
  CaptureService? _captureService;
  UploadService? _uploadService;
  OcrService? _ocrService;
  BackgroundSyncService? _backgroundSyncService;
  PushNotificationService? _pushService;

  bool _initialized = false;
  bool _enrolled = false;
  ParticipantStatus? _status; // null until checked; gates the whole app

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    // Handle app lifecycle changes for background sync
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      // App going to background - trigger immediate sync
      print('[App] App pausing - triggering sync');
      _backgroundSyncService?.syncNow();
      // Hidden (not merely covered by a dialog) with a real backlog: hand the
      // rest to the OS-scheduled drain task so uploads outlive the app.
      if (state == AppLifecycleState.paused) _maybeRequestDrain();
    } else if (state == AppLifecycleState.resumed) {
      // App coming back to foreground - ensure sync is running
      print('[App] App resumed');
      if (_backgroundSyncService != null && !_backgroundSyncService!.isRunning) {
        _backgroundSyncService!.start();
      }
      // The live engine is back; drop the drain task (and its Android
      // notification). It is re-enqueued the next time the app is hidden.
      if (_uploadService != null) BackgroundUploadScheduler.cancelDrain();
      // Re-check enrolment status so a participant deactivated from the
      // dashboard stops interacting with the app without needing a reinstall.
      _refreshParticipantStatus();
    }
  }

  Future<void> _initialize() async {
    // Initialize database
    _database = AppDatabase();

    // Initialize participant service
    _participantService = ParticipantService();
    _enrollLinkService =
        EnrollmentLinkService(participantService: _participantService);

    // Listen for enrollment deep links arriving while the app is running.
    _appLinks = AppLinks();
    _linkSub = _appLinks!.uriLinkStream.listen(
      _handleEnrollLink,
      onError: (e) => print('[App] deep link stream error: $e'),
    );

    // Check enrollment status
    var isEnrolled = await _participantService.isEnrolled();

    // Cold start: if the app was opened by an enrollment link and we're not yet
    // enrolled, process it before deciding which screen to show. Best-effort —
    // failure just falls through to the manual enrollment screen.
    if (!isEnrolled) {
      try {
        final initialUri = await _appLinks!.getInitialLink();
        if (initialUri != null &&
            EnrollmentLinkService.isEnrollUri(initialUri)) {
          final pid = await _enrollLinkService!.processUri(initialUri);
          if (pid != null) isEnrolled = true;
        }
      } catch (e) {
        print('[App] initial deep link handling failed: $e');
      }
    }

    if (isEnrolled) {
      await _initializeServices();
      // Resolve enrolment status BEFORE the first frame of the study UI.
      // Building BrowserScreen first let CheckinService.initialize() start
      // scheduling the daily reminders while the status read was still in
      // flight; when the read said "not started yet" the cancel below raced
      // the schedule, and the loser decided whether a pre-start participant
      // got check-in prompts (535291448, 2026-12-17). Fails open: an
      // unreadable status still shows the app.
      await _refreshParticipantStatus();
    }

    setState(() {
      _initialized = true;
      _enrolled = isEnrolled;
    });

    // Check for app updates after UI is ready
    if (isEnrolled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) AppUpdateService.checkForUpdate(context);
      });
    }
  }

  /// Check whether this participant is still actively enrolled. Fails OPEN —
  /// an unreadable status never locks anyone out.
  Future<void> _refreshParticipantStatus() async {
    var status = ParticipantStatus.unknownActive;
    try {
      final pid = await _participantService.getParticipantId();
      if (pid != null) status = await ParticipantStatusService().fetch(pid);
    } catch (e) {
      print('[App] status check failed: $e');
    }
    if (!mounted) return;
    if (status.resolved) {
      // Lock BEFORE cancelling: any CheckinService.scheduleNotifications()
      // still running (or started later) sees the lock and schedules nothing,
      // so the cancel below cannot be undone by a late schedule.
      CheckinService.remindersSuppressed = !status.isActive;
    }
    if (status.resolved && !status.isActive) {
      // Stop the daily check-in reminders on the device — they are scheduled
      // locally and repeat forever, so nothing else would ever cancel them.
      try {
        await _checkinNotificationCanceller();
      } catch (e) {
        print('[App] failed to cancel reminders: $e');
      }
      // Deliberately do NOT stop background sync. The blocking UI already
      // prevents new capture, and any check-ins still queued on the device
      // must be allowed to finish uploading — stopping sync here would
      // strand exactly the data the sync fix was written to rescue.
    }
    if (!mounted) return;
    setState(() => _status = status);
  }

  Future<void> _maybeRequestDrain() async {
    final upload = _uploadService;
    final sync = _backgroundSyncService;
    if (upload == null || sync == null) return;
    try {
      // Android lets a worker become a foreground service only within ~15 s
      // of the app leaving the screen. A drain enqueued while offline would
      // start later, be refused that promotion, and the process would be
      // frozen mid-upload (seen on the API 34 emulator). Offline backlogs are
      // the periodic Wi-Fi job's business.
      if (!await sync.hasNetwork()) return;
      final s = await upload.getSyncStatus();
      final events = s['pendingEvents'] ?? 0;
      final html = s['pendingHtml'] ?? 0;
      final ema = s['pendingEma'] ?? 0;
      if (!BackgroundSyncPlan.shouldDrain(pendingEvents: events, pendingHtml: html, pendingEma: ema)) {
        return;
      }
      await BackgroundUploadScheduler.requestDrain(pendingItems: events + html + ema);
    } catch (e) {
      print('[App] drain request skipped: $e');
    }
  }

  Future<void> _checkinNotificationCanceller() async {
    final svc = CheckinService(database: _database);
    await svc.cancelNotifications();
  }

  Future<PackageInfo?> _safePackageInfo() async {
    try {
      return await PackageInfo.fromPlatform();
    } catch (e) {
      print('[App] package info unavailable: $e');
      return null;
    }
  }

  /// Best-effort: never let version telemetry block or break startup.
  Future<void> _recordAppVersion(String participantId, PackageInfo? pkg) async {
    if (pkg == null) return;
    try {
      await FirebaseFirestore.instance
          .collection(EnvConfig.col('participants'))
          .doc(participantId)
          .set({
        'appVersion': pkg.version,
        'appBuildNumber': int.tryParse(pkg.buildNumber) ?? 0,
        'appVersionUpdatedAt': FieldValue.serverTimestamp(),
        'appPlatform': Platform.isIOS ? 'ios' : 'android',
      }, SetOptions(merge: true)).timeout(const Duration(seconds: 10));
      print('[App] Recorded app version ${pkg.version}+${pkg.buildNumber}');
    } catch (e) {
      print('[App] Failed to record app version: $e');
    }
  }

  Future<void> _initializeServices() async {
    // Get participant ID from service
    final participantId = await _participantService.getParticipantId();
    if (participantId == null) {
      print('[App] Error: No participant ID found');
      return;
    }

    // Initialize capture service with real participant ID
    _captureService = CaptureService(
      database: _database,
      participantId: participantId,
    );

    // Initialize upload service
    _uploadService = UploadService(database: _database);

    // Initialize OCR service
    _ocrService = OcrService(database: _database);

    // Initialize and start background sync service
    _backgroundSyncService = BackgroundSyncService(
      database: _database,
      uploadService: _uploadService!,
      ocrService: _ocrService!,
    );

    // Listen for sync status changes (optional - for UI updates)
    _backgroundSyncService!.onSyncStatusChanged = (status) {
      print('[App] Sync status: ${status.state.name} - '
          'pending: ${status.pendingEvents} events, ${status.pendingOcr} OCR');
    };

    // Initialize pause service (restores persisted pause state)
    await PauseService().init();

    // Start background sync
    _backgroundSyncService!.start();

    // OS-scheduled uploads for when the app is not open (periodic Wi-Fi job,
    // iOS processing task, drain-on-background). Idempotent; never fatal.
    await BackgroundUploadScheduler.ensureScheduled();
    // The app is on screen, so the live engine owns uploads: drop any drain
    // left over from the last time it was hidden (the lifecycle observer does
    // not fire for the initial resumed state).
    await BackgroundUploadScheduler.cancelDrain();

    // Start a session. platform/app_version were previously hardcoded to
    // 'ios' / '1.0.0' for every device, which is wrong on Android and wrong on
    // every release since 1.0.0 — so this told us nothing.
    final pkg = await _safePackageInfo();
    await _captureService!.startSession(
      deviceInfo: {
        'platform': Platform.isIOS ? 'ios' : 'android',
        'app_version': pkg?.version ?? 'unknown',
        'build_number': pkg?.buildNumber ?? 'unknown',
      },
    );

    // Record the installed build on the participant document.
    //
    // There was NO record anywhere of which app version a participant was
    // running: session deviceInfo never leaves the device, and the check-in
    // stamp only exists from 1.0.17. Diagnosing a stale install meant inferring
    // it from which telemetry happened to be missing. This is one small write
    // per launch and makes the answer directly queryable.
    await _recordAppVersion(participantId, pkg);

    // Initialize push notifications
    final pushService = PushNotificationService(participantId: participantId);
    await pushService.initialize();
    _pushService = pushService;

    print('[App] Services initialized for participant: $participantId');
    print('[App] Background sync started (30s interval)');
    print('[App] Push notifications initialized');
  }

  Future<void> _onEnrolled() async {
    // Re-initialize services after enrollment, then resolve status before the
    // study UI appears: participants often enroll at the qualify interview
    // with a start date weeks away.
    await _initializeServices();
    await _refreshParticipantStatus();
    if (mounted) setState(() => _enrolled = true);
  }

  /// Handle an enrollment deep link received while the app is running.
  Future<void> _handleEnrollLink(Uri uri) async {
    if (_enrolled || _enrollLinkService == null) return;
    if (!EnrollmentLinkService.isEnrollUri(uri)) return;
    final pid = await _enrollLinkService!.processUri(uri);
    if (pid != null && mounted) {
      await _initializeServices();
      await _refreshParticipantStatus();
      if (mounted) setState(() => _enrolled = true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _linkSub?.cancel();
    _backgroundSyncService?.dispose();
    _captureService?.endSession();
    _database.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialized) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Initializing SocialScope...'),
            ],
          ),
        ),
      );
    }

    // Show enrollment screen if not enrolled
    if (!_enrolled) {
      return EnrollmentScreen(onEnrolled: _onEnrolled);
    }

    // Status not resolved yet (every enrolled path awaits it before setting
    // _enrolled, so this is a guard, not a state we expect to sit in): keep
    // the splash rather than build the study UI and let it schedule reminders.
    if (_status == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    // Participation ended OR not started yet: block the study UI (no browsing,
    // no capture; the status refresh above already cancelled the reminders).
    // Crisis resources stay reachable.
    if (_status!.resolved && !_status!.isActive) {
      return StudyInactiveScreen(
          reason: _status!.reason, startsOn: _status!.startsOn);
    }

    // Show main app
    return _ServicesProvider(
      database: _database,
      captureService: _captureService!,
      uploadService: _uploadService!,
      ocrService: _ocrService!,
      backgroundSyncService: _backgroundSyncService!,
      participantService: _participantService,
      child: Builder(
        builder: (context) => Navigator(
          onGenerateRoute: (settings) {
            if (settings.name == '/debug') {
              final services = _ServicesProvider.of(context);
              return MaterialPageRoute(
                builder: (_) => DebugScreen(
                  captureService: services.captureService,
                  database: services.database,
                  uploadService: services.uploadService,
                ),
              );
            }
            return MaterialPageRoute(
              builder: (_) => BrowserScreen(
                captureService: _captureService!,
                database: _database,
                uploadService: _uploadService!,
                participantService: _participantService,
                pushService: _pushService,
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Provides services to child widgets
class _ServicesProvider extends InheritedWidget {
  final AppDatabase database;
  final CaptureService captureService;
  final UploadService uploadService;
  final OcrService ocrService;
  final BackgroundSyncService backgroundSyncService;
  final ParticipantService participantService;

  const _ServicesProvider({
    required this.database,
    required this.captureService,
    required this.uploadService,
    required this.ocrService,
    required this.backgroundSyncService,
    required this.participantService,
    required super.child,
  });

  static _ServicesProvider of(BuildContext context) {
    final provider =
        context.dependOnInheritedWidgetOfExactType<_ServicesProvider>();
    assert(provider != null, 'No _ServicesProvider found in context');
    return provider!;
  }

  @override
  bool updateShouldNotify(_ServicesProvider oldWidget) => false;
}

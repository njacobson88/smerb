// CheckinService.remindersSuppressed: while the participant is pre-start or
// ended, scheduleNotifications() must clear the reminder range and schedule
// nothing — whoever calls it (initialize(), the resume self-heal, Settings).
//
// 2026-12-17: 535291448 (start 2026-12-21) got check-in prompts on 1.0.32.
// The app shell showed the study UI before its status read returned, so
// CheckinService.initialize() was mid-flight when the shell cancelled ids 0-9;
// the later of the two won, and on one launch that was the schedule.
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smerb_app/features/checkin/services/checkin_service.dart';
import 'package:smerb_app/features/storage/database/database.dart';

const _channel = MethodChannel('dexterous.com/flutter/local_notifications');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<MethodCall> calls;
  late AppDatabase db;

  setUp(() {
    // The dart plugin registrant does this at app start; tests must do it.
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    calls = [];
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'initialize':
        case 'requestNotificationsPermission':
        case 'areNotificationsEnabled':
          return true;
        case 'pendingNotificationRequests':
          // Echo back what has been scheduled and not cancelled.
          final live = <int>{};
          for (final c in calls) {
            final id = (c.arguments as Map?)?['id'];
            if (c.method == 'zonedSchedule') live.add(id as int);
            if (c.method == 'cancel') live.remove(id);
          }
          return [for (final id in live) {'id': id, 'title': 't', 'body': 'b', 'payload': ''}];
        default:
          return null;
      }
    });
  });

  tearDown(() async {
    CheckinService.remindersSuppressed = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    await db.close();
  });

  List<int> scheduledIds() => [
        for (final c in calls)
          if (c.method == 'zonedSchedule') (c.arguments as Map)['id'] as int
      ];
  List<int> cancelledIds() => [
        for (final c in calls)
          if (c.method == 'cancel') (c.arguments as Map)['id'] as int
      ];

  test('active participant: initialize() schedules the daily reminders', () async {
    CheckinService.remindersSuppressed = false;
    final svc = CheckinService(database: db);
    await svc.initialize();
    expect(scheduledIds(), [0, 1, 2]);
    svc.dispose();
  });

  test('pre-start participant: initialize() cancels and schedules nothing', () async {
    CheckinService.remindersSuppressed = true;
    final svc = CheckinService(database: db);
    await svc.initialize();
    expect(scheduledIds(), isEmpty);
    expect(cancelledIds(), containsAll(List.generate(10, (i) => i)));
    svc.dispose();
  });

  test('lock set while a schedule is in flight: nothing is left scheduled', () async {
    // The shell's status read lands between two window schedules.
    CheckinService.remindersSuppressed = false;
    final svc = CheckinService(database: db);
    var tripped = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      if (call.method == 'zonedSchedule' && !tripped) {
        tripped = true;
        CheckinService.remindersSuppressed = true; // status read: not started
      }
      if (call.method == 'initialize' || call.method == 'areNotificationsEnabled' ||
          call.method == 'requestNotificationsPermission') {
        return true;
      }
      if (call.method == 'pendingNotificationRequests') return <Map>[];
      return null;
    });
    await svc.initialize();
    // Window 0 was scheduled before the lock; the loop noticed and cancelled.
    expect(scheduledIds(), [0]);
    final cancelsAfterSchedule = calls
        .skipWhile((c) => c.method != 'zonedSchedule')
        .where((c) => c.method == 'cancel')
        .map((c) => (c.arguments as Map)['id'])
        .toList();
    expect(cancelsAfterSchedule, contains(0));
    svc.dispose();
  });

  test('lock released: a later scheduleNotifications() schedules again', () async {
    CheckinService.remindersSuppressed = true;
    final svc = CheckinService(database: db);
    await svc.initialize();
    expect(scheduledIds(), isEmpty);
    CheckinService.remindersSuppressed = false; // start day arrived
    await svc.scheduleNotifications();
    expect(scheduledIds(), [0, 1, 2]);
    svc.dispose();
  });
}

// Participant status rule: scheduled future start, 90-day window, manual override.
//
// 2026-12-14: a participant scheduled to start 2027-01-25 installed the app on
// 2026-12-11 and immediately received daily check-in reminders (and the app
// captured), because the rule only ever checked the END of the window.
import 'package:flutter_test/flutter_test.dart';
import 'package:smerb_app/features/onboarding/services/participant_status_service.dart';

void main() {
  final now = DateTime(2026, 12, 14, 9, 30); // local

  group('scheduled future start', () {
    test('string studyStartDate in the future -> inactive + startsOn', () {
      final s = ParticipantStatusService.evaluate(
          {'studyStartDate': '2027-01-25', 'createdAt': '2026-12-11'}, now);
      expect(s.isActive, isFalse);
      expect(s.isScheduled, isTrue);
      expect(s.startsOn, DateTime(2027, 1, 25));
      expect(s.resolved, isTrue);
    });

    test('tomorrow is still scheduled; today is active', () {
      expect(
          ParticipantStatusService.evaluate(
              {'studyStartDate': '2026-12-15'}, now).isScheduled,
          isTrue);
      final today = ParticipantStatusService.evaluate(
          {'studyStartDate': '2026-12-14'}, now);
      expect(today.isActive, isTrue);
      expect(today.isScheduled, isFalse);
    });

    test('start earlier today (any hour) counts as started', () {
      final s = ParticipantStatusService.evaluate(
          {'studyStartDate': '2026-12-14'}, DateTime(2026, 12, 14, 0, 5));
      expect(s.isActive, isTrue);
    });

    test('studyStartDate wins over an earlier enrolledAt', () {
      final s = ParticipantStatusService.evaluate({
        'studyStartDate': '2027-01-04',
        'enrolledAt': '2026-12-11T17:28:00.000',
      }, now);
      expect(s.isScheduled, isTrue);
      expect(s.startsOn, DateTime(2027, 1, 4));
    });
  });

  group('90-day window', () {
    test('day 90 is active, day 91 is complete', () {
      final start = {'studyStartDate': '2026-09-15'};
      expect(
          ParticipantStatusService.evaluate(start, DateTime(2026, 12, 14))
              .isActive,
          isTrue); // 90 days elapsed
      final done = ParticipantStatusService.evaluate(
          start, DateTime(2026, 12, 15)); // 91 days
      expect(done.isActive, isFalse);
      expect(done.isScheduled, isFalse);
      expect(done.reason, 'Study period complete');
    });

    test('no date at all -> active', () {
      expect(ParticipantStatusService.evaluate({}, now).isActive, isTrue);
    });
  });

  group('manual override', () {
    test('manual inactive beats a future start', () {
      final s = ParticipantStatusService.evaluate({
        'manualActiveStatus': false,
        'manualActiveStatusReason': 'Withdrawn',
        'studyStartDate': '2027-01-25',
      }, now);
      expect(s.isActive, isFalse);
      expect(s.isScheduled, isFalse);
      expect(s.reason, 'Withdrawn');
    });

    test('manual active beats a future start (coordinator starts early)', () {
      final s = ParticipantStatusService.evaluate(
          {'manualActiveStatus': true, 'studyStartDate': '2027-01-25'}, now);
      expect(s.isActive, isTrue);
    });
  });
}

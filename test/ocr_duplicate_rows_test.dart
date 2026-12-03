// 2026-12-03: seven phones (Android + iOS, app 1.0.30) logged
// screenshot_upload_failed with Drift's
//   "Bad state: Expected exactly one result, but found more than one!"
// The upload path looked the event's OCR row up with getSingleOrNull(), which
// throws when ocr_results holds TWO rows for one event — after the image had
// already been uploaded. Those screenshots therefore never got their Firestore
// document and were re-uploaded on every retry (5 per 2-hour requeue).
//
// This file (1) reproduces the field error against the real schema, (2) pins
// the tolerant read and (3) pins the single-row insert that keeps it from
// recurring. Both the thrown message and the surviving row are asserted.
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smerb_app/features/storage/database/database.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> screenshotEvent(String id) => db.insertEvent(EventsCompanion(
        id: Value(id), sessionId: const Value('s'), participantId: const Value('p'),
        eventType: const Value('screenshot'), timestamp: Value(DateTime(2026, 12, 1)),
        platform: const Value('reddit'),
        data: const Value('{"filePath": "/x/screenshots/a.jpg", "fileSize": 10}'),
      ));

  // Raw insert, bypassing the single-row guard: this is the state the phones were in.
  Future<void> rawOcrRow(String id, String eventId,
      {String text = '', int processingTimeMs = 100, DateTime? processedAt, bool synced = false}) =>
      db.into(db.ocrResults).insert(OcrResultsCompanion(
        id: Value(id), eventId: Value(eventId), participantId: const Value('p'),
        sessionId: const Value('s'), extractedText: Value(text),
        wordCount: Value(text.isEmpty ? 0 : text.split(' ').length),
        processingTimeMs: Value(processingTimeMs), capturedAt: Value(DateTime(2026, 12, 1)),
        processedAt: Value(processedAt ?? DateTime(2026, 12, 1, 12)), synced: Value(synced),
      ));

  group('the field error', () {
    test('two rows for one event: getSingleOrNull throws exactly the logged message', () async {
      await screenshotEvent('e1');
      await rawOcrRow('r1', 'e1', text: 'hello world');
      await rawOcrRow('r2', 'e1', text: 'hello world');
      final before = (db.select(db.ocrResults)..where((o) => o.eventId.equals('e1')));
      await expectLater(
        before.getSingleOrNull(),
        throwsA(isA<StateError>().having((e) => e.message, 'message',
            'Expected exactly one result, but found more than one!')),
      );
      // The event is NOT pending OCR (it has rows) — so OCR never "fixes" it,
      // and before this change every upload of e1 failed at this lookup.
      expect(await db.getScreenshotsPendingOcr(), isEmpty);
    });

    test('getOcrResultForEvent no longer throws; it returns one row', () async {
      await screenshotEvent('e1');
      await rawOcrRow('r1', 'e1', text: 'hello world');
      await rawOcrRow('r2', 'e1', text: 'hello world');
      final r = await db.getOcrResultForEvent('e1');
      expect(r, isNotNull);
      expect(r!.eventId, 'e1');
      expect((await db.getOcrResultsForEvent('e1')).length, 2); // rows are never deleted
    });
  });

  group('preferredOcrResult', () {
    OcrResult row(String id, {String text = '', int? ms = 100, DateTime? at}) => OcrResult(
        id: id, eventId: 'e', participantId: 'p', sessionId: 's', extractedText: text,
        wordCount: text.isEmpty ? 0 : text.split(' ').length, processingTimeMs: ms,
        capturedAt: DateTime(2026), processedAt: at ?? DateTime(2026, 12, 1), synced: false);

    test('empty list → null', () => expect(AppDatabase.preferredOcrResult([]), isNull));

    test('a recognised row beats the -1 "not recognised" placeholder', () {
      final r = AppDatabase.preferredOcrResult([row('placeholder', ms: -1), row('real', text: 'a b c')]);
      expect(r!.id, 'real');
      expect(AppDatabase.preferredOcrResult([row('real', text: 'a b c'), row('placeholder', ms: -1)])!.id, 'real');
    });

    test('more text beats less; newest wins a tie', () {
      expect(AppDatabase.preferredOcrResult([row('short', text: 'a'), row('long', text: 'a b c')])!.id, 'long');
      expect(
          AppDatabase.preferredOcrResult([
            row('old', text: 'a b', at: DateTime(2026, 11, 1)),
            row('new', text: 'c d', at: DateTime(2026, 12, 1)),
          ])!.id,
          'new');
    });
  });

  group('insertOcrResult keeps one row per event', () {
    OcrResultsCompanion companion(String id, String eventId, {String text = '', int ms = 100}) =>
        OcrResultsCompanion(
          id: Value(id), eventId: Value(eventId), participantId: const Value('p'),
          sessionId: const Value('s'), extractedText: Value(text),
          wordCount: Value(text.isEmpty ? 0 : text.split(' ').length),
          processingTimeMs: Value(ms), capturedAt: Value(DateTime(2026, 12, 1)),
        );

    test('first insert stored; a second result for the same event adds no row', () async {
      await screenshotEvent('e1');
      await db.insertOcrResult(companion('r1', 'e1', text: 'hello world'));
      await db.insertOcrResult(companion('r2', 'e1', text: 'hello again'));
      final rows = await db.getOcrResultsForEvent('e1');
      expect(rows.length, 1);
      expect(rows.single.id, 'r1');
      expect(rows.single.extractedText, 'hello world'); // a real row is not overwritten
    });

    test('a real result upgrades an empty placeholder in place (same row id)', () async {
      await screenshotEvent('e1');
      await db.insertOcrResult(companion('r1', 'e1', ms: -1)); // "gave up" placeholder
      await db.insertOcrResult(companion('r2', 'e1', text: 'now recognised', ms: 250));
      final rows = await db.getOcrResultsForEvent('e1');
      expect(rows.length, 1);
      expect(rows.single.id, 'r1');
      expect(rows.single.extractedText, 'now recognised');
      expect(rows.single.wordCount, 2);
      expect(rows.single.processingTimeMs, 250);
      expect(rows.single.synced, isFalse); // re-upload the better text
    });

    test('different events are unaffected', () async {
      await screenshotEvent('e1');
      await screenshotEvent('e2');
      await db.insertOcrResult(companion('r1', 'e1', text: 'one'));
      await db.insertOcrResult(companion('r2', 'e2', text: 'two'));
      expect((await db.getOcrResultsForEvent('e1')).single.extractedText, 'one');
      expect((await db.getOcrResultsForEvent('e2')).single.extractedText, 'two');
      expect(await db.getScreenshotsPendingOcr(), isEmpty);
    });
  });
}

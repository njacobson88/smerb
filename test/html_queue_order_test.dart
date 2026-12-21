// HTML upload queue: least-failed first, then oldest (2026-12-21). Three pages
// that kept failing on a slow uplink headed the queue on every launch and
// blocked 6,000 newer ones for days; failure counts now persist in the row.
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smerb_app/features/storage/database/database.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  HtmlCapturesCompanion row(String id, DateTime at) => HtmlCapturesCompanion(
        id: Value(id), eventId: Value('e$id'), participantId: const Value('p'),
        sessionId: const Value('s'), htmlHash: Value('h$id'), filePath: Value('/x/$id.html.gz'),
        charCount: const Value(1000), platform: const Value('ios'), capturedAt: Value(at));

  test('failed pages sink behind fresh ones; order within a tier is oldest first', () async {
    final t = DateTime(2026, 12, 17, 22, 15);
    for (var i = 0; i < 4; i++) {
      await db.into(db.htmlCaptures).insert(row('c$i', t.add(Duration(minutes: i))));
    }
    expect((await db.getUnsyncedHtmlCaptures()).map((c) => c.id), ['c0', 'c1', 'c2', 'c3']);
    await db.incrementHtmlCaptureFailure('c0');
    await db.incrementHtmlCaptureFailure('c0');
    await db.incrementHtmlCaptureFailure('c1');
    expect((await db.getUnsyncedHtmlCaptures()).map((c) => c.id), ['c2', 'c3', 'c1', 'c0']);
    final c0 = (await db.getUnsyncedHtmlCaptures()).firstWhere((c) => c.id == 'c0');
    expect(c0.failureCount, 2);
    // Nothing is dropped: failed pages are still unsynced and still listed.
    expect(await db.getUnsyncedHtmlCaptureCount(), 4);
  });
}

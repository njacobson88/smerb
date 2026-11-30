import 'package:flutter_test/flutter_test.dart';
import 'package:smerb_app/features/sync/services/upload_service.dart';

/// 2026-11-25: getDownloadURL() is a read, which a signed-out phone is not
/// allowed — 963177422 lost its session on 2026-11-12 and every screenshot
/// event failed for 13 days while the images themselves reached Storage.
/// 2026-11-30: minting the token on the phone (1.0.29) is rejected by Storage
/// with HTTP 400, so the app never sets it; a signed-out phone records the
/// token-less canonical URL and the hourly conversion adds the token.
void main() {
  test('matches the URL Firebase Storage serves for a tokened object', () {
    final url = firebaseDownloadUrl(
      'r01-redditx-suicide.firebasestorage.app',
      'screenshots/963177422/d3c22273-1aee-4449-96cb-9f335dfdb939/screenshot_1794346446077.jpg',
      '980cdce0-9235-40d4-a736-c6c3d0ba2362',
    );
    expect(
      url,
      'https://firebasestorage.googleapis.com/v0/b/r01-redditx-suicide.firebasestorage.app/o/'
      'screenshots%2F963177422%2Fd3c22273-1aee-4449-96cb-9f335dfdb939%2Fscreenshot_1794346446077.jpg'
      '?alt=media&token=980cdce0-9235-40d4-a736-c6c3d0ba2362',
    );
    // The token is recoverable from the URL (written to the event as screenshotToken).
    expect(Uri.parse(url).queryParameters['token'], '980cdce0-9235-40d4-a736-c6c3d0ba2362');
  });

  test('without a token the URL still names the object and carries no token param', () {
    final url = firebaseDownloadUrl('b', 'screenshots/p/s/screenshot_1.jpg');
    expect(url, 'https://firebasestorage.googleapis.com/v0/b/b/o/screenshots%2Fp%2Fs%2Fscreenshot_1.jpg?alt=media');
    expect(Uri.parse(url).queryParameters.containsKey('token'), isFalse);
    expect(firebaseDownloadUrl('b', 'x/y.jpg', ''), endsWith('?alt=media'));
  });

  group('resolveDownloadUrl', () {
    test('signed in: uses the tokened URL Storage hands back', () async {
      final url = await resolveDownloadUrl('b', 'screenshots/p/s/a.jpg',
          signedIn: () => true, fetchTokenedUrl: () async => 'https://x/o/a.jpg?alt=media&token=T');
      expect(url, endsWith('token=T'));
    });

    test('signed out: never asks (the read would be denied), records the path-only URL', () async {
      var asked = false;
      final url = await resolveDownloadUrl('b', 'screenshots/p/s/a.jpg', signedIn: () => false,
          fetchTokenedUrl: () async {
        asked = true;
        return 'never';
      });
      expect(asked, isFalse);
      expect(url, 'https://firebasestorage.googleapis.com/v0/b/b/o/screenshots%2Fp%2Fs%2Fa.jpg?alt=media');
    });

    test('a failing or hanging read falls back instead of failing the upload', () async {
      final failed = await resolveDownloadUrl('b', 'x/y.jpg',
          signedIn: () => true, fetchTokenedUrl: () async => throw StateError('permission-denied'));
      expect(failed, endsWith('?alt=media'));
      final hung = await resolveDownloadUrl('b', 'x/y.jpg',
          signedIn: () => true,
          timeout: const Duration(milliseconds: 20),
          fetchTokenedUrl: () => Future.delayed(const Duration(seconds: 5), () => 'late'));
      expect(hung, endsWith('?alt=media'));
    });
  });

  test('encodes every path separator and nothing else surprising', () {
    final url = firebaseDownloadUrl('b', 'html/p/s/page_1.html.gz', 't');
    expect(url, 'https://firebasestorage.googleapis.com/v0/b/b/o/html%2Fp%2Fs%2Fpage_1.html.gz?alt=media&token=t');
  });
}

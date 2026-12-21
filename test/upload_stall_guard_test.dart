import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smerb_app/features/sync/services/upload_service.dart';

/// 2026-11-24: a fixed 30 s upload timeout cut off slow-but-moving uploads and
/// let a stuck one hold the sync cycle for the full 30 s. The guard cut on
/// "no bytes for 10 s" (or a 3-minute hard cap) instead — until 2026-12-21,
/// when that rule turned out to cancel every page over ~140 KB on a slow
/// uplink. Now: 30 s without progress, or a size-scaled wait for the server
/// once every byte has been handed off, still under the 3-minute cap.
void main() {
  final t0 = DateTime(2026, 11, 24, 12, 0, 0);

  group('UploadStallDetector', () {
    test('a moving upload is never stalled, however slow', () {
      final d = UploadStallDetector(startedAt: t0);
      for (var s = 1; s <= 60; s++) {
        d.progress(s * 1000, t0.add(Duration(seconds: s))); // 1 KB/s
        expect(d.stalledReason(t0.add(Duration(seconds: s))), isNull, reason: 'at ${s}s');
      }
      expect(d.bytesTransferred, 60000);
    });

    test('no bytes for the stall window -> stalled, with the byte count', () {
      final d = UploadStallDetector(startedAt: t0);
      d.progress(5000, t0.add(const Duration(seconds: 3)));
      expect(d.stalledReason(t0.add(const Duration(seconds: 32))), isNull); // 29 s since progress
      expect(d.stalledReason(t0.add(const Duration(seconds: 33))), 'no progress for 30s (5000 bytes sent)');
    });

    test('never any bytes -> stalled 30 s after start', () {
      final d = UploadStallDetector(startedAt: t0);
      expect(d.stalledReason(t0.add(const Duration(seconds: 29))), isNull);
      expect(d.stalledReason(t0.add(const Duration(seconds: 30))), startsWith('no progress for 30s'));
    });

    // 2026-12-21: on a slow uplink iOS hands the whole body to the socket at
    // once, so the byte count reaches the total immediately and the real
    // transfer is invisible. The old 10 s rule cancelled every page over
    // ~140 KB on two participants' phones (reproduced at 64 kbps).
    test('all bytes handed off: waits for the server, not for more progress', () {
      final d = UploadStallDetector(startedAt: t0);
      d.progress(160000, t0.add(const Duration(seconds: 1)), totalBytes: 160000);
      expect(d.stalledReason(t0.add(const Duration(seconds: 40))), isNull);
      // 160 KB / 1000 B/s = 160 s allowance (> the 60 s floor)
      expect(d.stalledReason(t0.add(const Duration(seconds: 160))), isNull);
      expect(d.stalledReason(t0.add(const Duration(seconds: 161))),
          'no response for 160s after all 160000 bytes sent');
    });

    test('small body: the 60 s floor applies', () {
      final d = UploadStallDetector(startedAt: t0);
      d.progress(20000, t0.add(const Duration(seconds: 1)), totalBytes: 20000);
      expect(d.stalledReason(t0.add(const Duration(seconds: 60))), isNull);
      expect(d.stalledReason(t0.add(const Duration(seconds: 61))), startsWith('no response for 60s'));
    });

    test('the hard cap scales with body size on a slow link, up to 10 minutes', () {
      // 320 KB still moving at ~1.7 KB/s was cut by the fixed 3-minute cap.
      final d = UploadStallDetector(startedAt: t0);
      d.progress(1000, t0.add(const Duration(seconds: 1)), totalBytes: 320000); // 320 s cap
      expect(d.effectiveHardCap, const Duration(seconds: 320));
      for (var s = 2; s <= 319; s += 20) {
        d.progress(s * 1000, t0.add(Duration(seconds: s)));
      }
      expect(d.stalledReason(t0.add(const Duration(seconds: 319))), isNull);
      expect(d.stalledReason(t0.add(const Duration(seconds: 320))), startsWith('exceeded 320s'));
      // Small or unknown bodies keep the 3-minute cap; huge ones stop at 10 min.
      expect(UploadStallDetector(startedAt: t0).effectiveHardCap, const Duration(minutes: 3));
      final big = UploadStallDetector(startedAt: t0);
      big.progress(1, t0, totalBytes: 5000000);
      expect(big.effectiveHardCap, const Duration(minutes: 10));
    });

    test('repeated identical snapshots do not count as progress', () {
      final d = UploadStallDetector(startedAt: t0);
      d.progress(100, t0.add(const Duration(seconds: 1)));
      for (var s = 2; s <= 31; s++) {
        d.progress(100, t0.add(Duration(seconds: s)));
      }
      expect(d.stalledReason(t0.add(const Duration(seconds: 31))), isNotNull);
    });

    test('hard cap stops even a moving upload', () {
      final d = UploadStallDetector(startedAt: t0, hardCap: const Duration(seconds: 30));
      for (var s = 1; s <= 29; s++) {
        d.progress(s, t0.add(Duration(seconds: s)));
      }
      expect(d.stalledReason(t0.add(const Duration(seconds: 29))), isNull);
      d.progress(30, t0.add(const Duration(seconds: 30)));
      expect(d.stalledReason(t0.add(const Duration(seconds: 30))), 'exceeded 30s (30 bytes sent)');
    });

    test('a stall is classified as a timeout for the diagnostics event', () {
      expect(UploadService.classifyHtmlError(Exception('HTML upload stalled: no progress for 30s (0 bytes sent)')),
          'timeout');
    });
  });

  group('UploadService.connectivityLabel', () {
    test('names the connection, sorted and de-duplicated', () {
      expect(UploadService.connectivityLabel([ConnectivityResult.wifi]), 'wifi');
      expect(UploadService.connectivityLabel([ConnectivityResult.mobile]), 'mobile');
      expect(UploadService.connectivityLabel([ConnectivityResult.none]), 'none');
      expect(UploadService.connectivityLabel([ConnectivityResult.vpn, ConnectivityResult.wifi, ConnectivityResult.wifi]),
          'vpn+wifi');
      expect(UploadService.connectivityLabel([ConnectivityResult.bluetooth]), 'other');
      expect(UploadService.connectivityLabel([]), 'unknown');
    });
  });
}

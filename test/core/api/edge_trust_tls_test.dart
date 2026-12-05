import 'package:flutter_test/flutter_test.dart';
import 'package:gameplane/core/api/client.dart';
import 'package:gameplane/core/api/edge_trust.dart';
import 'package:gameplane/core/api/errors.dart';

import '../../support/edge_fixtures.dart';

/// The edge-build trust of a panel against a real TLS server on 127.0.0.1:
/// the pinned certificate is a trust anchor, so the chain and the address
/// are still checked (spec 047, PR 14 review).
void main() {
  final servers = <TlsPanelServer>[];

  Future<TlsPanelServer> serve(String chain, String key) async {
    final server = await TlsPanelServer.start(chain: chain, key: key);
    servers.add(server);
    return server;
  }

  tearDown(() async {
    for (final s in servers) {
      await s.close();
    }
    servers.clear();
  });

  Matcher refusedWith(String sha256) => throwsA(
    isA<CertificateNotTrusted>().having(
      (e) => e.certificate?.sha256,
      'refused certificate',
      sha256,
    ),
  );

  group('edge build', () {
    test(
      'a pinned self-signed certificate for 127.0.0.1 is accepted',
      () async {
        final server = await serve('pinned.pem', 'pinned.key');
        final probe = await probePanel(
          server.address,
          trustedCertificate: pinnedPin(),
        );
        expect(probe.isGameplane, isTrue);
        expect(server.requests, 1);
      },
    );

    test(
      'the same certificate without a pin is refused and captured',
      () async {
        final server = await serve('pinned.pem', 'pinned.key');
        await expectLater(
          probePanel(server.address),
          refusedWith(pinnedSha256),
        );
        expect(server.requests, 0);
      },
    );

    test('an unpinned certificate is refused and captured', () async {
      final server = await serve('other.pem', 'other.key');
      await expectLater(probePanel(server.address), refusedWith(otherSha256));
      expect(server.requests, 0);
    });

    test('a pin of another certificate does not help', () async {
      final server = await serve('other.pem', 'other.key');
      await expectLater(
        probePanel(server.address, trustedCertificate: pinnedPin()),
        refusedWith(otherSha256),
      );
      expect(server.requests, 0);
    });

    test('a forged chain issued in the pinned name is refused', () async {
      // [leaf issued by "CN=Gameplane test panel" with another key, pinned
      // certificate]: the attack the review found.
      final server = await serve('forged_chain.pem', 'forged.key');
      await expectLater(
        probePanel(server.address, trustedCertificate: pinnedPin()),
        refusedWith(forgedLeafSha256),
      );
      expect(server.requests, 0);
    });

    test(
      'a pinned certificate that does not name 127.0.0.1 is refused',
      () async {
        final server = await serve('wrong_san.pem', 'wrong_san.key');
        final pin = pinOfPem('wrong_san.pem');
        expect(pin.sha256, wrongSanSha256);
        await expectLater(
          probePanel(server.address, trustedCertificate: pin),
          refusedWith(wrongSanSha256),
        );
        expect(server.requests, 0);
      },
    );

    test('a corrupt pin falls back to the platform roots', () async {
      final server = await serve('pinned.pem', 'pinned.key');
      await expectLater(
        probePanel(
          server.address,
          trustedCertificate: PinnedCertificate.fromDer(const <int>[1, 2, 3]),
        ),
        refusedWith(pinnedSha256),
      );
      expect(server.requests, 0);
    });

    test('the capture is reset for each request', () async {
      final refusing = await serve('other.pem', 'other.key');
      // Two refusals in a row each carry the certificate of their own
      // handshake.
      for (var i = 0; i < 2; i++) {
        await expectLater(
          probePanel(refusing.address, trustedCertificate: pinnedPin()),
          refusedWith(otherSha256),
        );
      }
      // The record of one attempt is cleared before the next one.
      final trust = PanelTrust(Uri.parse(refusing.address));
      final http = trust.httpClient();
      addTearDown(() => http.close(force: true));
      trust.beginAttempt();
      await expectLater(getProviders(http, refusing), throwsA(anything));
      expect(trust.lastRefused?.sha256, otherSha256);
      trust.beginAttempt();
      expect(trust.lastRefused, isNull);
      // Pinned and accepted on the next attempt: nothing is captured.
      final accepting = await serve('pinned.pem', 'pinned.key');
      final pinned = PanelTrust(
        Uri.parse(accepting.address),
        pinned: pinnedPin(),
      );
      final ok = pinned.httpClient();
      addTearDown(() => ok.close(force: true));
      pinned.beginAttempt();
      expect(await getProviders(ok, accepting), 200);
      expect(pinned.lastRefused, isNull);
    });
  }, skip: edgeBuild ? false : edgeOnly);

  group('release build', () {
    test('a pin is ignored: TLS uses the platform roots only', () async {
      final server = await serve('pinned.pem', 'pinned.key');
      final client = PanelClient(
        baseUrl: Uri.parse(server.address),
        trustedCertificate: pinnedPin(),
      );
      addTearDown(client.close);
      expect(client.trustedCertificate, isNull);
      await expectLater(
        probePanel(server.address, trustedCertificate: pinnedPin()),
        throwsA(
          isA<CertificateNotTrusted>().having(
            (e) => e.certificate,
            'captured certificate',
            isNull,
          ),
        ),
      );
      expect(server.requests, 0);
    });
  }, skip: edgeBuild ? releaseOnly : false);
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gameplane/core/api/edge_trust.dart';

import '../../support/edge_fixtures.dart';

void main() {
  group('certificateFingerprint', () {
    test('matches openssl for a known DER certificate', () {
      expect(certificateFingerprint(pinnedDer()), pinnedSha256);
    });

    test('matches the FIPS 180-4 test vectors', () {
      expect(
        certificateFingerprint(utf8.encode('abc')),
        'BA:78:16:BF:8F:01:CF:EA:41:41:40:DE:5D:AE:22:23:'
        'B0:03:61:A3:96:17:7A:9C:B4:10:FF:61:F2:00:15:AD',
      );
      expect(
        certificateFingerprint(
          utf8.encode(
            'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq',
          ),
        ),
        '24:8D:6A:61:D2:06:38:B8:E5:C0:26:93:0C:3E:60:39:'
        'A3:3C:E4:59:64:FF:21:67:F6:EC:ED:D4:19:DB:06:C1',
      );
      expect(
        certificateFingerprint(const <int>[]),
        'E3:B0:C4:42:98:FC:1C:14:9A:FB:F4:C8:99:6F:B9:24:'
        '27:AE:41:E4:64:9B:93:4C:A4:95:99:1B:78:52:B8:55',
      );
    });
  });

  group('PinnedCertificate', () {
    test('fromDer keeps the DER and its fingerprint', () {
      final pin = pinnedPin();
      expect(pin.der, pinnedDer());
      expect(pin.sha256, pinnedSha256);
      expect(base64Decode(pin.derBase64), pinnedDer());
    });

    test('pem is one CERTIFICATE block in 64-column lines', () {
      final pem = pinnedPin().pem;
      final lines = pem.split('\n');
      expect(lines.first, '-----BEGIN CERTIFICATE-----');
      expect(lines[lines.length - 2], '-----END CERTIFICATE-----');
      expect(lines.last, isEmpty, reason: 'ends with a newline');
      final body = lines.sublist(1, lines.length - 2);
      for (final line in body.take(body.length - 1)) {
        expect(line.length, 64);
      }
      expect(body.last.length, inInclusiveRange(1, 64));
      // Same text as openssl writes, and it decodes to the same DER.
      expect(pem, fixture('pinned.pem').readAsStringSync());
      expect(base64Decode(body.join()), pinnedDer());
    });

    test('pem round trips through tryParse', () {
      final pin = pinnedPin();
      final parsed = PinnedCertificate.tryParse(
        sha256: pin.sha256,
        derBase64: pin.derBase64,
      );
      expect(parsed, isNotNull);
      expect(parsed, pin);
      expect(parsed!.der, pinnedDer());
      expect(parsed.pem, pin.pem);
    });

    test('tryParse refuses data that is not a valid pin', () {
      final pin = pinnedPin();
      // Fingerprint only (data stored before the DER was kept).
      expect(PinnedCertificate.tryParse(sha256: pin.sha256), isNull);
      expect(PinnedCertificate.tryParse(derBase64: pin.derBase64), isNull);
      expect(PinnedCertificate.tryParse(), isNull);
      // Not base64.
      expect(
        PinnedCertificate.tryParse(sha256: pin.sha256, derBase64: '%%not%%'),
        isNull,
      );
      // Empty DER.
      expect(
        PinnedCertificate.tryParse(sha256: pin.sha256, derBase64: ''),
        isNull,
      );
      // Fingerprint of another certificate.
      expect(
        PinnedCertificate.tryParse(
          sha256: otherSha256,
          derBase64: pin.derBase64,
        ),
        isNull,
      );
    });

    test('equality follows the fingerprint', () {
      expect(pinnedPin(), pinnedPin());
      expect(pinnedPin().hashCode, pinnedPin().hashCode);
      expect(pinnedPin(), isNot(pinOfPem('other.pem')));
    });
  });

  group('CertificateDetails', () {
    test('fingerprint and pin come from the DER', () {
      final details = CertificateDetails(
        subject: 'CN=Gameplane test panel',
        issuer: 'CN=Gameplane test panel',
        validFrom: DateTime.utc(2026),
        validUntil: DateTime.utc(2126),
        der: pinnedDer(),
      );
      expect(details.sha256, pinnedSha256);
      expect(details.pin, pinnedPin());
      expect(details.pin.der, pinnedDer());
    });
  });

  group('PanelTrust', () {
    test('keeps its pin', () {
      final pin = pinnedPin();
      expect(
        PanelTrust(Uri.parse('https://127.0.0.1:8443'), pinned: pin).pinned,
        pin,
      );
      expect(PanelTrust(Uri.parse('https://127.0.0.1:8443')).pinned, isNull);
    });

    test('beginAttempt clears lastRefused', () {
      final trust = PanelTrust(Uri.parse('https://127.0.0.1:8443'))
        ..lastRefused = CertificateDetails(
          subject: 'CN=a',
          issuer: 'CN=a',
          validFrom: DateTime.utc(2026),
          validUntil: DateTime.utc(2027),
          der: pinnedDer(),
        );
      trust.beginAttempt();
      expect(trust.lastRefused, isNull);
    });

    test('httpClient works for a valid pin, no pin and a corrupt pin', () {
      for (final pin in <PinnedCertificate?>[
        pinnedPin(),
        null,
        // Not a certificate: its PEM cannot be loaded, so the context falls
        // back to the platform roots alone.
        PinnedCertificate.fromDer(const <int>[1, 2, 3, 4]),
      ]) {
        final trust = PanelTrust(
          Uri.parse('https://127.0.0.1:8443'),
          pinned: pin,
        );
        expect(() => trust.httpClient().close(force: true), returnsNormally);
        // A second client shares the context.
        expect(() => trust.httpClient().close(force: true), returnsNormally);
      }
    });

    group('refusal callback (local TLS server)', () {
      late TlsPanelServer refusing;

      setUp(() async {
        refusing = await TlsPanelServer.start(
          chain: 'other.pem',
          key: 'other.key',
        );
      });

      tearDown(() => refusing.close());

      Future<void> expectRefused(PanelTrust trust) async {
        final client = trust.httpClient();
        addTearDown(() => client.close(force: true));
        trust.beginAttempt();
        await expectLater(
          getProviders(client, refusing),
          throwsA(isA<HandshakeException>()),
        );
      }

      test('says no and records the panel certificate', () async {
        final trust = PanelTrust(Uri.parse(refusing.address));
        await expectRefused(trust);
        expect(refusing.requests, 0);
        expect(trust.lastRefused, isNotNull);
        expect(trust.lastRefused!.sha256, otherSha256);
        expect(trust.lastRefused!.subject, contains('Gameplane other panel'));
        trust.beginAttempt();
        expect(trust.lastRefused, isNull);
      }, skip: edgeBuild ? false : edgeOnly);

      test('says no even for a pinned panel of another certificate', () async {
        final trust = PanelTrust(
          Uri.parse(refusing.address),
          pinned: pinnedPin(),
        );
        await expectRefused(trust);
        expect(refusing.requests, 0);
        expect(trust.lastRefused?.sha256, otherSha256);
      }, skip: edgeBuild ? false : edgeOnly);

      test('records nothing for another port', () async {
        final trust = PanelTrust(
          Uri.parse('https://127.0.0.1:${refusing.port == 1 ? 2 : 1}'),
        );
        await expectRefused(trust);
        expect(trust.lastRefused, isNull);
      }, skip: edgeBuild ? false : edgeOnly);

      test('records nothing for another host', () async {
        final trust = PanelTrust(
          Uri.parse('https://localhost:${refusing.port}'),
        );
        await expectRefused(trust);
        expect(trust.lastRefused, isNull);
      }, skip: edgeBuild ? false : edgeOnly);
    });
  });
}

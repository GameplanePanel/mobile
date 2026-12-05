import 'package:flutter_test/flutter_test.dart';
import 'package:gameplane/core/api/client.dart';
import 'package:gameplane/core/api/errors.dart';
import 'package:gameplane/features/panels/add_panel_controller.dart';

import '../../support/edge_fixtures.dart';

const String _typed = '127.0.0.1:8443';
const String _address = 'https://127.0.0.1:8443';

CertificateDetails _details(List<int> der) => CertificateDetails(
  subject: 'CN=Gameplane test panel',
  issuer: 'CN=Gameplane test panel',
  validFrom: DateTime.utc(2026),
  validUntil: DateTime.utc(2126),
  der: der,
);

/// Records the probes of an [AddPanelController]. A probe without a pin is
/// refused with [refused]; a probe with a pin is refused with
/// [refusedPinned] when it is set, else it answers as a Gameplane panel.
class _Probes {
  _Probes({required this.refused, this.refusedPinned});

  final CertificateDetails refused;
  CertificateDetails? refusedPinned;
  final List<String> plain = <String>[];
  final List<(String, PinnedCertificate)> pinned =
      <(String, PinnedCertificate)>[];

  Future<PanelProbe> probe(String address) async {
    plain.add(address);
    throw CertificateNotTrusted(certificate: refused);
  }

  Future<PanelProbe> probeTrusted(String address, PinnedCertificate pin) async {
    pinned.add((address, pin));
    final cert = refusedPinned;
    if (cert != null) throw CertificateNotTrusted(certificate: cert);
    return const PanelProbe(isGameplane: true);
  }
}

void main() {
  late _Probes probes;
  late CertificateDetails shown;
  late PinnedCertificate stored;

  setUp(() {
    shown = _details(pinnedDer());
    stored = pinOfPem('other.pem');
    probes = _Probes(refused: shown);
  });

  AddPanelController controller({
    PinnedCertificate? Function(String address)? pinFor,
  }) {
    final c = AddPanelController(
      probe: probes.probe,
      probeTrusted: probes.probeTrusted,
      pinFor: pinFor,
    );
    addTearDown(c.dispose);
    return c;
  }

  group('edge build', () {
    test('a refused certificate is shown', () async {
      final c = controller()..textChanged(_typed);
      expect(await c.submit(), isNull);
      expect(c.problem, AddPanelProblem.certificateNotTrusted);
      expect(c.untrustedCertificate?.sha256, pinnedSha256);
      expect(c.untrustedIsPinned, isFalse);
      expect(probes.plain, [_address]);
    });

    test(
      'trusting a fingerprint other than the shown one is refused',
      () async {
        final c = controller()..textChanged(_typed);
        await c.submit();
        expect(await c.trustCertificate(otherSha256), isNull);
        expect(probes.pinned, isEmpty);
        expect(probes.plain, hasLength(1));
        expect(c.trustedCertificate, isNull);
        expect(c.untrustedCertificate?.sha256, pinnedSha256);
      },
    );

    test('trusting the shown fingerprint probes with that pin', () async {
      final c = controller()..textChanged(_typed);
      await c.submit();
      expect(await c.trustCertificate(pinnedSha256), _address);
      expect(probes.pinned, hasLength(1));
      expect(probes.pinned.single.$1, _address);
      expect(probes.pinned.single.$2, shown.pin);
      expect(probes.pinned.single.$2.der, pinnedDer());
      expect(c.trustedCertificate, shown.pin);
      expect(c.problem, isNull);
    });

    test('re-adding a pinned address probes with the stored pin', () async {
      final asked = <String>[];
      final c = controller(
        pinFor: (address) {
          asked.add(address);
          return address == _address ? stored : null;
        },
      )..textChanged(_typed);
      expect(await c.submit(), _address);
      expect(asked, [_address]);
      expect(probes.plain, isEmpty);
      expect(probes.pinned, hasLength(1));
      expect(probes.pinned.single.$2, stored);
    });

    test('a refused certificate that is already pinned is marked', () async {
      probes.refusedPinned = _details(stored.der);
      final c = controller(pinFor: (_) => stored)..textChanged(_typed);
      expect(await c.submit(), isNull);
      expect(c.untrustedCertificate?.sha256, stored.sha256);
      expect(c.untrustedIsPinned, isTrue);
    });

    test('a changed certificate of a pinned address is not marked', () async {
      probes.refusedPinned = shown;
      final c = controller(pinFor: (_) => stored)..textChanged(_typed);
      expect(await c.submit(), isNull);
      expect(c.untrustedCertificate?.sha256, pinnedSha256);
      expect(c.untrustedIsPinned, isFalse);
    });

    test('typing clears the capture and the chosen pin', () async {
      final c = controller()..textChanged(_typed);
      await c.submit();
      expect(c.untrustedCertificate, isNotNull);
      c.textChanged('$_typed/');
      expect(c.untrustedCertificate, isNull);
      expect(c.untrustedIsPinned, isFalse);
      expect(c.problem, isNull);
      expect(c.address, isNull);

      c.textChanged(_typed);
      await c.submit();
      expect(await c.trustCertificate(pinnedSha256), _address);
      expect(c.trustedCertificate, isNotNull);
      c.textChanged('$_typed/');
      expect(c.trustedCertificate, isNull);
      // The next probe goes without the pin chosen for the old text.
      probes.pinned.clear();
      await c.submit();
      expect(probes.pinned, isEmpty);
      expect(probes.plain, hasLength(3));
    });
  }, skip: edgeBuild ? false : edgeOnly);

  group('release build', () {
    test('no certificate is shown, trusted or pinned', () async {
      final c = controller(pinFor: (_) => stored)..textChanged(_typed);
      expect(await c.submit(), isNull);
      expect(c.problem, AddPanelProblem.certificateNotTrusted);
      expect(c.untrustedCertificate, isNull);
      expect(c.untrustedIsPinned, isFalse);
      expect(await c.trustCertificate(pinnedSha256), isNull);
      expect(c.trustedCertificate, isNull);
      expect(probes.pinned, isEmpty);
      expect(probes.plain, [_address]);
    });
  }, skip: edgeBuild ? releaseOnly : false);
}

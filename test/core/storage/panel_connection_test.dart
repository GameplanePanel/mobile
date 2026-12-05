import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gameplane/core/api/edge_trust.dart';
import 'package:gameplane/core/storage/panel_connection.dart';

import '../../support/edge_fixtures.dart';

PanelConnection _connection({PinnedCertificate? pin}) => PanelConnection(
  panelId: 'p1',
  address: 'https://127.0.0.1:8443',
  accountName: 'Admin',
  instanceName: 'Home',
  trustedCertificate: pin,
);

/// [connection] written as `connection.json` and read back.
PanelConnection _roundTrip(PanelConnection connection) =>
    PanelConnection.fromJson(
      (jsonDecode(jsonEncode(connection.toJson())) as Map<Object?, Object?>)
          .cast(),
    );

void main() {
  test('a pinned certificate is stored as fingerprint and DER', () {
    final pin = pinnedPin();
    final json = _connection(pin: pin).toJson();
    expect(json['trustedCertificate'], pinnedSha256);
    expect(json['trustedCertificateDer'], base64Encode(pinnedDer()));

    final loaded = _roundTrip(_connection(pin: pin));
    expect(loaded.trustedCertificate, pin);
    expect(loaded.trustedCertificate!.sha256, pinnedSha256);
    expect(loaded.trustedCertificate!.der, pinnedDer());
  });

  test('no pin writes no pin fields and loads as not pinned', () {
    final json = _connection().toJson();
    expect(json.containsKey('trustedCertificate'), isFalse);
    expect(json.containsKey('trustedCertificateDer'), isFalse);
    expect(_roundTrip(_connection()).trustedCertificate, isNull);
  });

  test('a stored fingerprint without DER loads as not pinned', () {
    final json = _connection().toJson()..['trustedCertificate'] = pinnedSha256;
    expect(PanelConnection.fromJson(json).trustedCertificate, isNull);
  });

  test('a DER that does not match its fingerprint loads as not pinned', () {
    final json = _connection().toJson()
      ..['trustedCertificate'] = otherSha256
      ..['trustedCertificateDer'] = base64Encode(pinnedDer());
    expect(PanelConnection.fromJson(json).trustedCertificate, isNull);
  });

  test('copyWith keeps the pin unless it is cleared with null', () {
    final pinned = _connection(pin: pinnedPin());
    expect(
      pinned.copyWith(accountName: 'Other').trustedCertificate,
      pinnedPin(),
    );
    final cleared = pinned.copyWith(trustedCertificate: null);
    expect(cleared.trustedCertificate, isNull);
    expect(cleared.toJson().containsKey('trustedCertificate'), isFalse);
    expect(cleared.toJson().containsKey('trustedCertificateDer'), isFalse);
    final other = pinOfPem('other.pem');
    expect(
      _connection().copyWith(trustedCertificate: other).trustedCertificate,
      other,
    );
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gameplane/core/api/edge_trust.dart';
import 'package:gameplane/core/api/errors.dart';
import 'package:gameplane/core/i18n/language_pack.dart';
import 'package:gameplane/core/i18n/translator.dart';
import 'package:gameplane/ui/messages.dart';

import '../support/edge_fixtures.dart';

void main() {
  late Translator t;
  late CertificateDetails refused;

  setUp(() {
    t = Translator(
      language: 'en',
      packs: const <String, LanguagePack>{},
      reference: LanguagePack.parse(
        'en',
        File('l10n/en/app.json').readAsStringSync(),
      ),
    );
    refused = CertificateDetails(
      subject: 'CN=Gameplane test panel',
      issuer: 'CN=Gameplane test panel',
      validFrom: DateTime.utc(2026),
      validUntil: DateTime.utc(2126),
      der: pinnedDer(),
    );
  });

  test('the edge banner shows the refused fingerprint', () {
    final text = panelErrorText(t, CertificateNotTrusted(certificate: refused));
    expect(text.title, t.text('mobile.banner.certificate.title'));
    expect(text.body, contains(pinnedSha256));
    expect(
      text.body,
      t.text(
        'mobile.edge_trust.not_trusted',
        args: {'fingerprint': pinnedSha256},
      ),
    );
  }, skip: edgeBuild ? false : edgeOnly);

  test('without a captured certificate the banner is the generic one', () {
    final text = panelErrorText(t, const CertificateNotTrusted());
    expect(text.title, t.text('mobile.banner.certificate.title'));
    expect(text.body, t.text('mobile.banner.certificate.body'));
  });

  test('release builds never show a fingerprint', () {
    final text = panelErrorText(t, CertificateNotTrusted(certificate: refused));
    expect(text.body, t.text('mobile.banner.certificate.body'));
    expect(text.body, isNot(contains(pinnedSha256)));
  }, skip: edgeBuild ? releaseOnly : false);
}

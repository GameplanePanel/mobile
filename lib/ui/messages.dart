import '../core/api/edge_trust.dart';
import '../core/api/errors.dart';
import '../core/i18n/translator.dart';

/// Title and body of a banner, already translated.
class BannerText {
  const BannerText(this.title, [this.body]);

  final String title;
  final String? body;
}

/// The banner text for a failed call to a panel. [SignedOut] is handled by
/// the caller (it shows the sign-in screen) and gets the session-ended text
/// here only as a fallback.
BannerText panelErrorText(Translator t, Object error) => switch (error) {
  CannotReachPanel() => BannerText(
    t.text('mobile.banner.cannot_reach.title'),
    t.text('mobile.banner.cannot_reach.body'),
  ),
  // Edge build only: names the refused certificate, so a changed one can
  // be trusted again on Add panel.
  CertificateNotTrusted(:final certificate?) when edgeBuild => BannerText(
    t.text('mobile.banner.certificate.title'),
    t.text(
      'mobile.edge_trust.not_trusted',
      args: {'fingerprint': certificate.sha256},
    ),
  ),
  CertificateNotTrusted() => BannerText(
    t.text('mobile.banner.certificate.title'),
    t.text('mobile.banner.certificate.body'),
  ),
  PanelNotAnswering() => BannerText(
    t.text('mobile.banner.not_answering.title'),
    t.text('mobile.banner.not_answering.body'),
  ),
  SignedOut() => BannerText(
    t.text('mobile.signin.session_expired'),
    t.text('mobile.sign_in.session_ended.body'),
  ),
  ApiError(isNotFoundOrHidden: true) => BannerText(
    t.text('mobile.error.server_not_found'),
  ),
  ApiError(isForbidden: true) => BannerText(
    t.text('mobile.error.action_forbidden'),
  ),
  ApiError(:final id, :final args, :final detail) => BannerText(
    t.text('mobile.banner.generic.title'),
    t.text(id, args: args, fallback: detail),
  ),
  _ => BannerText(
    t.text('mobile.banner.generic.title'),
    t.text('mobile.banner.generic.body'),
  ),
};

/// "Updated just now", "Updated 5 min ago", … for data fetched at [at].
String updatedAgo(Translator t, DateTime at, {DateTime? now}) {
  final age = (now ?? DateTime.now()).difference(at);
  if (age.inMinutes < 1) return t.text('mobile.time.updated_just_now');
  if (age.inHours < 1) {
    return t.text('mobile.time.updated_minutes', args: {'n': age.inMinutes});
  }
  if (age.inDays < 1) {
    return t.text('mobile.time.updated_hours', args: {'n': age.inHours});
  }
  return t.text('mobile.time.updated_days', args: {'n': age.inDays});
}

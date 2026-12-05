import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/theme/theme.dart';
import '../account/shared_link_page.dart';
import '../signin/sign_in_screen.dart';
import 'add_panel_controller.dart';
import 'panels_scope.dart';

/// "Add a panel" (`Screen / Add panel` in `mobile.fig`).
class AddPanelScreen extends StatefulWidget {
  const AddPanelScreen({super.key});

  @override
  State<AddPanelScreen> createState() => _AddPanelScreenState();
}

class _AddPanelScreenState extends State<AddPanelScreen> {
  // Re-adding a panel already on the phone probes with its stored pin
  // (edge build only; the lookup runs at submit time).
  late final AddPanelController _controller = AddPanelController(
    pinFor: (address) =>
        PanelsScope.read(context)
            .byAddress(address)
            ?.connection
            .trustedCertificate,
  );
  final TextEditingController _address = TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _address.addListener(() => _controller.textChanged(_address.text));
  }

  @override
  void dispose() {
    _controller.dispose();
    _address.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    // A share link pasted here opens the server it shares, without
    // signing in (the app does not receive web links from the system).
    final shared = SharedLink.parse(Uri.tryParse(_address.text.trim()));
    if (shared != null) {
      await pushScreen<void>(context, SharedLinkPage(link: shared));
      return;
    }
    await _open(await _controller.submit());
  }

  /// Edge build only: asks in a confirm sheet, then trusts the shown
  /// certificate for this address and continues.
  Future<void> _trust(CertificateDetails cert) async {
    if (!edgeBuild) return;
    // The fingerprint shown is the one trusted: the controller refuses it
    // when the certificate refused last is another one.
    final shown = cert.sha256;
    final ok = await showConfirmSheet(
      context,
      title: context.t('mobile.edge_trust.confirm.title'),
      body: context.t('mobile.edge_trust.confirm.body', {
        'address': _hostPort(_controller.address),
        'fingerprint': shown,
      }),
      confirmLabel: context.t('mobile.edge_trust.confirm.action'),
    );
    if (!ok || !mounted) return;
    await _open(await _controller.trustCertificate(shown));
  }

  /// `host:port` of a normalized address (IPv6 hosts in brackets).
  static String _hostPort(String? address) {
    final uri = Uri.tryParse(address ?? '');
    if (uri == null || uri.host.isEmpty) return '';
    final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
    return '$host:${uri.port}';
  }

  Future<void> _open(String? address) async {
    if (address == null || !mounted) return;
    final panels = PanelsScope.read(context);
    final pin = _controller.trustedCertificate;
    final known = panels.byAddress(address);
    if (known != null) {
      // Already on this phone: show it (its sign-in screen when signed out).
      Navigator.of(context).popUntil((r) => r.isFirst);
      // Edge build: its certificate changed and the user trusted the new one.
      if (pin != null) await panels.trustCertificate(known.id, pin);
      await panels.select(known.id);
      return;
    }
    await pushScreen<void>(
      context,
      SignInScreen(address: address, trustedCertificate: pin),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final canPop = Navigator.of(context).canPop();
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final problem = _controller.problem;
        final untrusted = _controller.untrustedCertificate;
        final banner = switch (problem) {
          AddPanelProblem.notGameplane => (
            'mobile.banner.not_gameplane.title',
            'mobile.banner.not_gameplane.body',
          ),
          AddPanelProblem.cannotReach => (
            'mobile.banner.cannot_reach.title',
            'mobile.banner.cannot_reach.body',
          ),
          AddPanelProblem.certificateNotTrusted => (
            'mobile.banner.certificate.title',
            'mobile.banner.certificate.body',
          ),
          AddPanelProblem.notAnswering => (
            'mobile.banner.not_answering.title',
            'mobile.banner.not_answering.body',
          ),
          AddPanelProblem.notHttps || null => null,
        };
        return GpScreen(
          topBar: GpTopBar.large(
            title: context.t('mobile.add_panel.title'),
            leading: canPop
                ? GpBarAction(
                    icon: GpIcons.back,
                    label: context.t('mobile.common.back'),
                    onPressed: () =>
                        unawaited(Navigator.of(context).maybePop<void>()),
                  )
                : null,
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            children: [
              Text(
                context.t('mobile.add_panel.intro'),
                style: GpText.body.copyWith(color: c.muted),
              ),
              const SizedBox(height: 20),
              if (banner != null) ...[
                GpBanner(
                  kind: GpBannerKind.error,
                  title: context.t(banner.$1),
                  body: context.t(banner.$2),
                ),
                const SizedBox(height: 20),
              ],
              if (edgeBuild && untrusted != null) ...[
                _UntrustedCertificate(
                  certificate: untrusted,
                  alreadyTrusted: _controller.untrustedIsPinned,
                  busy: _controller.busy,
                  onTrust: () => unawaited(_trust(untrusted)),
                ),
                const SizedBox(height: 20),
              ],
              GpTextField(
                label: context.t('mobile.add_panel.address_label'),
                placeholder: context.t('mobile.add_panel.address_placeholder'),
                controller: _address,
                focusNode: _focus,
                enabled: !_controller.busy,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.go,
                autofillHints: const [AutofillHints.url],
                helper: banner == null
                    ? context.t('mobile.add_panel.address_helper')
                    : null,
                error: problem == AddPanelProblem.notHttps
                    ? context.t('mobile.add_panel.address_not_https')
                    : null,
                onSubmitted: (_) => unawaited(_continue()),
              ),
            ],
          ),
          bottomBar: GpActionBar(
            children: [
              GpButton(
                label: context.t('mobile.add_panel.continue'),
                busy: _controller.busy,
                onPressed: _controller.canContinue || _controller.busy
                    ? () => unawaited(_continue())
                    : null,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Edge build only: the refused certificate (subject, issuer, validity and
/// SHA-256 fingerprint) and "Trust this certificate (test build)". When it
/// is the certificate already pinned for this address ([alreadyTrusted]),
/// a note says why it is still refused instead of the button.
class _UntrustedCertificate extends StatelessWidget {
  const _UntrustedCertificate({
    required this.certificate,
    required this.alreadyTrusted,
    required this.busy,
    required this.onTrust,
  });

  final CertificateDetails certificate;
  final bool alreadyTrusted;
  final bool busy;
  final VoidCallback onTrust;

  static String _day(DateTime at) =>
      at.toUtc().toIso8601String().substring(0, 10);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      GpSectionLabel(context.t('mobile.edge_trust.section')),
      GpGroup(
        children: [
          GpRow(
            title: context.t('mobile.edge_trust.subject'),
            subtitle: certificate.subject,
          ),
          GpRow(
            title: context.t('mobile.edge_trust.issuer'),
            subtitle: certificate.issuer,
          ),
          GpRow(
            title: context.t('mobile.edge_trust.validity'),
            subtitle: context.t('mobile.edge_trust.validity_value', {
              'from': _day(certificate.validFrom),
              'until': _day(certificate.validUntil),
            }),
          ),
          GpRow(
            title: context.t('mobile.edge_trust.fingerprint'),
            subtitle: certificate.sha256,
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (alreadyTrusted)
        Text(
          context.t('mobile.edge_trust.already_trusted'),
          style: GpText.body.copyWith(color: context.colors.muted),
        )
      else
        GpButton(
          label: context.t('mobile.edge_trust.trust'),
          kind: GpButtonKind.secondary,
          onPressed: busy ? null : onTrust,
        ),
    ],
  );
}

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/api/edge_trust.dart';
import '../../core/storage/panel_connection.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/messages.dart';
import '../../ui/navigation.dart';
import '../../ui/theme/theme.dart';
import '../panels/panels_scope.dart';
import '../panels/panels_pane.dart';
import 'sign_in_controller.dart';

/// "Sign in" (`Screen / Sign in` in `mobile.fig`): the panel address with a
/// lock, username and password, and Sign in at the bottom.
class SignInScreen extends StatefulWidget {
  const SignInScreen({
    required this.address,
    this.existing,
    this.sessionEnded = false,
    this.trustedCertificate,
    super.key,
  });

  /// Normalized panel address.
  final String address;

  /// The stored panel when signing in again.
  final PanelConnection? existing;

  /// Shows "Your session ended. Sign in again."
  final bool sessionEnded;

  /// Edge build only: the certificate trusted on Add panel.
  final PinnedCertificate? trustedCertificate;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  late final SignInController _controller = SignInController(
    panels: PanelsScope.read(context),
    address: widget.address,
    existing: widget.existing,
    trustedCertificate: widget.trustedCertificate,
  );
  late final TextEditingController _username = TextEditingController(
    text: widget.existing?.username ?? '',
  );
  final TextEditingController _password = TextEditingController();
  final FocusNode _usernameFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _username.dispose();
    _password.dispose();
    _usernameFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // Sign in stays enabled (as designed); an empty field gets the focus.
    if (_username.text.trim().isEmpty) {
      _usernameFocus.requestFocus();
      return;
    }
    if (_password.text.isEmpty) {
      _passwordFocus.requestFocus();
      return;
    }
    await _controller.submit(
      username: _username.text,
      password: _password.text,
    );
    if (mounted && _controller.invalidCredentials) _password.clear();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = I18nScope.of(context);
    final navigator = Navigator.of(context);
    final panels = PanelsScope.of(context);
    final GpBarAction? leading = navigator.canPop()
        ? GpBarAction(
            icon: GpIcons.back,
            label: context.t('mobile.common.back'),
            onPressed: () => unawaited(navigator.maybePop<void>()),
          )
        : panels.panels.length > 1
        ? GpBarAction(
            icon: GpIcons.layers,
            label: context.t('mobile.servers.panels_button'),
            onPressed: () => unawaited(
              pushScreen<void>(context, const PanelsPane(closable: true)),
            ),
          )
        : null;
    final host = Uri.tryParse(widget.address)?.host ?? widget.address;
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final error = _controller.error;
        final BannerText? errorText = error == null || _controller.localDisabled
            ? null
            : panelErrorText(t, error);
        return GpScreen(
          topBar: GpTopBar.large(
            title: context.t('mobile.sign_in.title'),
            leading: leading,
          ),
          body: AutofillGroup(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
              children: [
                Semantics(
                  label: context.t('mobile.sign_in.address_label', {
                    'address': host,
                  }),
                  excludeSemantics: true,
                  child: Row(
                    children: [
                      GpIcon(GpIcons.lock, color: c.muted, size: 14),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          host,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GpText.caption.copyWith(color: c.muted),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                if (_controller.invalidCredentials) ...[
                  GpBanner(
                    kind: GpBannerKind.error,
                    title: context.t('mobile.sign_in.invalid.title'),
                    body: context.t('mobile.sign_in.invalid.body'),
                  ),
                  const SizedBox(height: 20),
                ] else if (_controller.localDisabled) ...[
                  GpBanner(
                    kind: GpBannerKind.error,
                    title: context.t('mobile.sign_in.local_disabled'),
                  ),
                  const SizedBox(height: 20),
                ] else if (errorText != null) ...[
                  GpBanner(
                    kind: GpBannerKind.error,
                    title: errorText.title,
                    body: errorText.body,
                  ),
                  const SizedBox(height: 20),
                ] else if (widget.sessionEnded) ...[
                  GpBanner(
                    kind: GpBannerKind.info,
                    title: context.t('mobile.signin.session_expired'),
                    body: context.t('mobile.sign_in.session_ended.body'),
                  ),
                  const SizedBox(height: 20),
                ],
                GpTextField(
                  label: context.t('mobile.sign_in.username'),
                  placeholder: context.t('mobile.sign_in.username'),
                  controller: _username,
                  focusNode: _usernameFocus,
                  enabled: !_controller.busy,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.username],
                  onSubmitted: (_) => _passwordFocus.requestFocus(),
                ),
                const SizedBox(height: 20),
                GpTextField(
                  label: context.t('mobile.sign_in.password'),
                  placeholder: context.t('mobile.sign_in.password'),
                  controller: _password,
                  focusNode: _passwordFocus,
                  enabled: !_controller.busy,
                  obscureText: true,
                  textInputAction: TextInputAction.go,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => unawaited(_submit()),
                ),
              ],
            ),
          ),
          bottomBar: GpActionBar(
            children: [
              GpButton(
                label: context.t('mobile.sign_in.submit'),
                busy: _controller.busy,
                onPressed: () => unawaited(_submit()),
              ),
            ],
          ),
        );
      },
    );
  }
}

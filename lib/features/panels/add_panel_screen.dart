import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/theme/theme.dart';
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
  final AddPanelController _controller = AddPanelController();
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
    final address = await _controller.submit();
    if (address == null || !mounted) return;
    final panels = PanelsScope.read(context);
    final known = panels.byAddress(address);
    if (known != null) {
      // Already on this phone: show it (its sign-in screen when signed out).
      Navigator.of(context).popUntil((r) => r.isFirst);
      await panels.select(known.id);
      return;
    }
    await pushScreen<void>(context, SignInScreen(address: address));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final canPop = Navigator.of(context).canPop();
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final problem = _controller.problem;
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

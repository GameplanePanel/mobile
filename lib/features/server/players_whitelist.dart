part of 'players_tab.dart';

/// The field and Add button above the whitelist (`allowlist.add`).
class _WhitelistAdd extends StatefulWidget {
  const _WhitelistAdd({required this.controller, required this.toast});

  final PlayersController controller;
  final GpToastController toast;

  @override
  State<_WhitelistAdd> createState() => _WhitelistAddState();
}

class _WhitelistAddState extends State<_WhitelistAdd> {
  final TextEditingController _name = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _name.removeListener(_changed);
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    // A toast's Retry can outlive the field.
    if (!mounted) return;
    final name = _name.text.trim();
    if (name.isEmpty) return;
    setState(() => _busy = true);
    try {
      await widget.controller.addToWhitelist(name);
      if (!mounted) return;
      _name.clear();
      widget.toast.show(
        GpToastData(
          message: context.t('mobile.players.toast_whitelisted', {
            'name': name,
          }),
        ),
      );
    } on PanelException catch (e) {
      if (!mounted || e is SignedOut) return;
      widget.toast.show(
        GpToastData(
          message: panelErrorText(I18nScope.of(context), e).title,
          error: true,
          actionLabel: context.t('mobile.common.retry'),
          onAction: () => unawaited(_add()),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: GpSearchField(
          controller: _name,
          focusNode: _focus,
          placeholder: context.t('mobile.players.whitelist_add_placeholder'),
        ),
      ),
      const SizedBox(width: 12),
      SizedBox(
        width: 96,
        child: GpButton(
          label: context.t('mobile.common.add'),
          busy: _busy,
          onPressed: _name.text.trim().isEmpty ? null : () => unawaited(_add()),
        ),
      ),
    ],
  );
}

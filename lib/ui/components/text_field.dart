import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../i18n_scope.dart';
import '../theme/theme.dart';
import 'icons.dart';
import 'pressable.dart';

/// Single-line text input built on [EditableText]: tap to place the caret,
/// long press or double tap to select, and a small Cut / Copy / Paste /
/// Select all menu.
class GpEditable extends StatefulWidget {
  const GpEditable({
    required this.controller,
    required this.focusNode,
    required this.style,
    required this.placeholder,
    required this.placeholderStyle,
    this.obscureText = false,
    this.keyboardType = TextInputType.text,
    this.textInputAction = TextInputAction.done,
    this.autofillHints,
    this.onSubmitted,
    this.enabled = true,
    this.maxLines = 1,
    this.minLines,
    this.onChanged,
    this.inputFormatters,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String>? onChanged;
  final List<TextInputFormatter>? inputFormatters;
  final TextStyle style;
  final String placeholder;
  final TextStyle placeholderStyle;
  final bool obscureText;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;

  /// Lines shown; null grows with the text. More than one makes the field
  /// multi-line (Return adds a line).
  final int? maxLines;
  final int? minLines;

  @override
  State<GpEditable> createState() => _GpEditableState();
}

class _GpEditableState extends State<GpEditable>
    implements TextSelectionGestureDetectorBuilderDelegate {
  @override
  final GlobalKey<EditableTextState> editableTextKey =
      GlobalKey<EditableTextState>();

  late final TextSelectionGestureDetectorBuilder _gestures =
      TextSelectionGestureDetectorBuilder(delegate: this);

  @override
  bool get forcePressEnabled => false;

  @override
  bool get selectionEnabled => widget.enabled;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(GpEditable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final empty = widget.controller.text.isEmpty;
    return _gestures.buildGestureDetector(
      behavior: HitTestBehavior.translucent,
      child: Stack(
        alignment: widget.maxLines == 1
            ? AlignmentDirectional.centerStart
            : AlignmentDirectional.topStart,
        children: [
          if (empty)
            ExcludeSemantics(
              child: Text(
                widget.placeholder,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: widget.placeholderStyle,
              ),
            ),
          EditableText(
            key: editableTextKey,
            controller: widget.controller,
            focusNode: widget.focusNode,
            readOnly: !widget.enabled,
            style: widget.style,
            cursorColor: c.accent,
            backgroundCursorColor: c.muted,
            selectionColor: c.accent.withValues(alpha: 0.3),
            obscureText: widget.obscureText,
            autocorrect: false,
            enableSuggestions: !widget.obscureText,
            keyboardType: widget.maxLines == 1
                ? widget.keyboardType
                : TextInputType.multiline,
            textInputAction: widget.maxLines == 1
                ? widget.textInputAction
                : TextInputAction.newline,
            autofillHints: widget.autofillHints,
            keyboardAppearance: c.brightness,
            maxLines: widget.maxLines,
            minLines: widget.minLines,
            onSubmitted: widget.onSubmitted,
            onChanged: widget.onChanged,
            inputFormatters: widget.inputFormatters,
            rendererIgnoresPointer: true,
            contextMenuBuilder: (context, state) => _ContextMenu(state: state),
          ),
        ],
      ),
    );
  }
}

class _ContextMenu extends StatelessWidget {
  const _ContextMenu({required this.state});

  final EditableTextState state;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final anchors = state.contextMenuAnchors;
    final items = <(String, VoidCallback)>[
      for (final item in state.contextMenuButtonItems)
        if (item.onPressed != null)
          if (_labelId(item.type) case final id?)
            (context.t(id), item.onPressed!),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    final padding = MediaQuery.paddingOf(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(8, padding.top + 8, 8, 8),
      child: CustomSingleChildLayout(
        delegate: TextSelectionToolbarLayoutDelegate(
          anchorAbove: anchors.primaryAnchor - Offset(8, padding.top + 8 + 8),
          anchorBelow:
              (anchors.secondaryAnchor ?? anchors.primaryAnchor) -
              Offset(8, padding.top + 8 - 8),
        ),
        child: Container(
          decoration: BoxDecoration(
            color: c.overlay,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (label, onPressed) in items)
                GpPressable(
                  label: label,
                  onPressed: onPressed,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Text(
                      label,
                      style: GpText.label.copyWith(color: c.foreground),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static String? _labelId(ContextMenuButtonType type) => switch (type) {
    ContextMenuButtonType.cut => 'mobile.edit.cut',
    ContextMenuButtonType.copy => 'mobile.edit.copy',
    ContextMenuButtonType.paste => 'mobile.edit.paste',
    ContextMenuButtonType.selectAll => 'mobile.edit.select_all',
    _ => null,
  };
}

/// "Text field" component: label 14 medium, a 52 high field with radius 12,
/// and a helper line. [error] replaces the helper with a danger line and a
/// 2 px danger border; focus gives a 2 px accent border.
class GpTextField extends StatefulWidget {
  const GpTextField({
    required this.label,
    required this.controller,
    required this.placeholder,
    this.focusNode,
    this.helper,
    this.error,
    this.obscureText = false,
    this.keyboardType = TextInputType.text,
    this.textInputAction = TextInputAction.done,
    this.autofillHints,
    this.onSubmitted,
    this.enabled = true,
    this.maxLines = 1,
    this.minLines,
    this.mono = false,
    this.onChanged,
    this.inputFormatters,
    super.key,
  });

  final ValueChanged<String>? onChanged;
  final List<TextInputFormatter>? inputFormatters;

  final String label;
  final TextEditingController controller;
  final String placeholder;
  final FocusNode? focusNode;
  final String? helper;
  final String? error;
  final bool obscureText;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;

  /// See [GpEditable.maxLines].
  final int? maxLines;
  final int? minLines;

  /// Monospace text (addresses, keys, JSON, commands).
  final bool mono;

  @override
  State<GpTextField> createState() => _GpTextFieldState();
}

class _GpTextFieldState extends State<GpTextField> {
  FocusNode? _ownFocus;

  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
  }

  @override
  void didUpdateWidget(GpTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownFocus)?.removeListener(_changed);
      _focus.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_changed);
    _ownFocus?.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final error = widget.error;
    final focused = _focus.hasFocus;
    final borderColor = error != null
        ? c.danger
        : focused
        ? c.accent
        : c.fieldBorder;
    final helper = error ?? widget.helper;
    return Opacity(
      opacity: widget.enabled ? 1 : 0.5,
      child: Semantics(
        label: widget.label,
        hint: helper,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExcludeSemantics(
              child: Text(
                widget.label,
                style: GpText.label.copyWith(color: c.foreground),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              constraints: const BoxConstraints(minHeight: GpSpace.fieldHeight),
              padding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: widget.maxLines == 1 ? 0 : 14,
              ),
              alignment: AlignmentDirectional.centerStart,
              decoration: BoxDecoration(
                color: c.fieldBackground,
                borderRadius: BorderRadius.circular(GpSpace.fieldRadius),
                border: Border.all(
                  color: borderColor,
                  width: error != null || focused ? 2 : 1,
                ),
              ),
              child: GpEditable(
                controller: widget.controller,
                focusNode: _focus,
                enabled: widget.enabled,
                maxLines: widget.maxLines,
                minLines: widget.minLines,
                onChanged: widget.onChanged,
                inputFormatters: widget.inputFormatters,
                style:
                    (widget.mono
                            ? GpText.mono.copyWith(fontSize: 14)
                            : GpText.body)
                        .copyWith(color: c.fieldForeground),
                placeholder: widget.placeholder,
                placeholderStyle:
                    (widget.mono
                            ? GpText.mono.copyWith(fontSize: 14)
                            : GpText.body)
                        .copyWith(color: c.fieldPlaceholder),
                obscureText: widget.obscureText,
                keyboardType: widget.keyboardType,
                textInputAction: widget.textInputAction,
                autofillHints: widget.autofillHints,
                onSubmitted: widget.onSubmitted,
              ),
            ),
            if (helper != null) ...[
              const SizedBox(height: 8),
              ExcludeSemantics(
                child: Row(
                  children: [
                    if (error != null) ...[
                      GpIcon(
                        GpIcons.alert,
                        color: c.dangerSoftForeground,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        helper,
                        style: GpText.small.copyWith(
                          color: error != null
                              ? c.dangerSoftForeground
                              : c.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// "Search field" component: 48 high, radius 12, search icon 20.
class GpSearchField extends StatelessWidget {
  const GpSearchField({
    required this.controller,
    required this.placeholder,
    required this.focusNode,
    super.key,
  });

  final TextEditingController controller;
  final String placeholder;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: placeholder,
      child: Container(
        constraints: const BoxConstraints(minHeight: GpSpace.searchHeight),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: c.fieldBackground,
          borderRadius: BorderRadius.circular(GpSpace.fieldRadius),
          border: Border.all(color: c.fieldBorder),
        ),
        child: Row(
          children: [
            GpIcon(GpIcons.search, color: c.fieldPlaceholder, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: GpEditable(
                controller: controller,
                focusNode: focusNode,
                style: GpText.body.copyWith(color: c.fieldForeground),
                placeholder: placeholder,
                placeholderStyle: GpText.body.copyWith(
                  color: c.fieldPlaceholder,
                ),
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => focusNode.unfocus(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

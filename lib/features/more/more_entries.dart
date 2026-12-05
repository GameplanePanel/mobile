import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../session/session.dart';

/// The groups of More, in the order they show.
enum MoreGroup {
  panel('mobile.more.group.panel'),
  admin('mobile.more.group.admin'),
  account('mobile.more.group.account'),
  app('mobile.more.group.app');

  const MoreGroup(this.labelId);

  final String labelId;
}

/// One row of More and the page it opens.
class MoreEntry {
  const MoreEntry({
    required this.id,
    required this.group,
    required this.icon,
    required this.titleId,
    required this.build,
    this.value,
  });

  final String id;
  final MoreGroup group;
  final GpIcons icon;
  final String titleId;

  /// The muted value at the end of the row ("6 installed").
  final String? Function(BuildContext context)? value;
  final WidgetBuilder build;
}

/// The rows of Modules, the admin pages and "Your account" the signed-in
/// user may open (README "Who sees what").
List<MoreEntry> adminEntries(PanelSession session) => const [];

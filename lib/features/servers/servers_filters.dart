import '../../ui/components/state_chip.dart';
import 'server_item.dart';

/// The three filters of the Servers list. A null value means "all".
class ServerFilters {
  const ServerFilters({this.state, this.cluster, this.game});

  /// A [ServerState] name.
  final String? state;
  final String? cluster;
  final String? game;

  bool get isActive => state != null || cluster != null || game != null;

  ServerFilters copyWith({
    Object? state = _keep,
    Object? cluster = _keep,
    Object? game = _keep,
  }) => ServerFilters(
    state: identical(state, _keep) ? this.state : state as String?,
    cluster: identical(cluster, _keep) ? this.cluster : cluster as String?,
    game: identical(game, _keep) ? this.game : game as String?,
  );

  bool matches(ServerItem item) =>
      (state == null || item.state.name == state) &&
      (cluster == null || item.cluster == cluster) &&
      (game == null || item.game == game);

  static const Object _keep = Object();
}

/// One choice of a filter sheet with how many servers carry it.
class FilterChoice {
  const FilterChoice(this.value, this.count);

  final String value;
  final int count;
}

/// The choices of the state filter, in the order of the state chips.
List<FilterChoice> stateChoices(List<ServerItem> items) => [
  for (final s in ServerState.values)
    if (items.any((i) => i.state == s))
      FilterChoice(s.name, items.where((i) => i.state == s).length),
];

List<FilterChoice> clusterChoices(List<ServerItem> items) =>
    _choices(items.map((i) => i.cluster));

List<FilterChoice> gameChoices(List<ServerItem> items) =>
    _choices(items.map((i) => i.game).where((g) => g.isNotEmpty));

List<FilterChoice> _choices(Iterable<String> values) {
  final counts = <String, int>{};
  for (final v in values) {
    counts[v] = (counts[v] ?? 0) + 1;
  }
  final keys = counts.keys.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return [for (final k in keys) FilterChoice(k, counts[k]!)];
}

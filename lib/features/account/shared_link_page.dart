import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../../ui/theme/theme.dart';

/// A share link of a panel: the panel's address and the link's token.
class SharedLink {
  const SharedLink({required this.panel, required this.token});

  /// The link of [uri], or null when it is not a share link. It reads the
  /// web address a panel gives (`https://<panel>/share/<token>`) and
  /// `gameplane://share?panel=<address>&token=<token>`.
  static SharedLink? parse(Uri? uri) {
    if (uri == null) return null;
    if (uri.scheme == 'gameplane' && uri.host == 'share') {
      final panel = uri.queryParameters['panel'];
      final token = uri.queryParameters['token'];
      if (panel == null || panel.isEmpty || token == null || token.isEmpty) {
        return null;
      }
      return SharedLink(panel: panel, token: token);
    }
    if (uri.scheme != 'https' || uri.host.isEmpty) return null;
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final at = segments.lastIndexOf('share');
    if (at < 0 || at != segments.length - 2) return null;
    final base = uri.replace(
      pathSegments: segments.sublist(0, at),
      query: null,
      fragment: null,
    );
    return SharedLink(
      panel: base.toString().replaceAll(RegExp(r'[?#]$'), ''),
      token: segments.last,
    );
  }

  final String panel;
  final String token;
}

/// "Shared server link": a share link opened in the app, without signing
/// in (`GET /shares/{token}`): state, the join address with copy and the
/// players online. A link that may start the server shows Start server
/// (`POST /shares/{token}/start`), then a progress line while it starts.
/// A server its owner stopped cannot be started from a link. An invalid,
/// expired or revoked link gives one message for all three (`404`).
class SharedLinkPage extends StatefulWidget {
  const SharedLinkPage({required this.link, this.client, super.key});

  final SharedLink link;

  /// A client for the link's panel; made from [SharedLink.panel] when null.
  final PanelClient? client;

  @override
  State<SharedLinkPage> createState() => _SharedLinkPageState();
}

class _SharedLinkPageState extends State<SharedLinkPage> {
  PanelClient? _client;
  bool _ownClient = false;
  J? _data;
  Object? _error;
  bool _gone = false;
  bool _starting = false;
  // Since Start was pressed: whether the server was seen starting, and how
  // many polls went by.
  bool _seenStarting = false;
  int _polls = 0;
  Timer? _timer;

  String get _path => '/shares/${Uri.encodeComponent(widget.link.token)}';

  @override
  void initState() {
    super.initState();
    final given = widget.client;
    if (given != null) {
      _client = given;
    } else {
      try {
        _client = PanelClient(baseUrl: parsePanelAddress(widget.link.panel));
        _ownClient = true;
      } on FormatException {
        _gone = true;
      }
    }
    unawaited(_load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_ownClient) _client?.close();
    super.dispose();
  }

  Future<void> _load() async {
    _timer?.cancel();
    final client = _client;
    if (client == null) return;
    try {
      final data = await client.call('GET', _path);
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = null;
        if (_starting) _starting = !_settled(data);
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.status == 404) {
          _gone = true;
        } else {
          _error = e;
        }
      });
    } on PanelException catch (e) {
      if (mounted) setState(() => _error = e);
    }
    if (mounted && _starting && !_gone) {
      // An overlapping load may have set a timer meanwhile.
      _timer?.cancel();
      _timer = Timer(const Duration(seconds: 5), () {
        _polls++;
        unawaited(_load());
      });
    }
  }

  /// Whether a start is over. A server can still read as stopped or asleep
  /// right after Start, so those count only once it was seen starting, or
  /// after half a minute of polls.
  bool _settled(J data) {
    final state = _state(data);
    if (state == ServerState.starting) _seenStarting = true;
    if (data['manuallyStopped'].b) return true;
    return switch (state) {
      ServerState.running || ServerState.failed => true,
      ServerState.stopped ||
      ServerState.sleeping => _seenStarting || _polls >= 6,
      _ => false,
    };
  }

  Future<void> _start() async {
    final client = _client;
    if (client == null) return;
    setState(() {
      _starting = true;
      _seenStarting = false;
      _polls = 0;
    });
    try {
      await client.call('POST', '$_path/start');
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _starting = false);
      if (e.status == 404) {
        setState(() => _gone = true);
        return;
      }
      showErrorToast(context, e);
      return;
    } on PanelException catch (e) {
      if (!mounted) return;
      setState(() => _starting = false);
      showErrorToast(context, e);
      return;
    }
    await _load();
  }

  static ServerState _state(J d) {
    if (d['manuallyStopped'].b) return ServerState.stopped;
    return switch (d['status'].s) {
      'Running' => ServerState.running,
      'Pending' || 'Starting' => ServerState.starting,
      'Stopping' => ServerState.stopping,
      'Stopped' || 'Suspended' => ServerState.stopped,
      'Sleeping' || 'Asleep' || 'Idle' => ServerState.sleeping,
      'Failed' => ServerState.failed,
      _ => ServerState.unknown,
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final c = context.colors;
    final data = _data;
    final error = _error;
    Widget body;
    if (_gone) {
      body = GpListBody(
        top: 16,
        children: [
          GpEmptyState(
            icon: GpIcons.link,
            title: t.text('mobile.shared.gone.title'),
            body: t.text('mobile.shared.gone.body'),
          ),
        ],
      );
    } else if (data == null && error != null) {
      body = GpErrorState(error: error, onRetry: () => unawaited(_load()));
    } else if (data == null) {
      body = GpListBody(children: const [GpListSkeleton()]);
    } else {
      final state = _starting && _state(data) != ServerState.running
          ? ServerState.starting
          : _state(data);
      final host = data.at('address.host').os;
      final port = data.at('address.port').i;
      final address = host == null || host.isEmpty
          ? null
          : (port == null || port == 0 ? host : '$host:$port');
      final players = data['playersOnline'].i;
      final description = data['description'].os;
      final canStart =
          data['canStart'].b &&
          (state == ServerState.sleeping ||
              state == ServerState.stopped ||
              state == ServerState.starting);
      body = GpListBody(
        top: 16,
        onRefresh: _load,
        children: [
          GpCard(
            child: Row(
              children: [
                GpLeadingTile(initials: initialsFor(data['serverName'].s)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data['serverName'].s,
                        style: GpText.navTitle.copyWith(color: c.foreground),
                      ),
                      if ((description ?? '').isNotEmpty)
                        Text(
                          description!,
                          style: GpText.caption.copyWith(color: c.muted),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                GpStateChip(state: state),
              ],
            ),
          ),
          GpGroup(
            children: [
              if (address != null)
                GpInfoRow(
                  label: t.text('mobile.shared.address'),
                  value: address,
                  mono: true,
                  copyLabel: t.text('mobile.common.copy'),
                  onCopy: () => copyText(context, address),
                ),
              if (players != null)
                GpInfoRow(
                  label: t.text('mobile.shared.players'),
                  value: '$players',
                ),
              if (data['instanceName'].s.isNotEmpty)
                GpInfoRow(
                  label: t.text('mobile.shared.panel'),
                  value: data['instanceName'].s,
                ),
            ],
          ),
          if (data['manuallyStopped'].b)
            GpBanner(
              kind: GpBannerKind.info,
              title: t.text('mobile.shared.stopped.title'),
              body: t.text('mobile.shared.stopped.body'),
            )
          else if (_starting && state != ServerState.running)
            Text(
              t.text('mobile.shared.starting'),
              style: GpText.caption.copyWith(color: c.muted),
            )
          else if (!data['canStart'].b && state == ServerState.sleeping)
            Text(
              t.text('mobile.shared.view_only'),
              style: GpText.caption.copyWith(color: c.muted),
            ),
          if (canStart)
            GpButton(
              label: t.text('mobile.shared.start'),
              onPressed: _starting ? null : () => unawaited(_start()),
            ),
          Text(
            t.text('mobile.shared.no_sign_in'),
            style: GpText.caption.copyWith(color: c.muted),
          ),
        ],
      );
    }
    return GpPage(title: t.text('mobile.shared.title'), body: body);
  }
}

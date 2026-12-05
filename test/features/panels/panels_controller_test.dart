import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gameplane/core/api/edge_trust.dart';
import 'package:gameplane/core/storage/panel_connection.dart';
import 'package:gameplane/core/storage/panel_store.dart';
import 'package:gameplane/core/storage/token_store.dart';
import 'package:gameplane/features/panels/current_panel.dart';
import 'package:gameplane/features/panels/panels_controller.dart';

import '../../support/edge_fixtures.dart';

/// Sessions in memory instead of the platform secure store.
class _MemoryTokens implements TokenStore {
  final Map<String, PanelSession> _sessions = <String, PanelSession>{};

  @override
  Future<PanelSession?> read(String panelId) async => _sessions[panelId];

  @override
  Future<void> write(String panelId, PanelSession session) async {
    _sessions[panelId] = session;
  }

  @override
  Future<void> delete(String panelId) async {
    _sessions.remove(panelId);
  }

  @override
  Future<void> clearAll() async => _sessions.clear();
}

/// A [PanelStore] in a temporary folder that counts connection updates.
class _CountingStore extends PanelStore {
  _CountingStore(Directory root) : super(tokens: _MemoryTokens(), root: root);

  int updates = 0;

  @override
  Future<void> update(
    PanelConnection connection, {
    PanelSession? session,
  }) async {
    updates++;
    await super.update(connection, session: session);
  }
}

void main() {
  late Directory root;
  late _CountingStore store;
  late PanelsController panels;
  late String panelId;
  var notified = 0;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('gameplane_panels_test');
    store = _CountingStore(root);
    panels = PanelsController(
      store: store,
      current: CurrentPanelFile(root: root),
    );
    await panels.load();
    await panels.completeSignIn(
      address: 'https://127.0.0.1:8443',
      accountName: 'Admin',
      instanceName: 'Home',
      session: PanelSession(
        sessionToken: 'token',
        csrf: 'csrf',
        signedInAt: DateTime.utc(2026),
      ),
    );
    panelId = panels.current!.id;
    notified = 0;
    panels.addListener(() => notified++);
  });

  tearDown(() async {
    panels.dispose();
    await root.delete(recursive: true);
  });

  test('trustCertificate stores the pin with its DER', () async {
    expect((await store.get(panelId))!.trustedCertificate, isNull);
    await panels.trustCertificate(panelId, pinnedPin());

    final saved = (await store.get(panelId))!.trustedCertificate;
    expect(saved, isNotNull);
    expect(saved!.sha256, pinnedSha256);
    expect(saved.der, pinnedDer());
    expect(panels.current!.connection.trustedCertificate, pinnedPin());
    expect(store.updates, 1);
    expect(notified, 1);
  }, skip: edgeBuild ? false : edgeOnly);

  test('trustCertificate skips an unchanged pin', () async {
    await panels.trustCertificate(panelId, pinnedPin());
    // An equal pin (same certificate, another object) changes nothing.
    await panels.trustCertificate(panelId, pinnedPin());
    expect(store.updates, 1);
    expect(notified, 1);

    // A new certificate replaces it.
    final other = pinOfPem('other.pem');
    await panels.trustCertificate(panelId, other);
    expect(store.updates, 2);
    expect(notified, 2);
    expect((await store.get(panelId))!.trustedCertificate, other);
  }, skip: edgeBuild ? false : edgeOnly);

  test('release builds never store a pin', () async {
    await panels.trustCertificate(panelId, pinnedPin());
    expect(store.updates, 0);
    expect(notified, 0);
    expect((await store.get(panelId))!.trustedCertificate, isNull);
  }, skip: edgeBuild ? releaseOnly : false);
}

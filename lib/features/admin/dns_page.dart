import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../core/i18n/translator.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/page.dart';
import '../session/session.dart';
import 'admin_common.dart';

part 'dns_add_page.dart';
part 'dns_list_page.dart';
part 'dns_zone_page.dart';

GpTag _stateTag(Translator t, J z) {
  if (z['paused'].b) {
    return GpTag(label: t.text('mobile.dns.paused'), tone: GpTone.warning);
  }
  return switch (z['state'].s) {
    'Ready' => GpTag(label: t.text('mobile.dns.ready'), tone: GpTone.success),
    'Error' ||
    'Failed' => GpTag(label: t.text('mobile.dns.error'), tone: GpTone.danger),
    _ => GpTag(label: z['state'].os ?? t.text('mobile.clusters.unknown')),
  };
}

String _kindText(Translator t, J z) => t.text(
  'mobile.dns.kind.${z['kind'].s.toLowerCase()}',
  fallback: z['kind'].s,
);

/// The DNS providers a zone can be connected at, with the credential keys
/// each one needs (`dnsCredentialKeys` of the panel).
const Map<String, List<String>> _providerKeys = {
  'cloudflare': ['apiToken'],
  'hetzner': ['apiToken'],
  'ovh': ['endpoint', 'applicationKey', 'applicationSecret', 'consumerKey'],
  'rfc2136': ['server', 'tsigName', 'tsigAlgorithm', 'tsigSecret'],
};

/// Credential keys typed as passwords.
const Set<String> _secretKeys = {
  'apiToken',
  'applicationSecret',
  'consumerKey',
  'tsigSecret',
};

/// Record types an administrator may write.
const List<String> _recordTypes = [
  'A',
  'AAAA',
  'CNAME',
  'MX',
  'TXT',
  'SRV',
  'CAA',
  'NS',
];

final RegExp _zoneName = RegExp(
  r'^([a-z0-9]([-a-z0-9]{0,61}[a-z0-9])?)(\.[a-z0-9]([-a-z0-9]{0,61}[a-z0-9])?)+$',
);

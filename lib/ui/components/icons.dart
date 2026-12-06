import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// One shape of a Lucide icon on its 24 × 24 grid.
sealed class _Shape {
  const _Shape();
}

class _PathShape extends _Shape {
  const _PathShape(this.d);
  final String d;
}

class _Circle extends _Shape {
  const _Circle(this.cx, this.cy, this.r);
  final double cx;
  final double cy;
  final double r;
}

class _Rect extends _Shape {
  const _Rect(this.x, this.y, this.w, this.h, this.r);
  final double x;
  final double y;
  final double w;
  final double h;
  final double r;
}

/// The Lucide icons of `mobile.fig` (ISC licence), drawn as strokes of
/// width 2 on a 24 grid with round caps and joins. No icon font is used.
enum GpIcons {
  back,
  close,
  search,
  copy,
  users,
  cpu,
  memory,
  refresh,
  plus,
  trash,
  alert,
  info,
  offline,
  check,
  server,
  lock,
  eye,
  arrowDown,
  shield,
  layers,
  chevronDown,
  more,
  send,
  pause,
  play,
  settings,
  userX,
  ban,
  archive,
  monitor,
  xCircle,
  checkCircle,
  moon,
  chevronRight,
  languages,
  palette,
  fileText,
  logOut,
  download,
  home,
  menu,
  folder,
  folderPlus,
  file,
  filePlus,
  upload,
  package,
  puzzle,
  calendar,
  clock,
  globe,
  key,
  user,
  terminal,
  link,
  share,
  pencil,
  power,
  history,
  restore,
  database,
  hardDrive,
  activity,
  list,
  sliders,
  zap,
  network,
  mail,
  bell,
  transfer,
  eraser,
  cloud,
  tag,
  mapPin,
  braces,
  gauge,
  arrowUp,
  filter,
  squareTerminal,
  externalLink,
  stop,
  userPlus,
}

const Map<GpIcons, List<_Shape>> _iconShapes = <GpIcons, List<_Shape>>{
  GpIcons.back: [_PathShape('m15 18-6-6 6-6')],
  GpIcons.close: [_PathShape('M18 6 6 18M6 6l12 12')],
  GpIcons.search: [_Circle(11, 11, 8), _PathShape('m21 21-4.3-4.3')],
  GpIcons.copy: [
    _Rect(8, 8, 14, 14, 2),
    _PathShape('M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2'),
  ],
  GpIcons.users: [
    _PathShape('M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2'),
    _Circle(9, 7, 4),
    _PathShape('M22 21v-2a4 4 0 0 0-3-3.87'),
    _PathShape('M16 3.13a4 4 0 0 1 0 7.75'),
  ],
  GpIcons.cpu: [
    _Rect(4, 4, 16, 16, 2),
    _Rect(9, 9, 6, 6, 1),
    _PathShape('M15 2v2M15 20v2M2 15h2M2 9h2M20 15h2M20 9h2M9 2v2M9 20v2'),
  ],
  GpIcons.memory: [
    _PathShape('M6 19v-3M10 19v-3M14 19v-3M18 19v-3M8 11V9M16 11V9M12 11V9'),
    _PathShape('M2 15h20'),
    _PathShape(
      'M2 7a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v1.1a2 2 0 0 0 0 3.837V17a2 2 0 0 1-2 '
      '2H4a2 2 0 0 1-2-2v-5.1a2 2 0 0 0 0-3.837Z',
    ),
  ],
  GpIcons.refresh: [
    _PathShape('M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8'),
    _PathShape('M21 3v5h-5'),
    _PathShape('M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16'),
    _PathShape('M8 16H3v5'),
  ],
  GpIcons.plus: [_PathShape('M5 12h14M12 5v14')],
  GpIcons.trash: [
    _PathShape(
      'M3 6h18M19 6v14c0 1-1 2-2 2H7c-1 0-2-1-2-2V6M8 6V4c0-1 1-2 2-2h4c1 0 '
      '2 1 2 2v2',
    ),
  ],
  GpIcons.alert: [
    _PathShape(
      'm21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 '
      '1.73-3',
    ),
    _PathShape('M12 9v4M12 17h.01'),
  ],
  GpIcons.info: [_Circle(12, 12, 10), _PathShape('M12 16v-4M12 8h.01')],
  GpIcons.offline: [
    _PathShape(
      'M12 20h.01M8.5 16.43a5 5 0 0 1 7 0M2 8.82a15 15 0 0 1 4.17-2.65M10.66 '
      '5c4.01-.36 8.14.9 11.34 3.76M16.85 11.25a10 10 0 0 1 2.22 1.68M5 13a10 '
      '10 0 0 1 5.24-2.76M2 2l20 20',
    ),
  ],
  GpIcons.check: [_PathShape('M20 6 9 17l-5-5')],
  GpIcons.server: [
    _Rect(2, 2, 20, 8, 2),
    _Rect(2, 14, 20, 8, 2),
    _PathShape('M6 6h.01M6 18h.01'),
  ],
  GpIcons.lock: [
    _Rect(3, 11, 18, 11, 2),
    _PathShape('M7 11V7a5 5 0 0 1 10 0v4'),
  ],
  GpIcons.eye: [
    _PathShape('M2 12s3-7 10-7 10 7 10 7-3 7-10 7-10-7-10-7Z'),
    _Circle(12, 12, 3),
  ],
  GpIcons.arrowDown: [_PathShape('M12 5v14M19 12l-7 7-7-7')],
  GpIcons.shield: [
    _PathShape(
      'M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 '
      '1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 '
      '5 19 5a1 1 0 0 1 1 1z',
    ),
  ],
  GpIcons.layers: [
    _PathShape(
      'm12.83 2.18a2 2 0 0 0-1.66 0L2.6 6.08a1 1 0 0 0 0 1.83l8.58 3.91a2 2 0 '
      '0 0 1.66 0l8.58-3.9a1 1 0 0 0 0-1.83Z',
    ),
    _PathShape('m22 17.65-9.17 4.16a2 2 0 0 1-1.66 0L2 17.65'),
    _PathShape('m22 12.65-9.17 4.16a2 2 0 0 1-1.66 0L2 12.65'),
  ],
  GpIcons.chevronDown: [_PathShape('m6 9 6 6 6-6')],
  GpIcons.more: [_Circle(12, 12, 1), _Circle(12, 5, 1), _Circle(12, 19, 1)],
  GpIcons.send: [
    _PathShape(
      'M14.536 21.686a.5.5 0 0 0 .937-.024l6.5-19a.496.496 0 0 0-.635-.635l-19 6.5a.5.5 0 0 0-.024.937l7.93 3.18a2 2 0 0 1 1.112 1.11z',
    ),
    _PathShape('m21.854 2.147-10.94 10.939'),
  ],
  GpIcons.pause: [_Rect(14, 4, 4, 16, 1), _Rect(6, 4, 4, 16, 1)],
  GpIcons.play: [_PathShape('M6 3 20 12 6 21Z')],
  GpIcons.settings: [
    _PathShape(
      'M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 '
      '0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 '
      '1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 '
      '0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 '
      '0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 '
      '0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 '
      '0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 '
      '2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 '
      '2 0 0 0-2-2z',
    ),
    _Circle(12, 12, 3),
  ],
  GpIcons.userX: [
    _PathShape('M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2'),
    _Circle(9, 7, 4),
    _PathShape('m17 8 5 5M22 8l-5 5'),
  ],
  GpIcons.ban: [_Circle(12, 12, 10), _PathShape('m4.9 4.9 14.2 14.2')],
  GpIcons.archive: [
    _Rect(2, 3, 20, 5, 1),
    _PathShape('M4 8v11a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8M10 12h4'),
  ],
  GpIcons.monitor: [_Rect(2, 3, 20, 14, 2), _PathShape('M8 21h8M12 17v4')],
  GpIcons.xCircle: [_Circle(12, 12, 10), _PathShape('m15 9-6 6M9 9l6 6')],
  GpIcons.checkCircle: [_Circle(12, 12, 10), _PathShape('m9 12 2 2 4-4')],
  GpIcons.moon: [_PathShape('M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z')],
  GpIcons.chevronRight: [_PathShape('m9 18 6-6-6-6')],
  GpIcons.languages: [
    _PathShape('m5 8 6 6'),
    _PathShape('m4 14 6-6 2-3'),
    _PathShape('M2 5h12'),
    _PathShape('M7 2h1'),
    _PathShape('m22 22-5-10-5 10'),
    _PathShape('M14 18h6'),
  ],
  GpIcons.palette: [
    _PathShape(
      'M12 22a1 1 0 0 1 0-20 10 9 0 0 1 10 9 5 5 0 0 1-5 5h-2.25a1.75 1.75 '
      '0 0 0-1.4 2.8l.3.4a1.75 1.75 0 0 1-1.4 2.8z',
    ),
    _Circle(13.5, 6.5, 0.5),
    _Circle(17.5, 10.5, 0.5),
    _Circle(6.5, 12.5, 0.5),
    _Circle(8.5, 7.5, 0.5),
  ],
  GpIcons.fileText: [
    _PathShape(
      'M6 22a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h8a2.4 2.4 0 0 1 1.704.706l3.588 '
      '3.588A2.4 2.4 0 0 1 20 8v12a2 2 0 0 1-2 2z',
    ),
    _PathShape('M14 2v5a1 1 0 0 0 1 1h5'),
    _PathShape('M10 9H8M16 13H8M16 17H8'),
  ],
  GpIcons.logOut: [
    _PathShape('m16 17 5-5-5-5'),
    _PathShape('M21 12H9'),
    _PathShape('M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4'),
  ],
  GpIcons.download: [
    _PathShape('M12 15V3'),
    _PathShape('M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4'),
    _PathShape('m7 10 5 5 5-5'),
  ],
  GpIcons.home: [
    _PathShape('M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8'),
    _PathShape(
      'M3 10a2 2 0 0 1 .709-1.528l7-5.999a2 2 0 0 1 2.582 0l7 5.999A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z',
    ),
  ],
  GpIcons.menu: [_PathShape('M4 12h16M4 6h16M4 18h16')],
  GpIcons.folder: [
    _PathShape(
      'M20 20a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.69-.9L9.6 3.9A2 2 0 0 0 7.93 3H4a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2Z',
    ),
  ],
  GpIcons.folderPlus: [
    _PathShape('M12 10v6M9 13h6'),
    _PathShape(
      'M20 20a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.69-.9L9.6 3.9A2 2 0 0 0 7.93 3H4a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2Z',
    ),
  ],
  GpIcons.file: [
    _PathShape('M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7Z'),
    _PathShape('M14 2v4a2 2 0 0 0 2 2h4'),
  ],
  GpIcons.filePlus: [
    _PathShape('M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7Z'),
    _PathShape('M14 2v4a2 2 0 0 0 2 2h4'),
    _PathShape('M9 15h6M12 18v-6'),
  ],
  GpIcons.upload: [
    _PathShape('M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4'),
    _PathShape('m17 8-5-5-5 5'),
    _PathShape('M12 3v12'),
  ],
  GpIcons.package: [
    _PathShape(
      'M11 21.73a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16V8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73z',
    ),
    _PathShape('M12 22V12'),
    _PathShape('m3.3 7 8.7 5 8.7-5'),
    _PathShape('m7.5 4.27 9 5.15'),
  ],
  GpIcons.puzzle: [
    _PathShape(
      'M19.439 7.85c-.049.322.059.648.289.878l1.568 1.568c.47.47.706 1.087.706 1.704s-.235 1.233-.706 1.704l-1.611 1.611a.98.98 0 0 1-.837.276c-.47-.07-.802-.48-.968-.925a2.501 2.501 0 1 0-3.214 3.214c.446.166.855.497.925.968a.979.979 0 0 1-.276.837l-1.61 1.61a2.404 2.404 0 0 1-1.705.707 2.402 2.402 0 0 1-1.704-.706l-1.568-1.568a1.026 1.026 0 0 0-.877-.29c-.493.074-.84.504-1.02.968a2.5 2.5 0 1 1-3.237-3.237c.464-.18.894-.527.967-1.02a1.026 1.026 0 0 0-.289-.877l-1.568-1.568A2.402 2.402 0 0 1 1.998 12c0-.617.236-1.234.706-1.704L4.23 8.77c.24-.24.581-.353.917-.303.515.077.877.528 1.073 1.01a2.5 2.5 0 1 0 3.259-3.259c-.482-.196-.933-.558-1.01-1.073-.05-.336.062-.676.303-.917l1.525-1.525A2.402 2.402 0 0 1 12 1.998c.617 0 1.234.236 1.704.706l1.568 1.568c.23.23.556.338.877.29.493-.074.84-.504 1.02-.968a2.5 2.5 0 1 1 3.237 3.237c-.464.18-.894.527-.967 1.02Z',
    ),
  ],
  GpIcons.calendar: [
    _Rect(3, 4, 18, 18, 2),
    _PathShape('M16 2v4M8 2v4M3 10h18'),
  ],
  GpIcons.clock: [_Circle(12, 12, 10), _PathShape('M12 6v6l4 2')],
  GpIcons.globe: [
    _Circle(12, 12, 10),
    _PathShape('M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20'),
    _PathShape('M2 12h20'),
  ],
  GpIcons.key: [
    _PathShape(
      'm15.5 7.5 2.3 2.3a1 1 0 0 0 1.4 0l2.1-2.1a1 1 0 0 0 0-1.4L19 4',
    ),
    _PathShape('m21 2-9.6 9.6'),
    _Circle(7.5, 15.5, 5.5),
  ],
  GpIcons.user: [
    _PathShape('M19 21v-2a4 4 0 0 0-4-4H9a4 4 0 0 0-4 4v2'),
    _Circle(12, 7, 4),
  ],
  GpIcons.terminal: [_PathShape('m4 17 6-6-6-6'), _PathShape('M12 19h8')],
  GpIcons.link: [
    _PathShape('M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71'),
    _PathShape('M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71'),
  ],
  GpIcons.share: [
    _Circle(18, 5, 3),
    _Circle(6, 12, 3),
    _Circle(18, 19, 3),
    _PathShape('M8.59 13.51l6.83 3.98M15.41 6.51l-6.82 3.98'),
  ],
  GpIcons.pencil: [
    _PathShape(
      'M21.174 6.812a1 1 0 0 0-3.986-3.987L3.842 16.174a2 2 0 0 0-.5.83l-1.321 4.352a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497z',
    ),
    _PathShape('m15 5 4 4'),
  ],
  GpIcons.power: [
    _PathShape('M12 2v10'),
    _PathShape('M18.4 6.6a9 9 0 1 1-12.77.04'),
  ],
  GpIcons.history: [
    _PathShape('M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8'),
    _PathShape('M3 3v5h5'),
    _PathShape('M12 7v5l4 2'),
  ],
  GpIcons.restore: [
    _PathShape('M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8'),
    _PathShape('M3 3v5h5'),
  ],
  GpIcons.database: [
    _PathShape('M3 5a9 3 0 1 0 18 0a9 3 0 1 0-18 0'),
    _PathShape('M3 5v14a9 3 0 0 0 18 0V5'),
    _PathShape('M3 12a9 3 0 0 0 18 0'),
  ],
  GpIcons.hardDrive: [
    _PathShape('M22 12H2'),
    _PathShape(
      'M5.45 5.11 2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.45-6.89A2 2 0 0 0 16.76 4H7.24a2 2 0 0 0-1.79 1.11z',
    ),
    _PathShape('M6 16h.01M10 16h.01'),
  ],
  GpIcons.activity: [
    _PathShape(
      'M22 12h-2.48a2 2 0 0 0-1.93 1.46l-2.35 8.36a.25.25 0 0 1-.48 0L9.24 2.18a.25.25 0 0 0-.48 0l-2.35 8.36A2 2 0 0 1 4.49 12H2',
    ),
  ],
  GpIcons.list: [
    _PathShape('M3 12h.01M3 18h.01M3 6h.01M8 12h13M8 18h13M8 6h13'),
  ],
  GpIcons.sliders: [
    _PathShape(
      'M21 4h-7M10 4H3M21 12h-9M8 12H3M21 20h-5M12 20H3M14 2v4M8 10v4M16 18v4',
    ),
  ],
  GpIcons.zap: [
    _PathShape(
      'M4 14a1 1 0 0 1-.78-1.63l9.9-10.2a.5.5 0 0 1 .86.46l-1.92 6.02A1 1 0 0 0 13 10h7a1 1 0 0 1 .78 1.63l-9.9 10.2a.5.5 0 0 1-.86-.46l1.92-6.02A1 1 0 0 0 11 14z',
    ),
  ],
  GpIcons.network: [
    _Rect(16, 16, 6, 6, 1),
    _Rect(2, 16, 6, 6, 1),
    _Rect(9, 2, 6, 6, 1),
    _PathShape('M5 16v-3a1 1 0 0 1 1-1h12a1 1 0 0 1 1 1v3M12 12V8'),
  ],
  GpIcons.mail: [
    _Rect(2, 4, 20, 16, 2),
    _PathShape('m22 7-8.991 5.727a2 2 0 0 1-2.009 0L2 7'),
  ],
  GpIcons.bell: [
    _PathShape('M10.268 21a2 2 0 0 0 3.464 0'),
    _PathShape(
      'M3.262 15.326A1 1 0 0 0 4 17h16a1 1 0 0 0 .74-1.673C19.41 13.956 18 12.499 18 8A6 6 0 0 0 6 8c0 4.499-1.411 5.956-2.738 7.326',
    ),
  ],
  GpIcons.transfer: [_PathShape('M8 3 4 7l4 4M4 7h16M16 21l4-4-4-4M20 17H4')],
  GpIcons.eraser: [
    _PathShape(
      'm7 21-4.3-4.3c-1-1-1-2.5 0-3.4l9.6-9.6c1-1 2.5-1 3.4 0l5.6 5.6c1 1 1 2.5 0 3.4L13 21',
    ),
    _PathShape('M22 21H7'),
    _PathShape('m5 11 9 9'),
  ],
  GpIcons.cloud: [
    _PathShape('M17.5 19H9a7 7 0 1 1 6.71-9h1.79a4.5 4.5 0 1 1 0 9Z'),
  ],
  GpIcons.tag: [
    _PathShape(
      'M12.586 2.586A2 2 0 0 0 11.172 2H4a2 2 0 0 0-2 2v7.172a2 2 0 0 0 .586 1.414l8.704 8.704a2.426 2.426 0 0 0 3.42 0l6.58-6.58a2.426 2.426 0 0 0 0-3.42z',
    ),
    _Circle(7.5, 7.5, .5),
  ],
  GpIcons.mapPin: [
    _PathShape(
      'M20 10c0 4.993-5.539 10.193-7.399 11.799a1 1 0 0 1-1.202 0C9.539 20.193 4 14.993 4 10a8 8 0 0 1 16 0',
    ),
    _Circle(12, 10, 3),
  ],
  GpIcons.braces: [
    _PathShape(
      'M8 3H7a2 2 0 0 0-2 2v5a2 2 0 0 1-2 2 2 2 0 0 1 2 2v5c0 1.1.9 2 2 2h1M16 21h1a2 2 0 0 0 2-2v-5c0-1.1.9-2 2-2a2 2 0 0 1-2-2V5a2 2 0 0 0-2-2h-1',
    ),
  ],
  GpIcons.gauge: [
    _PathShape('m12 14 4-4'),
    _PathShape('M3.34 19a10 10 0 1 1 17.32 0'),
  ],
  GpIcons.arrowUp: [_PathShape('m5 12 7-7 7 7'), _PathShape('M12 19V5')],
  GpIcons.filter: [
    _PathShape(
      'M10 20a1 1 0 0 0 .553.895l2 1A1 1 0 0 0 14 21v-7a2 2 0 0 1 .517-1.341L21.74 4.67A1 1 0 0 0 21 3H3a1 1 0 0 0-.742 1.67l7.225 7.989A2 2 0 0 1 10 14z',
    ),
  ],
  GpIcons.squareTerminal: [
    _Rect(3, 3, 18, 18, 2),
    _PathShape('m7 11 2-2-2-2M11 13h4'),
  ],
  GpIcons.externalLink: [
    _PathShape(
      'M15 3h6v6M10 14 21 3M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6',
    ),
  ],
  GpIcons.stop: [_Rect(5, 5, 14, 14, 2)],
  GpIcons.userPlus: [
    _PathShape('M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2'),
    _Circle(9, 7, 4),
    _PathShape('M19 8v6M22 11h-6'),
  ],
};

final Map<GpIcons, Path> _pathCache = <GpIcons, Path>{};

Path _iconPath(GpIcons icon) => _pathCache.putIfAbsent(icon, () {
  final path = Path();
  for (final shape in _iconShapes[icon]!) {
    switch (shape) {
      case _PathShape(:final d):
        _SvgPathParser(d, path).parse();
      case _Circle(:final cx, :final cy, :final r):
        path.addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));
      case _Rect(:final x, :final y, :final w, :final h, :final r):
        path.addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
        );
    }
  }
  return path;
});

/// A Lucide icon. Decorative: the control that holds it carries the
/// screen-reader label.
class GpIcon extends StatelessWidget {
  const GpIcon(this.icon, {required this.color, this.size = 24, super.key});

  final GpIcons icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _IconPainter(icon, color)),
    ),
  );
}

class _IconPainter extends CustomPainter {
  const _IconPainter(this.icon, this.color);

  final GpIcons icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 24;
    // Build the path before touching the canvas, so a bad path can never
    // leave the canvas scaled for the widgets painted after this one.
    final path = _iconPath(icon);
    canvas.save();
    canvas.scale(scale);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IconPainter oldDelegate) =>
      oldDelegate.icon != icon || oldDelegate.color != color;
}

/// Reads the SVG path data commands Lucide uses (M L H V C S Q T A Z,
/// absolute and relative) into a [Path].
class _SvgPathParser {
  _SvgPathParser(this._d, this._path);

  final String _d;
  final Path _path;
  int _i = 0;
  double _x = 0;
  double _y = 0;
  double _startX = 0;
  double _startY = 0;

  // Last control point of the previous C/S (or Q/T) segment, for the
  // reflected first control point of S (or T); null after any other command.
  Offset? _lastCubic;
  Offset? _lastQuad;

  static final RegExp _number = RegExp(
    r'[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?',
  );

  void parse() {
    String? command;
    while (true) {
      _skipSeparators();
      if (_i >= _d.length) return;
      final c = _d[_i];
      if (RegExp('[A-Za-z]').hasMatch(c)) {
        command = c;
        _i++;
      } else if (command == null) {
        throw FormatException('path data must start with a command', _d, _i);
      }
      command = _run(command);
    }
  }

  /// Runs one segment of [command]; returns the command implied for numbers
  /// that follow without a letter.
  String _run(String command) {
    final rel = command.toLowerCase() == command;
    final ox = rel ? _x : 0.0;
    final oy = rel ? _y : 0.0;
    final upper = command.toUpperCase();
    // Only a C/S (Q/T) segment sets these again below, so S (T) reflects
    // a control point only right after another cubic (quadratic).
    final prevCubic = _lastCubic;
    final prevQuad = _lastQuad;
    _lastCubic = null;
    _lastQuad = null;
    switch (upper) {
      case 'M':
        _x = ox + _num();
        _y = oy + _num();
        _path.moveTo(_x, _y);
        _startX = _x;
        _startY = _y;
        return rel ? 'l' : 'L';
      case 'L':
        _x = ox + _num();
        _y = oy + _num();
        _path.lineTo(_x, _y);
      case 'H':
        _x = ox + _num();
        _path.lineTo(_x, _y);
      case 'V':
        _y = oy + _num();
        _path.lineTo(_x, _y);
      case 'C':
        final x1 = ox + _num(), y1 = oy + _num();
        final x2 = ox + _num(), y2 = oy + _num();
        _x = ox + _num();
        _y = oy + _num();
        _path.cubicTo(x1, y1, x2, y2, _x, _y);
        _lastCubic = Offset(x2, y2);
      case 'S':
        final x1 = prevCubic == null ? _x : 2 * _x - prevCubic.dx;
        final y1 = prevCubic == null ? _y : 2 * _y - prevCubic.dy;
        final x2 = ox + _num(), y2 = oy + _num();
        _x = ox + _num();
        _y = oy + _num();
        _path.cubicTo(x1, y1, x2, y2, _x, _y);
        _lastCubic = Offset(x2, y2);
      case 'Q':
        final x1 = ox + _num(), y1 = oy + _num();
        _x = ox + _num();
        _y = oy + _num();
        _path.quadraticBezierTo(x1, y1, _x, _y);
        _lastQuad = Offset(x1, y1);
      case 'T':
        final x1 = prevQuad == null ? _x : 2 * _x - prevQuad.dx;
        final y1 = prevQuad == null ? _y : 2 * _y - prevQuad.dy;
        _x = ox + _num();
        _y = oy + _num();
        _path.quadraticBezierTo(x1, y1, _x, _y);
        _lastQuad = Offset(x1, y1);
      case 'A':
        final rx = _num(), ry = _num(), rotation = _num();
        final largeArc = _flag();
        final sweep = _flag();
        _x = ox + _num();
        _y = oy + _num();
        _path.arcToPoint(
          Offset(_x, _y),
          radius: Radius.elliptical(rx, ry),
          rotation: rotation,
          largeArc: largeArc,
          clockwise: sweep,
        );
      case 'Z':
        _path.close();
        _x = _startX;
        _y = _startY;
      default:
        throw FormatException('unsupported path command $command', _d, _i);
    }
    return command;
  }

  void _skipSeparators() {
    while (_i < _d.length && (_d[_i] == ' ' || _d[_i] == ',')) {
      _i++;
    }
  }

  double _num() {
    _skipSeparators();
    final match = _number.matchAsPrefix(_d, _i);
    if (match == null) throw FormatException('expected a number', _d, _i);
    _i = match.end;
    return double.parse(match[0]!);
  }

  bool _flag() {
    _skipSeparators();
    final c = _d[_i];
    _i++;
    return c == '1';
  }
}

/// Spins its child while [spinning] (the refresh indicator).
class GpSpin extends StatefulWidget {
  const GpSpin({required this.child, this.spinning = true, super.key});

  final Widget child;
  final bool spinning;

  @override
  State<GpSpin> createState() => _GpSpinState();
}

class _GpSpinState extends State<GpSpin> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(GpSpin oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.spinning && !_controller.isAnimating) {
      // The TickerFuture of repeat() completes only when the animation
      // stops; nothing waits for it.
      unawaited(_controller.repeat());
    } else if (!widget.spinning && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, child) =>
        Transform.rotate(angle: _controller.value * 2 * math.pi, child: child),
    child: widget.child,
  );
}

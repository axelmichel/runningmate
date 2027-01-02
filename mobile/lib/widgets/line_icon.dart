import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Line icons on a 24 px grid with 2 px round strokes, as the desktop app draws them.
///
/// `running` and `walking` are the figures of `app/src/components/icons.tsx`, `shoe`, `laptop`, `phone` and `watch`
/// are from the drafts. The others are from Lucide (https://lucide.dev, ISC licence, Copyright (c)
/// Lucide Icons and Contributors).
enum LineIcons {
  running(
    '<circle cx="15" cy="4" r="1"/><path d="M14 7.5 11 13"/>'
    '<path d="m8.5 10.5 2-3H14l2.5 3H19"/><path d="M11 13l3.5 2.5-.5 5"/>'
    '<path d="m11 13-2.5 4H4.5"/>',
  ),
  walking(
    '<circle cx="13" cy="4" r="1"/><path d="M12.5 7.5 10.5 13.5"/><path d="m8 11 4.5-3.5 2.5 3.5"/>'
    '<path d="m6.5 21 2-3.5 2-4"/><path d="m10.5 13.5 2.5 3.5 1 4"/>',
  ),
  bike(
    '<circle cx="18.5" cy="17.5" r="3.5"/><circle cx="5.5" cy="17.5" r="3.5"/>'
    '<circle cx="15" cy="5" r="1"/><path d="M12 17.5V14l-3-3 4-3 2 3h2"/>',
  ),
  shoe(
    '<path d="M3 8v8a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2c0-2.5-2-3.5-4-4l-3-1-4-5-2 2H5.5C4.5 8 3.5 7 3 6Z'
    'M3 14h18M11 10l1.5-1M13 12l1.5-1"/>',
  ),
  footprints(
    '<path d="M4 16v-2.38C4 11.5 2.97 10.5 3 8c.03-2.72 1.49-6 4.5-6C9.37 2 10 3.8 10 5.5'
    'c0 3.11-2 5.66-2 8.68V16a2 2 0 1 1-4 0ZM20 20v-2.38c0-2.12 1.03-3.12 1-5.62'
    '-.03-2.72-1.49-6-4.5-6C14.63 6 14 7.8 14 9.5c0 3.11 2 5.66 2 8.68V20a2 2 0 1 0 4 0Z'
    'M16 17h4M4 13h4"/>',
  ),
  plus('<path d="M5 12h14M12 5v14"/>'),
  flag(
    '<path d="M4 22V4a1 1 0 0 1 .4-.8A6 6 0 0 1 8 2c3 0 5 2 7.33 2q2 0 3.07-.8A1 1 0 0 1 20 4'
    'v10a1 1 0 0 1-.4.8A6 6 0 0 1 16 16c-3 0-5-2-8-2a6 6 0 0 0-4 1.53"/>',
  ),
  more(
    '<path d="M11 12a1 1 0 1 0 2 0a1 1 0 1 0-2 0M18 12a1 1 0 1 0 2 0a1 1 0 1 0-2 0'
    'M4 12a1 1 0 1 0 2 0a1 1 0 1 0-2 0"/>',
  ),
  chevronLeft('<path d="m15 18-6-6 6-6"/>'),
  chevronRight('<path d="m9 18 6-6-6-6"/>'),
  chart('<path d="M3 3v16a2 2 0 0 0 2 2h16M7 14l4-4 3 3 6-6"/>'),
  expand('<path d="M15 3h6v6M9 21H3v-6M21 3l-7 7M3 21l7-7"/>'),
  heart(
    '<path d="M19 14c1.5-1.5 3-3.2 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.8 0-3 .5-4.5 2-1.5-1.5-2.7-2'
    '-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4 3 5.5l7 7Z"/>',
  ),
  laptop('<path d="M5 5h14a1 1 0 0 1 1 1v10H4V6a1 1 0 0 1 1-1M2 19h20"/>'),
  phone(
    '<path d="M8 2h8a2 2 0 0 1 2 2v16a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2M11 18h2"/>',
  ),
  settings(
    '<path d="M21 4h-7M10 4H3M21 12h-9M8 12H3M21 20h-5M12 20H3M14 2v4M8 10v4M16 18v4"/>',
  ),
  folder(
    '<path d="M4 20h16a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.7-.9L9.6 3.9A2 2 0 0 0 7.9 3'
    'H4a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2Z"/>',
  ),
  close('<path d="M18 6 6 18M6 6l12 12"/>'),

  /// Without a circle, as it stands in one.
  info('<path d="M12 11v7M12 6h.01"/>'),
  check('<path d="M20 6 9 17l-5-5"/>'),
  warning(
    '<path d="M12 9v4M12 17h.01M10.29 3.86 1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86'
    'a2 2 0 0 0-3.42 0z"/>',
  ),
  pencil(
    '<path d="M21.174 6.812a1 1 0 0 0-3.986-3.987L3.842 16.174a2 2 0 0 0-.5.83l-1.321 4.352'
    'a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497zM15 5l4 4"/>',
  ),
  minus('<path d="M5 12h14"/>'),
  arrowUp('<path d="M12 20V5M5 12l7-7 7 7"/>'),
  arrowDown('<path d="M12 4v15M5 12l7 7 7-7"/>'),
  skip('<path d="m6 17 5-5-5-5M13 17l5-5-5-5"/>'),
  calendarCheck(
    '<path d="M8 2v4M16 2v4M5 4h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2'
    'M3 10h18M9 16l2 2 4-4"/>',
  ),
  infoCircle('<circle cx="12" cy="12" r="10"/><path d="M12 16v-4M12 8h.01"/>'),
  watch(
    '<path d="M12 10v2.2l1.6 1M6 12a6 6 0 1 0 12 0a6 6 0 1 0-12 0M16.1 7.7l-.8-3.6a2 2 0 0 0-2-1.6'
    'h-2.7a2 2 0 0 0-2 1.6L7.9 7.7M7.9 16.3l.8 3.6a2 2 0 0 0 2 1.6h2.7a2 2 0 0 0 2-1.6l.8-3.6"/>',
  ),

  /// The only one that is filled.
  star(
    '<path fill="#000" stroke="none" d="M11.525 2.295a.53.53 0 0 1 .95 0l2.31 4.679a2.123 2.123 0 0 0 1.595 1.16'
    'l5.166.756a.53.53 0 0 1 .294.904l-3.736 3.638a2.123 2.123 0 0 0-.611 1.878l.882 5.14'
    'a.53.53 0 0 1-.771.56l-4.618-2.428a2.122 2.122 0 0 0-1.973 0L6.396 21.01'
    'a.53.53 0 0 1-.77-.56l.881-5.139a2.122 2.122 0 0 0-.611-1.879L2.16 9.795'
    'a.53.53 0 0 1 .294-.906l5.165-.755a2.122 2.122 0 0 0 1.597-1.16z"/>',
  ),
  route(
    '<path d="M3 19a3 3 0 1 0 6 0a3 3 0 1 0-6 0M9 19h8.5a3.5 3.5 0 0 0 0-7h-11a3.5 3.5 0 0 1 0-7H15'
    'M15 5a3 3 0 1 0 6 0a3 3 0 1 0-6 0"/>',
  ),
  trophy(
    '<path d="M6 9H4.5a2.5 2.5 0 0 1 0-5H6M18 9h1.5a2.5 2.5 0 0 0 0-5H18M4 22h16M10 14.66V17'
    'c0 .55-.47.98-.97 1.21C7.85 18.75 7 20.24 7 22M14 14.66V17c0 .55.47.98.97 1.21'
    'C16.15 18.75 17 20.24 17 22M18 2H6v7a6 6 0 0 0 12 0V2Z"/>',
  ),
  mountain('<path d="m8 3 4 8 5-5 5 15H2L8 3Z"/>'),
  activity(
    '<path d="M22 12h-2.48a2 2 0 0 0-1.93 1.46l-2.35 8.36a.25.25 0 0 1-.48 0L9.24 2.18'
    'a.25.25 0 0 0-.48 0l-2.35 8.36A2 2 0 0 1 4.49 12H2"/>',
  ),
  heartPulse(
    '<path d="M2 9.5a5.5 5.5 0 0 1 9.591-3.676.56.56 0 0 0 .818 0A5.49 5.49 0 0 1 22 9.5'
    'c0 2.29-1.5 4-3 5.5l-5.492 5.313a2 2 0 0 1-3 .019L5 15c-1.5-1.5-3-3.2-3-5.5"/>'
    '<path d="M3.22 13H9.5l.5-1 2 4.5 2-7 1.5 3.5h5.27"/>',
  ),
  link(
    '<path d="M9 17H7A5 5 0 0 1 7 7h2"/><path d="M15 7h2a5 5 0 1 1 0 10h-2"/>'
    '<path d="M8 12h8"/>',
  ),
  refresh(
    '<path d="M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8"/><path d="M21 3v5h-5"/>'
    '<path d="M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16"/><path d="M8 16H3v5"/>',
  );

  const LineIcons(this._shapes);

  final String _shapes;

  String svg(double stroke) =>
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000" '
      'stroke-width="$stroke" stroke-linecap="round" stroke-linejoin="round">$_shapes</svg>';
}

/// One of the [LineIcons] in one colour.
class LineIcon extends StatelessWidget {
  const LineIcon(
    this.icon, {
    super.key,
    required this.color,
    this.size = 24,
    this.stroke = 2,
  });

  final LineIcons icon;
  final Color color;
  final double size;

  /// Of the 24 units the shapes are drawn in.
  final double stroke;

  @override
  Widget build(BuildContext context) => SvgPicture.string(
    icon.svg(stroke),
    width: size,
    height: size,
    // It only decorates, as an [Icon] does; VoiceOver would call it an image.
    excludeFromSemantics: true,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}

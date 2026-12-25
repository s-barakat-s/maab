import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The line icons of the adhan pages that the app does not have yet.
enum AdhanIcon {
  compass(
    '<circle cx="12" cy="12" r="8.5"/><path d="m15.5 8.5-2 5-5 2 2-5z"/>',
  ),
  settings(
    '<path d="M3 5h12m4 0h2M3 12h3m4 0h11M3 19h8m4 0h6"/><circle cx="17" cy="5" r="2"/><circle cx="8" cy="12" r="2"/><circle cx="13" cy="19" r="2"/>',
  ),
  back('<path d="M9 5l7 7-7 7"/>'),
  more('<path d="M15 5l-7 7 7 7"/>'),
  bell('<path d="M6 16V11a6 6 0 1 1 12 0v5l1.5 2h-15zM10 21h4"/>'),
  bellOff(
    '<path d="M6 16V11a6 6 0 0 1 9-5.2M18 11v5l1.5 2h-11M10 21h4M4 4l16 16"/>',
  ),
  play('<path d="M8 5.2v13.6L19 12z" fill="#000" stroke="none"/>'),
  pause(
    '<rect x="6.5" y="5" width="3.6" height="14" rx="1.2" fill="#000" stroke="none"/><rect x="13.9" y="5" width="3.6" height="14" rx="1.2" fill="#000" stroke="none"/>',
  ),
  next('<path d="M18 6v12M16 12 6 6v12z" fill="#000"/>'),
  previous('<path d="M6 6v12M8 12l10-6v12z" fill="#000"/>');

  const AdhanIcon(this._shape);

  final String _shape;

  Widget draw({double size = 22, double stroke = 1.8, required Color color}) =>
      SvgPicture.string(
        '<svg viewBox="0 0 24 24" fill="none" stroke="#000" '
        'stroke-width="$stroke" stroke-linecap="round" '
        'stroke-linejoin="round">$_shape</svg>',
        width: size,
        height: size,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        excludeFromSemantics: true,
      );
}

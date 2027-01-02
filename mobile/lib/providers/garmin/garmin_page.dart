import 'package:flutter/painting.dart';

import '../../theme/colors.dart';
import '../../theme/theme.dart';

/// Run on the pages of [host] to give Garmin's form, which comes without styling, the look of the
/// app. It only adds styles, and the viewport if the page names none: nothing is hidden, shown or
/// changed in the form. Where the page works differently from what the styles expect, it stays as
/// usable as before.
String garminPageScript(String host) =>
    '''
(function () {
  if (location.hostname !== '$host') return;
  function add(name, fill) {
    var element = document.createElement(name);
    fill(element);
    (document.head || document.documentElement).appendChild(element);
  }
  if (!document.querySelector('meta[name="viewport"]')) {
    add('meta', function (meta) {
      meta.name = 'viewport';
      meta.content = 'width=device-width, initial-scale=1';
    });
  }
  add('style', function (style) {
    style.textContent = `$_style`;
  });
})();
''';

/// Light or dark as iOS is set. No rule sets `display` or `visibility`: what the page hides stays
/// hidden. A label comes above its field as the field takes the whole line.
final _style =
    '''
:root { color-scheme: light dark; ${_colors(AppColors.light)} }
@media (prefers-color-scheme: dark) { :root { ${_colors(AppColors.dark)} } }
*, *::before, *::after { box-sizing: border-box; }
html { background: var(--background); -webkit-text-size-adjust: 100%; }
body {
  max-width: 420px;
  margin: 0 auto;
  padding: 24px ${AppSpacing.page}px;
  background: var(--background);
  color: var(--text);
  font: 16px/1.4 -apple-system, system-ui, sans-serif;
}
h1, h2 { font-size: 24px; font-weight: 600; }
a { color: var(--primary); }
img, iframe { max-width: 100%; }
label { font-weight: 500; }
input:not([type=hidden], [type=checkbox], [type=radio], [type=submit], [type=button]),
select, textarea {
  -webkit-appearance: none;
  width: 100%;
  min-height: ${AppSpacing.tapTarget}px;
  margin: 6px 0 14px;
  padding: 10px 14px;
  border: 1px solid var(--border);
  border-radius: ${AppRadius.row}px;
  background: var(--card);
  color: var(--text);
  font: inherit;
}
input:focus, select:focus, textarea:focus { outline: none; border-color: var(--primary); }
button[type=submit], button:not([type]), input[type=submit] {
  -webkit-appearance: none;
  width: 100%;
  min-height: ${AppSpacing.tapTarget}px;
  margin: 6px 0 14px;
  padding: 10px 16px;
  border: 0;
  border-radius: ${AppRadius.button}px;
  background: var(--primary);
  color: var(--on-primary);
  font: inherit;
  font-weight: 600;
}
button:disabled, input:disabled { opacity: 0.5; }
''';

String _colors(AppColors colors) => [
  for (final (name, color) in [
    ('background', colors.background),
    ('card', colors.card),
    ('border', colors.border),
    ('text', colors.text),
    ('primary', colors.primary),
    ('on-primary', colors.onPrimary),
  ])
    '--$name: ${_hex(color)};',
].join(' ');

String _hex(Color color) =>
    '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

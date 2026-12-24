# Axel's decisions

They apply to every ticket and take precedence over ticket text, plan and design. New entries come from Axel's answers in tickets.

- iPhone first. The companion app ships through TestFlight for now, not the App Store.
- Runs are mostly recorded with an Apple Watch.
- Screens are built in full from the design in `mobile-screens/`. Parts whose function comes with a later ticket look as designed but do nothing yet and promise nothing; the scope card lists them.
- Tests never depend on real paths of the machine (home directory, system folders). They use temporary folders and inject locations.
- 2026-12-25: The iPhone app works fully without the desktop app. Everything it needs (birthday, sex, weight, maximum and resting heart rate, zones) can be entered in the app itself.
- 2026-12-25: The app stores what it has read and shows it at once when it starts. Refreshing reads only what is new; it never reads years of Apple Health again after the first read.
- 2026-12-25 (O3): Formulas (zones like `resolve_zones`, GAP, training effect, fitness trend) are rebuilt in Dart, not shared from the Rust core. They are checked against the same examples as the Rust tests and `docs/metrics/`.
- 2026-12-25: Pairing with the Mac comes before daily values, settings, analysis, map and providers.
- 2026-12-25 (O2): Map data from OpenStreetMap vector tiles via OpenFreeMap, the address in one constant.
- 2026-12-25 (O4): iPhone and Mac pair directly in the local Wi-Fi with a short code, as in screen 08.
- 2026-12-25 (O5): No step goal for now; the comparison with the usual value is enough.
- Debug or diagnosis screens are never wired to a main button of the app.

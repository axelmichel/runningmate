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
- 2026-12-25 (O5), replaced on 2026-12-26: Steps are a kind of goal like distance or time, never a fixed daily goal. The app never suggests a goal or a value; every goal is set by the user.
- Debug or diagnosis screens are never wired to a main button of the app.
- 2026-12-26: The apps speak English, French and German, on the iPhone and on the desktop. French is translated directly; Axel checks the terms and texts afterwards in the build.
- 2026-12-26: The iPhone navigation has four entries; the fourth, "More", leads to goals, training, routes and settings.
- 2026-12-26: Goals, training, shoes and bikes are kept on both devices and synced in both directions; route segments are kept only on the Mac and shown on the iPhone. Daily values go only from the iPhone to the Mac, after consent.
- 2026-12-26: Work order: first the iPhone app (phases 8 to 14 of `mobile-screens/IMPLEMENTIERUNGSPLAN.md`), then the desktop app (phase 8b and D1 to D7 of `desktop-screens/IMPLEMENTIERUNGSPLAN.md`).

# Axel's decisions

They apply to every ticket and take precedence over ticket text, plan and design. New entries come from Axel's answers in tickets.

- iPhone first. The companion app ships through TestFlight for now, not the App Store.
- Runs are mostly recorded with an Apple Watch.
- Screens are built in full from the design in `mobile-screens/`. Parts whose function comes with a later ticket look as designed but do nothing yet and promise nothing; the scope card lists them.
- Tests never depend on real paths of the machine (home directory, system folders). They use temporary folders and inject locations.

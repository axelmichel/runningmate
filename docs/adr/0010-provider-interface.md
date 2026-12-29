---
id: ADR-0010
title: One interface for all providers of activities
status: proposed
date: 2026-12-25
supersedes:
superseded-by:
scope: ["mobile/lib/providers.dart", "mobile/lib/providers/**", "mobile/lib/screens/provider_screen.dart", "mobile/lib/main.dart"]
enforced-by: []
revisit-when:
---

# One interface for all providers of activities

## Context

The iPhone app gets activities from Apple Health and the Mac. Garmin Connect is to follow, then Strava and others. The
same run is often in several of these places: the watch writes it to Apple Health, and so does the app of the provider.
Each provider has its own login and its own way to fail, and some work only as long as nobody there changes anything.

## Decision

A provider is one entry in `mobile/lib/providers.dart` and one class with five functions (`ProviderService`): log in,
list the activities since a day, load one as TCX or FIT, upload one as TCX, log out. It knows nothing of the database, the
screens or other providers. Everything else is in one place for all of them (`mobile/lib/providers/`).

**Errors.** A provider tells these apart, and the app says each only at this provider: it was not reached; it works
differently from what the app knows (with the step that failed); the login expired; the key of the user's own app was
refused, or a permission is missing ([ADR-0014](0014-strava-with-own-app.md)); a single activity was refused. Only what a provider says about the file itself counts for good. The others, Apple Health and the Mac go on.

**One recording, one row.** `activities` has every recording once. The table `copies` says where else it is: at a
provider or in Apple Health, under which ID, which app wrote it there, and whether it was imported, uploaded, there
already or refused. All rules below follow from this table.

- *Duplicates:* two activities are the same recording if they start at most ten minutes apart and their distance is
  within 1 %, at least 50 m; this is the rule the app has for Apple Health. What the app of a provider wrote to Apple
  Health, recognised by its bundle identifier, is also the same with another distance if it starts within a minute: it
  is the same file. It is left out if the provider has the activity here; otherwise it stays, or older activities would
  disappear.
- *Which version stays:* the one with route and heart rate, then the one with a route, then the one with heart rate.
  Between equals the first one stays. A version the Mac already has is not replaced, also not one the Mac has from the
  same provider. As long as an activity may not be imported, its version is not compared; that is made up for later.
- *Deleted:* if the activity of an entry in `copies` is gone, it was deleted, and does not come back from there. What
  disappears from Apple Health is deleted, whichever version is stored, unless Apple Health has another copy.
- *No circles:* only what has no entry for a provider is uploaded there, and only one version of a recording. What came
  from it, its app wrote, or it lists is never uploaded.
- *At the same time:* Apple Health and the Mac go on while a recording is loaded. So what was decided before is checked
  again when it is stored, and decided anew if it changed.

**Order.** Providers, one after the other, then Apple Health, then uploads. Apple Health waits at most ten seconds. The order
only saves work.

**The Mac is not part of it.** The exchange with the providers and the one with the Mac are two processes: neither starts the
other, waits for it, or says anything of its result. When the app is opened the one with the Mac begins, after Apple Health was
read; that with the providers only if the user turned on **Keep all in sync**, a setting of the iPhone that is off at first.
Each can be started on its own: every provider, and the Mac, in the menu of the button beside the title and under
**Connections**. A sync of one provider goes in the same queue and order as that of all, so that the same recording of two is
still recognised. An
activity that arrives from a provider meanwhile goes to the Mac with the next exchange. The first version of a recording the
Mac gets stays, so of one that is at a provider and in Apple Health that can be the one of Apple Health.

**Export** is off until the user turns it on for a provider. An activity without a route waits a day, as the watch can
write the route later and an upload cannot be replaced.

## Consequences

- Another provider needs a class, an entry in the list and an icon. The test provider in `mobile/test/fake_provider.dart`
  was added that way, without a change to overview, activity screen or exchange.
- Uploads are TCX. A recording that is loaded can also be FIT; it is recognised by its content and read in one place
  (`mobile/lib/providers/fit.dart`), by the same rules as in the desktop app.
- What a provider changes later in an activity that was imported is not noticed.
- The desktop app keeps its own module for Garmin in Rust. The plan wanted one for both; O3 decided against a shared
  core, so a change at Garmin has to be made twice.

## Rejected alternatives

- **A row per source, merged when shown**: every total, trend and goal would have to know the rule for duplicates.
- **Leaving out everything the provider's app wrote to Apple Health**: loses what the provider was not asked for, such
  as activities before the first day or of a sport that is not transferred.

## For agents

- Add a provider as one entry in `mobile/lib/providers.dart` and one class that implements `ProviderService`. No provider by name in screens, database or exchange.
- Never let the exchange with the providers start, wait for or report on the one with the Mac, nor the other way round.
- Keep one row for each recording in `activities`; where else it is belongs into `copies`.
- Never upload what came from a provider, was written by its app or is listed there. Export stays off until the user turns it on.
- Tell a failure only at the provider it belongs to; the others go on.

## Sources

- Decision basis: plan phase 5, steps 3 and 5 to 11; O3 (rebuilt in Dart, not shared from the Rust core)

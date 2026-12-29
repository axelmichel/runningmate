---
id: ADR-0023
title: The Mac can ask the iPhone for a sync
status: proposed
date: 2026-12-29
supersedes:
superseded-by:
scope: ["app/src-tauri/src/iphone/progress.rs", "app/src-tauri/src/iphone/server.rs", "app/src-tauri/src/iphone/mod.rs", "app/src/features/connectors/iphone-panel.tsx", "app/src/features/connectors/sync-state.ts", "mobile/lib/mac/mac_controller.dart", "mobile/lib/main.dart"]
enforced-by: []
revisit-when:
---

# The Mac can ask the iPhone for a sync

## Context

The iPhone runs every exchange, as it decides what is new. **Sync now** on the Mac was therefore switched off. The Mac also only
knew that an iPhone is paired, and drew that as a connection, even with the iPhone switched off. iOS suspends an app that isn't
shown, and nothing in the local network can wake it.

## Decision

**The iPhone asks, the Mac answers.** One more request, only for the paired iPhone; others get `401`.

| Request | Answer |
|---|---|
| `GET /v1/sync` | `{wanted}`: whether someone asked for a sync on the Mac since the last question |

- The iPhone asks every three seconds while its app is shown and no exchange runs, and 15 seconds after an error. It
  stops when the app goes to the background.
- `true` is answered once. The iPhone then reads Apple Health and exchanges as with its own **Sync now**. The providers aren't part of it.
- The wish ends when the iPhone tells progress or a result (ADR-0017), when it asks again without having begun, or when the
  connection is switched off.

**Connected** is an iPhone that was heard from in the last ten seconds; in 90 seconds while a sync runs or was just asked for.

| Case | Then |
|---|---|
| the app isn't open on the iPhone | the Mac says so and keeps the wish until it is |
| the Mac is found later, or at another address | the iPhone keeps looking while its app is shown |
| the app on the Mac is too old (`404`, `405`) | the iPhone doesn't ask again until it is shown the next time |
| disconnected on the Mac (`401`) | the iPhone forgets the Mac, as in every exchange |

## Consequences

- `iphone/progress.rs` keeps the wish and when the iPhone was last heard from, `mac_controller.dart` asks.
- A few small requests a minute in the local network while the app is shown, none otherwise.
- With an older app on the iPhone the wish waits for its next exchange, and the Mac shows it as not connected in between.

## Rejected alternatives

- **A push message**: wakes the app, but needs a server of ours and Apple's between the devices, against ADR-0009.
- **A connection that stays open**: faster by a second or two, but ADR-0017 decided against one, and a lost one is noticed late.
- **The Mac connects to the iPhone**: the iPhone would have to run a service, and iOS suspends that, too.

## For agents

- Keep both ways: a sync can be started on the iPhone and on the Mac, and the iPhone runs it.
- Ask the Mac only while the app is shown, and stop when it goes to the background.
- Never show paired as connected: connected is only an iPhone that was heard from just now.
- Leave the providers out of a sync the Mac asked for.

## Sources

- Decision basis: Axel's request of 2026-12-29: a sync has to be startable from the desktop app, and the Mac must not show an iPhone as connected that isn't
- Extends [ADR-0009](0009-local-network-connection.md) and [ADR-0017](0017-sync-progress-and-result.md)

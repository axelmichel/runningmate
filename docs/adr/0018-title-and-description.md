---
id: ADR-0018
title: Title and description of an activity in both directions
status: proposed
date: 2026-12-28
supersedes:
superseded-by:
scope: ["app/src-tauri/src/db/captions.rs", "mobile/lib/mac/captions.dart", "mobile/lib/screens/caption_sheet.dart"]
enforced-by: []
revisit-when:
---

# Title and description of an activity in both directions

## Context

On the Mac every activity has a title and can have a comment. The iPhone had neither, and the sync carries only the
recording, as TCX with one time of change for all of it. A title in there would make the later title win over a later
recording, or the other way round.

## Decision

**Title and comment go apart from the recording**, as the choice of gear does, each with the time the user last changed it
in Unix seconds. The clock rules of ADR-0015 count: a change is at least one second later than the one before. The iPhone
calls the comment description.

| Request | Answer |
|---|---|
| `GET /v1/captions` | `{captions: [{source, id, title, comment}]}`: every activity of which one was ever changed |
| `PUT /v1/captions/{source}/{id}` with `{title, comment}` | `204`, also if the Mac keeps its own; `404` without this activity |

`title` and `comment` are `{value, changed}`, or `null` for one that was never changed or, in the second request, is not to
change. `value` is `null` for one that was cleared; only spaces count as that. There is no limit to the length. The iPhone
asks after the activities were exchanged, compares and decides, and the Mac checks again.

| Case, for title and comment each on its own | Then |
|---|---|
| changed on one side only | the other gets it |
| changed on both, at another time | both have the later one |
| changed on both, at the same time | both have that of the Mac |
| title changed on one, comment on the other | both changes stay |
| cleared | a change like any other |
| title cleared on the iPhone | the iPhone names the activity by its sport; the Mac makes up a title as on import, as it always has one, and hands over `null` |
| title made up by the Mac on import | no change by the user, so it isn't handed over |
| the Mac doesn't have the activity, or it waits there for its route | what was said waits on the iPhone, without an error |
| activity deleted | both go with it |
| another version takes the place of the activity on the iPhone | both go along, of two the later one |
| the app on the Mac is too old | it answers `404`: skipped without an error, and sent after its update |
| the iPhone app is too old | it never asks; the Mac syncs as before |

**Progress.** The step counts as `activities` in what the iPhone tells by [ADR-0017](0017-sync-progress-and-result.md): a Mac
from before this would refuse another name.

## Consequences

- Migration 78 adds `title_changed`, `title_cleared` and `comment_changed` to `activities`. Saving the edit page sets them.
  There is no trigger: import and repairs write titles, too, which are none of the user.
- Comments from before count as changed at 0. So do titles, unless they are one that an import makes up in any language, or
  that migration 13 made of sport and day. `edited` doesn't count for this, as earlier versions never set it.
- Taking over a title or comment leaves `changed_at` as it is, so the recording isn't fetched again for it. One edited on the
  Mac still changes it, as before.
- `db/captions.rs` has the rules of the Mac, `mobile/lib/mac/captions.dart` those of the iPhone.
- Changes made on both between two syncs are compared by the clocks of both devices.

## Rejected alternatives

- **In the TCX (`Notes`)**: one time for recording, title and comment, so one of them would undo the other.
- **More fields in the list of activities**: it only has what changed since the last sync, so what waits would need a mark of
  its own.
- **An empty title on the Mac**: its edit page needs one, and would refuse every other change until one is typed.

## For agents

- Sync title and comment through `/v1/captions`, each with its own time of change, never with the recording.
- Set `title_changed` and `comment_changed` only for a change by the user, not on import or repair. No trigger for them.
- Leave `changed_at` as it is when a title or comment is taken over.
- Change `db/captions.rs` and `mobile/lib/mac/captions.dart` together.

## Sources

- Decision basis: Axel's request of 2026-12-28
- Extends [ADR-0015](0015-sync-in-both-directions.md) and [ADR-0009](0009-local-network-connection.md), and replaces there that a title or comment edited on the Mac isn't transferred
- Extended by [ADR-0022](0022-effect-score-correction.md): the corrected effect score

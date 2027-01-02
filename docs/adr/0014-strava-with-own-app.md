---
id: ADR-0014
title: Strava with an app of the user's own, only for export
status: proposed
date: 2026-12-25
supersedes:
superseded-by:
scope: ["mobile/lib/providers/strava/**", "mobile/lib/screens/key_sheet.dart", "mobile/lib/providers.dart"]
enforced-by: []
revisit-when:
---

# Strava with an app of the user's own, only for export

## Context

Strava has an official interface, but trades a login for a token only with the secret of a registered app. A secret in
the app we ship is none, and the server that would keep it ([ADR-0013](0013-login-server.md)) is not built until others
use Strava. What may be done with activities that come from Strava, such as passing them on to another provider or to
the AI summary, is not settled: the plan found contradicting statements.

## Decision

**Own app.** The user registers an app at Strava, with `localhost` as its callback domain, and enters its client ID and
secret once on the iPhone. Which providers need that is said in `mobile/lib/providers.dart`, not in the screens.

- Both are in the keychain of the iPhone, marked so that they stay on this device. The secret is never shown again.
- They stay after signing out, so that they are entered only once, and can be removed then. The credentials of the login
  contain them, so they cannot be removed while Strava is connected.
- If Strava refuses them, the app says so at Strava and asks for them again with the next login.

**Login.** Strava's page opens in `ASWebAuthenticationSession`, the browser sheet of iOS, and leads back to
`runningmate://localhost`. The app cannot look into it, and its cookies are gone when it closes. A random value makes
sure that the answer belongs to this login. The app asks for two permissions: to upload, and to see what is there. The user can
untick them at Strava; then nothing is connected and the app says why.

**Tokens.** A token for the requests lasts six hours. The one to renew it can be replaced by Strava every time, and the
one before no longer counts then. So the new one is stored before anything else is asked. Signing out takes the
permission back at Strava.

**Export only.** The app lists the activities at Strava to find what is there already, and keeps nothing of them but the
ID. The switch for the import is there as designed, but off, and cannot be turned on yet.

**Uploads** are read by Strava after they arrived. The app asks four times within 18 seconds what became of one. If that is
still open it counts as not transferred, and the next exchange finds it at Strava or uploads it again, which Strava
recognises as a duplicate.

## Consequences

- Each user needs an own app at Strava, and Strava wants a subscription for that. This is for testing, not for everyone.
- Strava limits the requests per quarter of an hour and per day. Beyond that it counts as not reached, and the rest
  follows with the next exchange.
- **Not tried with a real account.** The tests answer as Strava's documentation says. Whether Strava accepts the address
  that leads back to the app has to be tried on an iPhone.
- With the login server only the source of the key changes.

## Rejected alternatives

- **The web view used for Garmin** ([ADR-0012](0012-garmin-login-on-garmins-page.md)): only needed where a provider does
  not lead back to the app, and signing in with Google does not work in it.
- **Import, too**: see above. The interface has it, so it can be added in the class for Strava.

## For agents

- Leave the import from Strava off; of the activities listed there keep only the ID.
- Ask for the user's own client ID and secret, keep both only in the keychain and never show the secret again.
- Store a renewed token before the next request, as the one before may no longer count.
- Say in `mobile/lib/providers.dart` that a provider needs an own app, not in the screens.

## Sources

- Decision basis: plan phase 5b, step 1

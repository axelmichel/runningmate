---
id: ADR-0013
title: A small login server for providers with a secret
status: proposed
date: 2026-12-25
supersedes:
superseded-by:
scope: ["mobile/lib/providers/provider_service.dart", "mobile/lib/providers/strava/**"]
enforced-by: []
revisit-when:
---

# A small login server for providers with a secret

## Context

RunningMate has no server. Some providers, Strava first, only trade a login for a token if the app proves itself with a
secret. A secret in an app that others install is none: anyone can read it there, and Strava forbids it.

## Decision

There may be one server, and it does one thing: it adds the secret of the app to the login.

1. The app opens the page of the provider. The user signs in there.
2. The app sends the one-time code to the server, which adds the secret and trades it at the provider.
3. The server hands the tokens on to the app. The app renews them the same way.

- It stores nothing: no tokens, no accounts, no logs with contents. It never sees a password or an activity.
- Activities always go directly between iPhone and provider.
- It is only built when someone else is to use a provider that needs it. For one person with an own key of the provider
  the key is entered on the device.
- Each provider is one entry (address and secret), so that others can follow.
- If it is down, nobody can sign in anew or renew a token. Everything else works.

Everything else in ADR-0003 stays as it is. Garmin does not need the server
([ADR-0012](0012-garmin-login-on-garmins-page.md)), and nothing of it is built yet.

## Consequences

- Someone has to run it, pay for it and keep the secrets.
- Where it runs, and a limit for requests, have to be decided when it is built.

## Rejected alternatives

- **The secret in the app**: see above.
- **Everyone registers an own app at the provider**: works for one person, not for others.
- **A server that also gets the activities**: it would have the health and location data of everyone.

## Open

ADR-0003 is on the branch `fix/ai-coach`, which wasn't available when this was written. It is only known here from the
plan, so the wording has to be compared with it.

## For agents

- Build no login server unless Axel asks for it. Nothing of it exists yet.
- If it is built: it only adds the app's secret to the login, stores nothing and logs no contents.
- Never send activities, health data or passwords through it.

## Sources

- Amends: ADR-0003
- Decision basis: plan phase 5, step 2, and phase 5b, step 3

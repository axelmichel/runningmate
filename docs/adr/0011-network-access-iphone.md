---
id: ADR-0011
title: What the iPhone app may use the network for
status: proposed
date: 2026-12-25
supersedes:
superseded-by:
scope: ["mobile/lib/**/*.dart", "mobile/ios/Runner/Info.plist"]
enforced-by: []
revisit-when:
---

# What the iPhone app may use the network for

## Context

The app has health and location data. So far it only reached the paired Mac in the local network
([ADR-0009](0009-local-network-connection.md)) and, if allowed, the map. Providers are reached over the internet.

## Decision

The app only connects to these, and to each only after the user asked for it:

| Whom | When | What is sent |
|---|---|---|
| The paired Mac | after pairing | activities, details |
| OpenFreeMap | after the map was allowed | numbers of map tiles |
| A provider | after signing in there | the login, with the key of the user's own app if the provider needs one; requests for activities; activities only if export is on |

- The app talks to a provider directly. There is no server of ours in between, no analytics and no crash reports.
- Over the internet only HTTPS, with the usual check of the certificate and no exception to it.
- Requests to a provider follow no redirects, so that a token never goes to another address.
- Credentials are only in the keychain of the iPhone, marked so that they stay on this device. They are not in the
  database, in logs or in error messages, and signing out deletes them. Only the key of the user's own app at a provider
  stays until the user removes it ([ADR-0014](0014-strava-with-own-app.md)).
- An error message names the step and the status, never the content of an answer.
- Every request has a time limit. Without the network everything that is stored keeps working.

## Consequences

- Garmin needs one more address: the key of Garmin's app is loaded from the storage of the library garth, as the desktop
  app does. Nothing of the user is sent there.
- A new provider or service has to be added to this table.
- The privacy details in App Store Connect have to be checked before the app leaves TestFlight.

## Rejected alternatives

- **A server that talks to the providers**: it would see the activities and credentials of everyone.

## For agents

- Connect only to the paired Mac, OpenFreeMap and the providers the user signed in to. Another address needs a new line in the table of this ADR first.
- Use HTTPS with the usual check of the certificate, follow no redirects at providers, and give every request a time limit.
- Keep credentials only in the keychain. An error names the step and the status, never the content of an answer.
- Add no analytics, no crash reports and no server of our own in between.

## Sources

- Decision basis: plan phase 5, step 2

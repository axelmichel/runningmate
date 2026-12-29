---
id: ADR-0012
title: Garmin login on Garmin's own page
status: proposed
date: 2026-12-25
supersedes:
superseded-by:
scope: ["mobile/lib/providers/garmin/**", "mobile/lib/providers/sign_in_page.dart", "mobile/ios/Runner/SignInPage.swift"]
enforced-by: []
revisit-when:
---

# Garmin login on Garmin's own page

## Context

The desktop app asks for the Garmin password itself and fills in Garmin's login form (`garmin/client.rs`). Then the app
sees the password, has to know every step of the form, and breaks with each change of it, such as a check whether a
person is there. Garmin has an official interface, but only for companies.

## Decision

The iPhone app opens Garmin's login page in a web view (`SignInPage.swift`). The user signs in there, with a second
factor or whatever else Garmin asks. The login ends with an address that has a one-time ticket. The desktop app finds
it in the text of a page with the title "Success"; whether that page also goes there by itself is not known. So the app
takes the ticket from either: from the address as soon as the page goes there, without loading it, or from the text of
the page "Success". Then it closes the page.

From then on it goes on as the desktop app: the ticket is traded for an OAuth1 token, valid for about a year, and that
for a token of some hours. Only the first one is stored, in the keychain ([ADR-0011](0011-network-access-iphone.md)).

- The app reads nothing that is entered and shows whose page it is. It only looks into the page "Success", which comes
  after the login and has no fields.
- Garmin's form comes without styling, so the app adds a style sheet to the pages of `sso.garmin.com`
  (`garmin_page.dart`). It hides nothing and changes nothing of the form; if Garmin's page changes, it stays usable.
- The web view keeps nothing: cookies are gone when it closes, so another account can be used the next time.
- If the login ends without a ticket (at that address, on the page "Success" or at Garmin Connect), or a later step
  answers differently, Garmin is **unavailable**: the app says so with the step, at Garmin only. Everything else goes
  on.

## Consequences

- This is still not official. Garmin can change the page, the trade of the ticket or the key of its app at any time.
- **Not tried with a real account.** Garmin is reported to have changed its login in March 2026, after which the library
  garth no longer worked. Whether this way still gets a ticket and may trade it has to be tried on an iPhone. What fails
  then is on the screen of Garmin, with one exception: if the login ends on a page the app does not know, that page
  just stays, and the user can only close it.
- After about a year, or when the password is changed, the user has to sign in again; the settings stay.

## Rejected alternatives

- **The password in the app**, as in ADR-0006: see above.
- **`ASWebAuthenticationSession`**: safer, as the app cannot look into the page at all. But it only returns to an address
  of the app, and Garmin does not redirect to one.
- **Garmin's official interface**: needs an agreement with Garmin and a server of our own.

## Open

ADR-0006 is on the branch `fix/ai-coach`, which wasn't available when this was written. Its status has to be changed there.

## For agents

- Let the user sign in on Garmin's own page. Never read or store what is entered there.
- Take only the one-time ticket, from the address or from the page "Success". Store only the OAuth1 token, in the keychain.
- Change only the style of Garmin's pages, never the form.
- If a step answers differently, report Garmin as unavailable with that step; everything else goes on.

## Sources

- Supersedes: ADR-0006, as soon as the desktop app does the same; until then only for the iPhone
- Decision basis: plan phase 5, steps 2 and 4

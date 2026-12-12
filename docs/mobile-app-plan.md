# Member Mobile App — Plan

Status: draft, 2026-12-12. Owner: Joe.

## 1. What we are building

One shared app for members of every institution on the platform, in the App Store and Google Play, built in **Flutter**. A member picks their institution once; from then on the app is branded as that institution (name, logo, colours from `public/institution/theme`) and works against that institution's own API address.

Decisions already made:

| Decision | Choice |
|---|---|
| One app or one per institution | One shared app |
| Technology | Flutter, new codebase, best-practice structure |
| How the app talks to the API | `https://{slug}.{PlatformBaseDomain}/api/v1`. The API already resolves the institution from the address, so the `X-Institution-Slug` header stays Development-only. |
| Prerequisite | Tokens must be tied to their institution. Fixed in `fix/tie-tokens-to-institution` (TokenTenantGuard). Deploy before the app ships. |

The web member portal stays and keeps evolving. Every feature exists in two front ends from now on, so the plan below is built to keep the two from drifting (section 6).

## 2. Decisions

These need an answer before or during phase 0.

### 2.1 Signing up when no link was used

Someone who installs the app from the store without an institution's link has no institution yet (Apple's reviewer will do exactly this). Options:

| Option | Experience | Trade-off |
|---|---|---|
| **A. Opt-in search** (recommended) | "Find your institution": type a name, only institutions that chose to be listed appear | Shows the platform serves several institutions; private institutions stay hidden |
| B. Portal address or join code | "Enter your institution's portal address (e.g. umat.yourdomain.com) or join code" | Reveals nothing, but many people won't know it |
| C. Link only | "Ask your institution for its sign-up link" | Most private, a dead end for anyone who found the app themselves |

Recommendation: **A with B on the same screen.** Inside the app, once an institution is chosen, everything is branded as that institution only, so the portal spec's "no hint of other institutions" still holds within the experience. Not yet decided.

### 2.2 Accounts, sign-in, reset and sign-up (agreed)

**Accounts stay per institution.** One email can have separate accounts, with separate passwords, in several institutions. The app never merges them: a session is always for one account at one institution, and the app keeps one session per institution.

**Sign-in with no saved institution (email first):**

1. Member enters their email; the platform sends a 6-digit code. The screen looks the same whether or not an account exists.
2. Member enters the code. Only now does the server list the accounts for that email: Active ones, and Pending ones (which open the "waiting for approval" screen). Banned, deleted and suspended-institution accounts never appear.
3. One account: go straight in. Several: the member picks one (shown by institution name and logo, never by slug).
4. The server returns a short-lived one-time sign-in code for the chosen account; the app redeems it at `{slug}.{domain}/api/v1/auth/switch/exchange` (existing endpoint) and gets a token for that account only.

Google and Apple sign-in follow the same path: the Google or Apple token proves the email in place of the code.

**Password sign-in** is offered once the institution is known (saved from last time, chosen in step 3, or from a link). The API checks the password against that institution's account only, as the web does.

**Forgotten password** needs no separate flow: email-first sign-in proves ownership of the email, then the app offers "Set a new password for {institution}", which changes only that account. The existing per-institution forgot-password flow stays for when the institution is already known.

**Sign-up:**

- Institution sign-up links (`/register?ref=&community=&src=&ob=`) open the app through universal links on that institution's branded sign-up screen, passing the same values.
- Without a link: see 2.1.
- Steps match the web: details (or Continue with Google/Apple), alumni details (graduation year, department, programme, student ID when `RequireStudentId`, the institution's and community's own questions), password and terms, email code (`auth/verify-otp`), then the pending-approval screen with the optional "pay dues now". Partner onboarding links (`ob`) approve immediately.
- New in the app: a push notification when staff approve the member.

**Safeguards:** codes expire in about 10 minutes, limited attempts, rate limits on sending; the account list is returned only after the code is verified; one-time sign-in codes are single-use and short-lived; tokens are tied to their institution (TokenTenantGuard).

### 2.3 Scope of the first store release

Recommendation in section 5: a focused v1 (sign-in, dashboard, pay, events, news, directory, notifications, profile), then the rest in follow-up releases.

### 2.4 Store name and listing

The app is listed under the platform brand ("AlumUnion"?) since it serves every institution. Needs a name, icon, screenshots, privacy policy URL (`/privacy` exists) and support URL.

### 2.5 Payments and App Store rules

Dues, contributions, fundraisers, event tickets, store orders and services all go through Paystack. Physical goods and event tickets are fine outside Apple's in-app purchase. Dues and donations need a check against Apple's rules (3.1.1 / 3.2.1). Plan: open Paystack in an in-app browser (SFSafariViewController / Custom Tabs), which is the usual accepted pattern, and confirm at first review.

## 3. Architecture

### 3.1 Repository layout

```
mobile/                       # new, next to backend/ and frontend/
  lib/
    app/                      # app shell, router, theme, flavors, DI wiring
    core/
      api/                    # Dio client, interceptors, generated API client
      auth/                   # token storage, refresh, session state
      tenant/                 # selected institution, base URL, theme
      push/                   # FCM/APNs registration, notification routing
      widgets/                # shared UI building blocks
      utils/
    features/
      <feature>/
        data/                 # repositories (wrap the generated client)
        domain/               # models used by the UI, pure Dart
        presentation/         # screens, widgets, controllers
  test/                       # mirrors lib/
  integration_test/
```

One folder per feature (events, news, directory, contributions, …), each with the same three layers. Features never import each other's `data/`; shared things go in `core/`.

### 3.2 Libraries

| Concern | Choice | Why |
|---|---|---|
| State | Riverpod (with code generation) | Testable, no BuildContext plumbing, good async support |
| Navigation and deep links | go_router | Declarative routes, handles universal links and redirects (signed out, feature off) |
| HTTP | Dio | Interceptors for base URL, auth header, refresh, "feature disabled" 403 |
| API types | Generated from the member API's Swagger (`openapi-generator`, dart-dio) | Request/response types cannot drift from the backend |
| Models | freezed + json_serializable | Immutable models, unions for UI state |
| Secure storage | flutter_secure_storage | Tokens in Keychain / Keystore |
| Push | firebase_messaging (FCM for Android, APNs through FCM for iOS) | One sender on the backend |
| Payments | flutter_custom_tabs / in-app browser plus universal-link return | Paystack hosted page |
| Images | cached_network_image | |
| Maps | flutter_map (OpenStreetMap, same as Leaflet on web) | |
| Rich text | flutter_html for display; editing stays web-only in v1 | Tiptap content is HTML |
| Crash reporting | Sentry or Firebase Crashlytics | |
| Lint | very_good_analysis | Strict and consistent |

### 3.3 Institution context

- `TenantStore` holds the selected institution (slug, base URL, theme) in secure storage.
- On launch: no institution, so the welcome screen runs (email-first sign-in or sign-up, section 2.2). With one, fetch `public/institution/theme` (cached), then build the app theme from its colours and logo.
- The Dio base URL comes from the store, never from a constant.
- Switching community clears tokens and caches for the old institution, then uses the existing `auth/switch` plus `auth/switch/exchange` flow.
- Features the institution has switched off are hidden from navigation. On a 403 "feature is not enabled" the app refreshes the feature list, as the web portal does.

### 3.4 Auth

- Email first (section 2.2): platform-level code sign-in, then `auth/switch/exchange` on the chosen institution. Sessions stored per institution.
- Email and password, once the institution is known: `auth/login`, tokens into secure storage, `auth/refreshtoken` on 401 with a single in-flight refresh (same queue pattern as `api-client.ts`).
- Google: native sign-in (`google_sign_in`) requesting an ID token for the existing web client ID. With no institution yet, the token goes to the platform-level account lookup (B2); with one, to that institution's `auth/google` / `auth/google-register`. Add the app client IDs to `GoogleTokenVerifier` if the audience differs.
- Sign in with Apple: required by Apple when Google sign-in is offered. New backend endpoint.
- Biometric unlock (local_auth) as an app lock, not a separate login.
- Account deletion in the app (Apple requires it): the existing account-deletion endpoint.

### 3.5 Builds and environments

Three flavors: `dev` (localhost / `*.localhost`), `staging`, `prod`, each with its own bundle ID suffix, base domain and Firebase project. Config via `--dart-define-from-file`.

## 4. Backend work

| # | Work | Size |
|---|---|---|
| B1 | Deploy the token/institution fix (TokenTenantGuard) | Done, needs deploy |
| B2 | Platform-level account lookup (section 2.2): `app/sign-in/code` sends a code; `app/sign-in/verify` takes the code or a Google/Apple token and returns the email's eligible accounts, each with a one-time sign-in code redeemable at `auth/switch/exchange`. Not tied to an institution address; rate-limited. | M |
| B3 | Push: `DeviceTokens` table, register/unregister endpoints, FCM sender beside web push in the notification pipeline | M |
| B4 | Sign in with Apple (verify Apple identity token, link by email like Google) | M |
| B5 | Allowed list for payment `CallbackUrl` (portal domains plus the app's universal-link domain); currently any URL is accepted | S |
| B6 | Universal links / App Links: serve `apple-app-site-association` and `assetlinks.json` on the platform domain and subdomains (nginx) | S |
| B7 | Publish the member API's OpenAPI spec as a build artifact so the app can generate its client in CI | S |
| B8 | Google sign-in audience for app client IDs, only if needed (3.4) | S |
| B9 | Opt-in institution search for sign-ups without a link, plus the "Let new members find us in the app" setting (only if 2.1 A is chosen) | S |

Business rules stay on the server. The app never re-implements visibility, fee hiding or eligibility; it shows what the API returns.

## 5. Phases

Estimates assume Claude writes most of the code and Joe reviews and tests on real devices. They are rough.

### Phase 0 — Foundation (about 1 week)

- `mobile/` project, flavors, lint, CI (analyze, test, build both platforms).
- Generated API client, Dio interceptors, secure token storage, error and loading conventions.
- Theme built from the institution's colours, core widgets, navigation shell (bottom bar: Home, Pay, Events, Directory, More, matching the web's mobile nav).
- Welcome screen, email-first sign-in (2.2) with B2, password sign-in, refresh, logout, switch community.

### Phase 1 — First store release (about 3–4 weeks including review)

| Area | Web pages covered |
|---|---|
| Auth | login, register (multi-step), forgot/reset password, Google, Apple |
| Home | dashboard |
| Pay | contributions, contribution detail, activate membership, payment return |
| Events | events list and detail, RSVP, paid tickets, ticket status |
| News | news list and detail |
| Directory | directory search, member profile |
| Notifications | list, push, tap opens the right screen |
| Profile and settings | profile view/edit, settings, notification preferences, delete account |
| Certificate | membership certificate view and share (native share sheet) |

Plus backend B1–B8. Ship to TestFlight and internal Play testing first, then the stores.

### Phase 2 — Community (about 3–4 weeks)

forum, communities, connections and introductions (live stream), jobs, mentorship, polls, resources, albums, spotlights, leaderboard, referrals, calendar.

### Phase 3 — Commerce and the rest (about 2–3 weeks)

store (cart, orders), services and requests, business directory (including "mine"), alumni map, fundraiser and give pages, group leader management (`manage`).

### Not planned for the app

Marketing pages, site preview, website builder, `why-not-whatsapp`, `founding20`, institution agreement. These stay web-only. Pages that link out (terms, privacy) open in the browser.

## 6. Keeping web and app in step

- API first: a new feature starts with its endpoints and Swagger types. Both front ends consume the same contract.
- Each new web feature gets a matching mobile task when it is planned, not after it ships.
- Behind a switch: the app hides any feature it doesn't support yet, so a web-only feature never shows a broken screen.
- Minimum supported app version: an endpoint (or theme field) the app checks on launch, so a breaking API change can ask users to update.
- Contract tests in backend CI: the generated Dart client must still compile against the current spec.

## 7. Testing

- Unit tests for repositories and controllers (Riverpod overrides with fake repositories).
- Widget tests for each screen's loading, empty, error and content states.
- Integration tests (`integration_test`) for sign in, pay a due (Paystack test mode), RSVP and switch community, run against local APIs with throwaway test members.
- Manual passes on a small iPhone, a large iPhone and a low-end Android device each release.
- iOS simulator via this session's simulator tools; Android emulator for Play builds.

## 8. Release

- Apple Developer account and Google Play console under the platform's business (needs D-U-N-S for an organisation account).
- Fastlane for signing and uploads, triggered from CI on tags.
- Staged rollout on Play; phased release on the App Store.
- Store review notes must include a demo institution and test member login.

## 9. Risks

| Risk | Mitigation |
|---|---|
| Web and app drift apart | Section 6 rules, generated client, feature switches |
| Apple rejects over dues/donations | In-app browser for Paystack, clear review notes, fall back to opening the system browser |
| Apple rejects as "just a website" | It's native Flutter, with push, biometrics and offline screens |
| Token or data leak across institutions | B1 deployed first; tokens per institution, cleared on switch |
| Push differences between iOS and Android | FCM for both, tested on real devices |
| Rich content from the web editor renders badly | flutter_html with a tested subset; fall back to opening the web page |
| Store accounts take time (D-U-N-S, verification) | Start them in phase 0 |

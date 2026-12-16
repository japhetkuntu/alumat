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

### 3.6 Turning push on

The app takes its Firebase settings from `env/<flavor>.json`, like the rest of its configuration. A build without them works as normal, just without push. Add these keys, using the values from the two config files the Firebase console gives for app ID `com.alumunion.app`:

| Key | `google-services.json` (Android) | `GoogleService-Info.plist` (iPhone) |
|---|---|---|
| `FIREBASE_PROJECT_ID` | `project_info.project_id` | `PROJECT_ID` |
| `FIREBASE_SENDER_ID` | `project_info.project_number` | `GCM_SENDER_ID` |
| `FIREBASE_ANDROID_APP_ID` | `client[].client_info.mobilesdk_app_id` | |
| `FIREBASE_ANDROID_API_KEY` | `client[].api_key[].current_key` | |
| `FIREBASE_IOS_APP_ID` | | `GOOGLE_APP_ID` |
| `FIREBASE_IOS_API_KEY` | | `API_KEY` |

iPhone also needs an APNs key uploaded to the Firebase project, and the Push Notifications capability on the app ID (the entitlement is in `ios/Runner/Runner.entitlements`). The worker needs the service-account key in `FcmConfig__ServiceAccountJson`, a different one per environment; it never goes in this repository.

## 4. Backend work

| # | Work | Size |
|---|---|---|
| B1 | Deploy the token/institution fix (TokenTenantGuard) | Done, needs deploy |
| B2 | Platform-level account lookup (section 2.2): `app/sign-in/code` sends a code; `app/sign-in/verify` takes the code or a Google/Apple token and returns the email's eligible accounts, each with a one-time sign-in code redeemable at `auth/switch/exchange`. Not tied to an institution address; rate-limited. | M |
| B3 | Push: `DeviceTokens` table, register/unregister endpoints (`POST`/`DELETE devicetokens`), FCM sender beside web push in the notification pipeline. Built; it sends nothing until `FcmConfig__ServiceAccountJson` is set on the worker. | M |
| B4 | Sign in with Apple (verify Apple identity token, link by email like Google) | M |
| B5 | Allowed list for payment `CallbackUrl` (portal domains plus the app's universal-link domain); currently any URL is accepted | S |
| B6 | Universal links / App Links: serve `apple-app-site-association` and `assetlinks.json` on the platform domain and subdomains (nginx) | S |
| B7 | Publish the member API's OpenAPI spec as a build artifact so the app can generate its client in CI. Done: `.github/workflows/api-contract.yml` exports it (`--export-openapi`), keeps it as the `member-api-openapi` artifact, and fails when an app call is not in it (`mobile/tool/api_contract.dart`). The app's calls are hand-written, so this check stands in for a generated client. | S |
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

Built so far:

- **Forum.** Thread list with search, category and sort filters; thread page with replies, "helpful" marks and the most helpful reply; reply box; new thread; report a thread. Forum notifications open the thread in the app.
- **Blocking.** One block list per community (`api/v1/blocks`, on the `MemberBlock` table introductions already used). A block works both ways: neither member sees the other's forum threads, replies or home feed activity, and a link to a hidden thread returns 404. Members block from a thread's or a reply's menu and unblock in Settings → Blocked members. This covers the "block" half of Apple's guideline 1.2.
  Reporting: a whole thread or a single reply (`ForumPost` report type). For a reply, the server writes what admins see (author, thread, text), so the app can't word it. In the institution portal, Flagged content has "Remove reply": it hides the reply, lowers the thread's reply count and marks the report as action taken. The post that starts a thread can only go with the thread.

- **Jobs.** Board with search (title, company or place) and type filter; job page with location, posted and closing dates, description and an Apply button that opens the link in the browser (closed jobs and jobs without a link say so instead); report a job; "Suggest an opportunity" form, held for admin review as on the web. Job notifications open the job in the app. The report sheet now lives in `features/reports` and is shared by the forum and jobs.

- **Groups (communities).** In More as "Groups". List with your groups first, a kind filter (Chapter, Committee…) when there is more than one kind, and search once there are more than five. Join from the list or the group page; the app says whether you are in or waiting, and a waiting request can be cancelled. Members see the group's upcoming events, its discussion (with "Start one", which posts a thread only the group sees) and its members; non-leaders can leave from the "…" menu. Leaders also approve or decline join requests and can remove members (never other leaders). Not in the app yet: the leader's invite code and growth figures, which stay on the web.
- **Introductions (Connections).** The middle tab of the bottom bar, "Connections" (as on the web), with a count of unread chats and requests waiting; Directory moved from the bar into More to make room. Chats tab: open conversations with the latest message, an unread mark, search once there are eight or more, and a folded "Ended and blocked" list. Requests tab: requests waiting for you and the ones you sent. A request opens to the note with Accept and Decline (accepting a "pick it back up" request reopens the old chat). A chat polls every 5 seconds while it is open, shows sent messages at once, says "Seen", offers starter lines in a new chat, and loads older messages on scroll. The menu has withdraw, end, resume, report (to the conversation's own report endpoint), block and unblock. Member profiles in the directory carry the matching button: ask (with a note of 10–300 characters and starter lines), request sent with withdraw, reply, open the chat, resume or unblock. Notification links to `/connections` open in the app. Not in the app yet: live updates over the web's stream (the app polls instead) and the "N new messages" jump button.
- **Mentorship.** In More when the institution has it. Three tabs. Mentors: approved mentors with a free place, searchable by name or area, each with photo, area, places left and bio; "Ask … to mentor you" opens a sheet for what you want help with and an optional note; mentors you already asked show "Request sent" or "Your mentor", and your own profile is left out. My requests: each request with its status (Waiting, Accepted, Declined), and once accepted, the mentor's phone and LinkedIn. Mentoring: an invitation to become a mentor (area, about you, most mentees 1–10, optional LinkedIn and phone, reviewed by an administrator), the profile's status (In review, Live, Not approved with resubmit), and once live, requests to you with Accept and Decline; the tab counts requests waiting. Notification links to `/mentorship` open in the app. Backend: the member's requests now carry `mentorProfilePictureUrl`, so a mentor who is full still shows a photo.
- **Polls.** In More as "Polls and elections" when the institution has it. The list groups polls into Your vote is needed, Open for voting, Opens soon and Finished, with the time left, the audience and the number of positions. A poll opens with what the member needs to know (secret ballot, how many positions, abstain allowed, vote is final), then one position at a time: aspirant cards with photo, short bio (Read more for long ones) and "Choose …"; a position with one aspirant is Yes or No; Abstain is always offered and counts as an answer. Next stays off until the position is answered. A last step shows every answer with Change, and a confirm box before Submit my vote. After voting: a receipt that says the choice is not stored against the member. Results, live or after close as the poll allows, show turnout, a bar per aspirant with percent and votes, the leader, the Yes/No verdict and how many abstained. Scheduled polls show the aspirants ahead of time. If the ballot changed or the member already voted elsewhere, the poll reloads. Notification links to `/polls/{id}` open in the app.
- **Resources.** In More when the institution has it. A library of guides, files, talks and links: search, category chips (Career, Professional, Scholarship, Technical, General, Other), and for each item its picture (or an icon for its kind), category, group if it belongs to one, a line about it, its kind, when it was added and how often it has been used (downloads for files, views for links and videos). An item shows its facts, the site it opens on, and a group item says only that group's members see it. One button at the bottom opens it in the app in the right words for its kind (Open PDF, Watch video, Open link, Open file) and counts the open like the web. Notification links to `/resources/{id}` open in the app. Backend: opening one by id and counting an open now follow the list's rule, so a group's resource is 404 to anyone who is not an approved member of that group.
- **Links stay in the app.** Every link opens in the app, in a viewer that suits it (`lib/core/viewer/`). Web pages get a progress bar, back and forward, reload, share, swipe-back, and the phone's back button going back a page first. PDFs page through with a page count. Pictures zoom, and swipe down to close. YouTube and Vimeo play in place and fill the screen sideways. These links all use it: resources, rich text, job Apply, event map, LinkedIn on member and mentor pages, terms and privacy, and notifications that open a web page. Long-press previews are off, so Safari can't take over from inside a page. Only calls, emails and payment-app links go to the phone's own apps, because nothing in the app can do those. On Android, Office files get a "Save or send" screen, because the system has no viewer for them.
- **Photo albums.** In More when the institution has it. A search box and two covers to a row, each with its title and photo count; covers stay square whatever the title's length or the member's text size. An album shows who it is for (a group's members, or year groups), its count, when it was added and its description, then its photos three to a row, loading 30 at a time as you scroll. A photo opens the gallery there, and the gallery keeps loading the rest of the album as you swipe. Notification links to `/albums/{id}` open in the app. Backend unchanged: list, by-id and photos already follow the same rule, so a group album is 404 to anyone not approved in that group, and a year-group album to other years.
- **Spotlights.** In More when the institution has it. Two tabs. **Stories** lists published spotlights newest month first. Each card shows the photo whole on a blurred copy of itself, so portraits are not cropped. It also shows who the story is about (overlapping faces and "A & B" or "A + N others" for a shared birthday), the class year, Featured, Birthday and month tags, the title and the start of the story. **Yours** lists the member's own submissions as Under review, Published or Not published. A story opens in full, paragraph by paragraph; its photo opens in the gallery. Only a published story by someone else can be reported. *Share your story* sends a title (up to 150 characters) and a story (at least 20) for review, then shows it under Yours. A spotlight on Home opens that story, and notification links to `/spotlights` open in the app. Backend fixes: by-id now returns 404 unless the story is published or the member's own (it used to return anyone's under-review or declined story); a report on a spotlight is accepted only when it is published; and submitting now checks the title and story on the server.
- **Leaderboard.** In More when the institution has it and uses graduation years (it ranks year groups, so a community without years has nothing to show). The member's own year comes first: its place ("9th of 20"), how many of its members paid this year's dues, what it has given and its event RSVPs. Below that, every year in the server's order: by the share of members who paid this year's dues, then by giving. The member's year is marked. Backend fixes: dues are counted once per paying member, and only active members count towards a year's dues, giving and RSVPs. Before, a departed member's payment could lift a year's rate, even above 100%. A year's total giving is now withheld until at least three of its members have given, because with one or two givers the total is their own giving, and amounts are only ever shown to the giver and staff. Ranking still uses the full total. The web leaderboard shows a dash for a withheld total, with a note explaining why.
- **Referrals.** In More when the institution has it. The member's link (the community's sign-up page with their code) to share or copy, their points and place, how many joined and how many went on to pay dues. An email invitation form, with the server's answer shown as it comes. Their invitations, each named by the person once they join and marked Invited, Joined or Paid dues. The top twenty referrers, with the member marked. Backend fixes: an invitation to an address that already belongs to a member gets the same answer as any other and is listed the same way, but no email is sent. It used to say "already a registered member", which let any member check whether an address belonged to the community. Invitations now need a valid address, can't go to the member's own address, and are capped at 20 a day so the institution's email can't be used to spam. The referral leaderboard and ranks count only active members, as the directory does, so no one suspended, removed or awaiting approval is named. The web page now shows the server's answer to an invitation instead of its own "Invitation sent!".
- **Calendar.** In More when the institution has it and has events or contributions on. Events, dues deadlines and fundraiser deadlines on one month grid, each source only when switched on. "Mine" holds events the member is going to and their dues; "Everything" adds every event and fundraiser. It opens on Mine when anything is theirs. Tapping a day lists what is on it. "Coming up" lists the next eight. Each entry is tagged Going, Paid, Due, Given or Past, and opens the event or campaign. Unpaid dues show as Due on their deadline, so there is no separate renewal banner. Backend fix: an event's detail, RSVP and ticket checkout now follow the same rule as the list. A community's event is only for its approved members, and an event for certain year groups is only for those years. Before, anyone with an event's id could open it, RSVP to another year's event and buy a ticket to it. Detail and RSVP checked neither rule; tickets checked only the community. An event the list would not show now answers "Event not found".
- **Several pictures and videos.** One full-screen gallery (`lib/core/viewer/gallery_screen.dart`) for albums, news, events and any linked picture: swipe sideways, pinch or double-tap to zoom, tap to hide the bars, swipe down to close, a "3 of 12" counter, the caption, and a strip of thumbnails to jump with. News posts lay out all their pictures (one wide; two side by side; one large and two small; four with "+N" for the rest) and list their videos after the text. Events open every picture from the header, banner first and each once, show the rest under Photos, and list their videos. Videos show YouTube's still with a play button and play in the app. Not yet in the app, so not yet handled: group news inside a group.

### Phase 3 — Commerce and the rest (about 2–3 weeks)

store (cart, orders), services and requests, business directory (including "mine"), alumni map, fundraiser and give pages, group leader management (`manage`).

Done so far:

- **Shop.** In More as "Shop" when the institution has the Store feature. The shop lists products with their photo and price: "From" the lowest price when options cost different amounts, the shop's own price label ("per night"), and Sold out. A product page has its photos (swipe, tap for the full-screen gallery), options as square buttons (an option with nothing in stock is struck through, and a choice that no longer leads to stock is cleared), stock left, the description, the details table, delivery and pickup, and the steps after an order. Quantity stops at the stock. The cart is kept on the phone for each community and reads names, prices and stock fresh from the shop. It flags an item the shop no longer sells or an option out of stock, and payment stays off until that is fixed. It asks the shop's questions for each item: text, long text, number, date, a choice from a list, and a file. A file can be a photo from the camera or library, or a document from Files (PDF, Word or a picture, up to 10 MB). A document shows by its name. Pay is blocked, with the question marked, until required ones are answered. Checkout uses the same in-app Paystack screen as dues and tickets. With photos, the cart goes as a form. A confirmed payment empties the cart and opens Your orders. Your orders shows each order with Not paid, Payment failed, the current step, Complete or Paid. An order shows each item's steps, the shop's notes (newest first), delivery details and what the member answered. Notification links to `/store`, `/store/{id}`, `/store/cart`, `/store/orders` and `/store/callback` open in the app.
  - Backend fix: stock is checked against the whole cart. Before, the same item on two lines could buy more than there was.
  - App fix: Paystack's page stalled on a blank screen saying "Couldn't open that on this phone". The checkout screen sent the page's own blank frames out of the app, so it now keeps them in. This was also broken for dues, fundraisers and tickets.
- **Services.** In More as "Services" when the institution has the Services feature. The list shows each service with its photo (or a document mark), price and a one-line summary. A service page has the description, the steps after sending it, and the institution's form: text, long text, number, date, a choice from a list, and a file (photo or document). Pay stays blocked, and the page scrolls to the question, until required ones are answered. The form goes to the server with each file named after its question, then on to the same in-app Paystack screen as everything else. A paid or unconfirmed request opens Your requests; a failed payment stays on the form with the answers kept. Your requests shows each request with Not paid, Payment failed or its current step. A request shows the steps (from the service's own list), the institution's notes newest first with any file they sent back, and what the member sent, labelled by the service's questions. An unpaid request has Check payment. Notification links to `/services`, `/services/{id}`, `/services/requests` and `/services/callback` open in the app.
  - Shared with the shop: the question form (`lib/core/forms/`) and the step list and update rows (`lib/core/widgets/stages.dart`).
  - No server change: a service's group only decides where the money goes, so every member sees every active service, as on the web.
- **Businesses.** In More as "Businesses" when the institution has the Business Directory feature. The directory lists live businesses with logo, place and a two-line summary, newest first, with search by name. A business page has its cover picture (tap for full screen), logo, who runs it, the place with a map link, what it does, and call, email, website and other-link buttons. Members can report a business. "List yours" / "Your business" opens the member's own listing: Waiting for review, Live, Hidden, Not approved (with what the reviewer said) or Taken down, each explained. The owner can start a listing, change it (a live one keeps showing as it is while the change waits for review, and the page says so), hide or show it, and withdraw one nobody has reviewed. The form takes name, place, description, phone, email, website, another link, a logo and a cover picture, and needs at least one of phone, email or website, as the server does. Notification links to `/business-directory`, `/business-directory/mine` and `/business-directory/{id}` open in the app.
  - Server fix: the directory list and a single business sent every owner's personal email address, the reviewer's notes and any edit still under review to all members. Members hide their email in the alumni directory unless they choose to show it, so this went around that choice. Other members now get the business, its own contact details and the owner's name only; the owner still sees everything under "mine". Two tests cover it.
- Fundraiser and event pages: the back button now sits on a light square over the cover picture, as on shop products, so it shows on any photo. A fundraiser's cover picture, and any picture in its description, opens full screen. A fundraiser's video now shows.
- **Alumni map.** In More as "Alumni map" when the institution has the Alumni Map feature. Members who chose to appear show as their photo on an OpenStreetMap map, grouped into numbered pins that split as you zoom in, with search and a list by place. A member adds themselves by moving the map under a pin (rounded to about 10 km), and can move or remove their pin. OpenStreetMap's public tiles are for development and light use: pick a tile provider before launch.
- **Fundraisers.** A share button (the public page where the fundraiser has one), "With thanks to" from the wall of support, and pledges where the fundraiser allows them: amount and date, with cancel. Notification links to fundraisers open in the app.
- **Group leaders.** A leader's own group page has "Lead this group": message everyone, create an event and post news, each shown only if their role has that privilege, plus inviting people. Fundraisers, jobs, resources and leading a year group stay on the web for now.
- **Group news.** A group's page lists its five latest posts for its members. Server fix: a news post opened by id now follows the list's rule, so a group's post is 404 to anyone not approved in that group, and an unpublished post is 404 to members.
- **App lock.** Settings → App lock, off by default, shown only when the phone has Face ID, a fingerprint or a passcode. It asks on launch and after 30 seconds away. The choice is per phone.

### Not planned for the app

Marketing pages, site preview, website builder, `why-not-whatsapp`, `founding20`, institution agreement. These stay web-only. Pages that link out (terms, privacy) open in the browser.

## 6. Keeping web and app in step

- API first: a new feature starts with its endpoints and Swagger types. Both front ends consume the same contract.
- Each new web feature gets a matching mobile task when it is planned, not after it ships.
- Behind a switch: the app hides any feature it doesn't support yet, so a web-only feature never shows a broken screen.
- Minimum supported app version: an endpoint (or theme field) the app checks on launch, so a breaking API change can ask users to update.
- Contract check in CI: every call the app makes must be in the member API's current spec (`api-contract.yml`).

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

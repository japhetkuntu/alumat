# AlumUnion app: store listing

A draft to paste into App Store Connect and Play Console. Change any wording you like.

## Fix before submitting

1. **Privacy policy.** Push notifications and crash reports are now covered in `/privacy`. Deploy the website so the live page shows them.
2. **Account deletion web page.** Written at `/delete-account`. Deploy the website, then give Play `https://alumunion.com/delete-account` as the deletion URL.
3. **A demo community in production** for Apple's and Google's reviewers, with a member account that signs in with a password (reviewers cannot read an emailed code). Put the login in the review notes below.
4. **iPad.** If the iPad build is left on, Apple also asks for iPad screenshots. For the first release, setting the app to iPhone only is simpler.
5. **Demo photos.** The screenshots contain stock photos of people used as demo members. Check you are happy with their licence for store marketing, or swap them for photos you own.

## Listing

| Field | Text |
|---|---|
| Name (30) | AlumUnion |
| Subtitle, App Store (30) | Your alumni community |
| Short description, Play (80) | Pay dues, go to events and find your classmates in your alumni community. |
| Promotional text, App Store (170) | Your alumni association in your pocket: pay your dues, see what's on, give to the causes you care about and get back in touch with the people you went to school with. |
| Keywords, App Store (100) | alumni,old students,school,university,dues,events,reunion,classmates,mentorship,association,ghana |
| Category | Social Networking (second: Education) |
| Support URL | https://alumunion.com |
| Privacy policy URL | https://alumunion.com/privacy |
| Support email | (your choice) |

### Full description (both stores)

```
AlumUnion is the app for members of alumni associations, old students' unions and other communities that run on AlumUnion.

Sign in with your email and your community opens in its own name and colours. What you see depends on what your community has switched on.

PAY AND GIVE
- Pay your annual dues in a minute
- Give to fundraisers and follow how they are going
- See your payments and your membership certificate

SEE WHAT'S ON
- Events near you and online, with RSVP and tickets
- News from your association and your groups
- A calendar with events and due dates in one place

FIND YOUR PEOPLE
- Search the member directory
- Ask to connect, then chat once they accept
- Join your chapter, your year or a committee
- See where classmates live on the alumni map, if they choose to appear

HELP EACH OTHER
- Ask a question or share news in the forum
- Find a mentor, or become one
- Jobs, resources and businesses run by fellow members
- Vote in your association's elections and polls

YOU ARE IN CONTROL
- Nobody can message you until you accept their request
- Choose what you are notified about
- Block or report anyone
- Lock the app with Face ID or your fingerprint
- Delete your account from inside the app

You need to be a member of a community that uses AlumUnion, or have its sign-up link.
```

### What's new (first version)

```
The first version of the AlumUnion app.
```

## Screenshots

In `mobile/store/`, taken from the app with the demo community.

| Order | Screen | iPhone 6.9" (1320 × 2868) | Android (1200 × 2400) | Caption, if you add one |
|---|---|---|---|---|
| 1 | Home | `ios/01-home.png` | `android/01-home.png` | Your community, in your pocket |
| 2 | Events | `ios/02-events.png` | `android/02-events.png` | Never miss a reunion |
| 3 | Dues and fundraisers | `ios/03-give.png` | `android/03-give.png` | Pay dues in a minute |
| 4 | Directory | `ios/04-directory.png` | `android/04-directory.png` | Find your classmates |
| 5 | Forum | `ios/05-forum.png` | `android/05-forum.png` | Ask, share, help each other |
| 6 | Groups | `ios/06-groups.png` | `android/06-groups.png` | Your chapter, your people |

`ios/00-welcome.png` is a spare.

## Privacy answers

No advertising, no tracking across other apps, no data sold. Everything below is encrypted in transit.

### App Store: App Privacy

"Used to track you": **No** for everything.

| Data type | Collected | Linked to the person | Purpose |
|---|---|---|---|
| Name, email address, phone number | Yes | Yes | App functionality |
| Other user contact info (LinkedIn) | Yes, optional | Yes | App functionality |
| Coarse location (alumni map, placed by hand) | Yes, optional | Yes | App functionality |
| Photos | Yes, optional (profile photo, listings, form uploads) | Yes | App functionality |
| Other user content (posts, messages, form answers) | Yes | Yes | App functionality |
| Purchase history (dues, gifts, orders, tickets) | Yes | Yes | App functionality |
| Payment info (card, mobile money) | No: entered on Paystack's page | | |
| User ID | Yes | Yes | App functionality |
| Device ID (push token) | Yes | Yes | App functionality |
| Crash data (only once Sentry is on) | Yes | No | App functionality |

### Play: Data safety

- Collects data: **yes**. Encrypted in transit: **yes**. Users can request deletion: **yes**.
- Personal info: name, email, phone, user IDs, other info (work, school details). Collected, not shared.
- Location: approximate, optional.
- Financial info: purchase history. Not payment card details.
- Messages: other in-app messages.
- Photos and files: photos; files attached to orders and service requests. Optional.
- App activity: other user-generated content.
- App info and performance: crash logs (once Sentry is on).
- Device or other IDs: push token.

Service providers acting for AlumUnion (hosting, Paystack, Firebase, Sentry) do not count as "sharing" under Play's definition.

## Age rating and content questions

- Members must be 18 or over (the sign-up form requires it).
- User-generated content: **yes** (forum, messages, listings). Moderation: a language filter on what members write, report (including a member's profile), block, and review within 24 hours and removal by community administrators.
- Messaging between users: **yes**, only after both sides agree.
- Gambling, violence, sexual content, drugs: **none**.

## Notes for the reviewer

```
AlumUnion is a membership app for alumni associations. Each association has its own private community, so you need an account to see the app. We have set up a demo community for you:

1. Open the app and tap "Continue with email". 
2. Or use this password sign-in: [fill in the steps and login once the demo community exists]

Payments: dues pay for membership of a real-world alumni association, and donations go to that association's fundraisers. Event tickets and shop items are real-world goods and services. None unlock digital content in the app. Payments are processed by Paystack in an in-app browser.

User-generated content: our terms (accepted at sign-up) have zero tolerance for objectionable content and abusive users. What members write is screened for objectionable language before it is posted. Members can report profiles, posts, replies, conversations and listings, and block other members (the ⋯ menu on a profile, post or conversation). Association administrators are alerted to every report, review it within 24 hours, remove content and suspend the member responsible.

Account deletion: More > Settings > Delete account.
```

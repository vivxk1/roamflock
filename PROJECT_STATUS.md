# RoamFlock project status

Updated December 26, 2026.

RoamFlock helps travellers discover a trip, meet its group, and commit when they are ready to go. Vivek has been testing the app with two accounts. The current demo trip is Goa 2027.

## Working and checked with the test accounts

| Area | Available behavior |
| --- | --- |
| Accounts | Registration, email verification, login, and logout |
| Trips | Create and edit names, destinations, dates, and itinerary activities |
| Discover | Search by trip name or destination, preview a listed trip, join, and leave |
| Commitments | Join a group first, then explicitly commit to attending |
| Headcounts | Show joined and committed guests, excluding the host |
| Capacity | Set an optional guest limit, show remaining places, and reject joins when full |
| Preferences | Starting city, travel style, and an estimated INR cost range per guest |
| Profiles | Profile photo, bio, home city, travel interests, and confirmed attendance totals |
| Group chat | Text messages with first names and times; refreshes about every five seconds while open |
| Photo archive | Group members upload and view trip photos; uploaders can remove their own photos |
| Planning tools | Packing list, trip budget, expense recording, and editing |
| Reporting | Report another traveller, a message, or a trip photo; designated reviewers use a private inbox |

## Implemented and awaiting a full live check

- Attendance history and rating have automated checks. A completed real trip has yet to be used for the complete host-and-traveller confirmation flow.
- Password recovery has request, callback, expired-link, and new-password checks. The real email-to-new-login flow still needs confirmation from Vivek.
- Discover filters for starting city, travel style, available places, maximum budget per guest, and trip dates have automated widget checks. They combine with the name and destination search, filter before pagination so matches on later pages are included, keep private trips hidden, and support clearing filters. A live two-account check on a phone is still pending.
- Shareable trip links have automated checks. Every trip has a link that carries its id, the link opens the trip preview for the person who receives it, and joining from that preview works. The link still needs a live check on the published web app.

Attendance percentages use guest-trip outcomes agreed by both the host and traveller. Early withdrawals, cancellations, and conflicting reports stay out of the percentage.

The report inbox records review notes and resolved or dismissed outcomes. Account-wide blocking remains future work.

Host member controls have been implemented and locally tested. The migration `supabase/migrations/20261218000000_host_member_controls.sql` has been applied to the shared backend, confirmed on December 26, 2026. In a hosted trip, open Trip group → Manage members. Only the host can remove a current guest or allow a removed guest to rejoin. Removal frees a place, blocks rejoining that trip, and revokes new group, chat, profile and album access unless another shared trip or reviewer permission independently grants access. Previously issued photo links can remain usable for up to five minutes, and already downloaded content cannot be recalled. Future commitments are withdrawn; confirmed past attendance is preserved. Allow rejoining restores permission only, so the traveller must join again subject to listing and capacity.

The remaining live check is to use two accounts to remove a guest, verify joining is rejected, allow rejoining, and join again. These controls are trip-specific; global account bans and member blocking are separate future work.

## Remaining before launch

- Check the whole experience on phones, including forms, Discover filters, chat, and photo uploads.
- Complete the real password-recovery email test.
- Complete the host-controls two-account walkthrough.
- Publish the web app and configure its production authentication redirects (the web build is published; the Supabase Auth redirect allowlist still needs the published URL).
- Live-check shareable trip links on the published web app.
- Run the real-organizer walkthrough near launch, as Vivek requested.

## Where to resume

Vivek is developing RoamFlock solo. The next steps are in order.

1. The host-controls migration is applied to the shared backend. Use a test trip and two accounts to verify removal, blocked rejoining, and permission to rejoin.
2. Discover filters are merged into `main`. Check them on a phone with the two test accounts.
3. Shareable trip links are merged into `main`. Check a shared link end to end on the published web app.
4. Add the published web app URL to Supabase Auth → URL Configuration → Redirect URLs, then complete the real password-recovery email test.
5. Run the real-organizer walkthrough near launch, as Vivek requested.

## First walkthrough

1. Follow the README to run the app locally.
2. Register with your own email and create a clearly named test trip.
3. Set dates, a guest limit, and preferences. List it in Discover.
4. Use another test account to preview and join the trip, then commit.
5. Exchange a chat message and a trip photo between the two accounts.
6. Edit your profile and open it from the group using the other account.

Report review is available only to the designated reviewer account. Database administration is managed separately from GitHub collaboration.

## Where to start in the code

| File or folder | Responsibility |
| --- | --- |
| `lib/main.dart` | App startup, account screens, signed-in home, and feature wiring |
| `lib/trips.dart` | Trip forms, detail screens, guest limits, and preferences |
| `lib/community.dart` | Discover, search, previews, membership, and group screens |
| `lib/attendance.dart` | Commitments, headcounts, and attendance history |
| `lib/member_controls.dart` | Host-only guest removal and permission to rejoin |
| `lib/trip_chat.dart` | Group messages |
| `lib/photo_archive.dart` | Photo uploads, gallery, and removal |
| `lib/traveller_profile.dart` | Traveller profiles and profile photos |
| `lib/reporting.dart` | Reports and the private reviewer inbox |
| `lib/password_recovery.dart` | Reset-email request and new-password flow |
| `supabase/migrations` | Versioned database and storage rules |
| `test` | Automated Flutter tests |

The README includes the commands for running, checking, and building the app.

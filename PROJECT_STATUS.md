# RoamFlock project status

Updated December 30, 2026.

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
| Group polls | Host creates activity/date polls (2–6 options); host and current guests vote once, change votes until close, and see counts, percentages and voter names |
| Reporting | Report another traveller, a message, or a trip photo; designated reviewers use a private inbox |

## Implemented and awaiting a full live check

- Attendance history and rating have automated checks. A completed real trip has yet to be used for the complete host-and-traveller confirmation flow.
- Password recovery has request, callback, expired-link, and new-password checks. The real email-to-new-login flow was confirmed working smoothly on the published web app on December 26, 2026.
- Discover filters for starting city, travel style, available places, maximum budget per guest, and trip dates are confirmed working on the published web app (December 27, 2026), including combinations with search, clearing filters, joining from a filtered list, and pre-pagination filtering with 22 listed trips where the match sits on page 2.
- Shareable trip links have automated checks and were confirmed working on the published web app (December 26, 2026). Every trip has a link that carries its id and the hosted access code; opening it shows the trip preview and joining from that preview works.
- Group polls / activity voting (merged into `main` on December 30, 2026): 12 widget tests plus dated migrations `20261228000000_group_polls.sql` and `20261228000001_group_polls_host_flag.sql`. Both migrations were applied to the shared Supabase project and all three tables plus four RPCs were confirmed live with correct permission boundaries. The full two-account walkthrough (host creates first poll, guest votes and changes vote, host closes/reopens, guest has no host controls) passed on December 30, 2026. Republished to the hosted web link the same day and verified live.
- Small-phone layout coverage (December 28, 2026): 6 widget tests at 393×852 and 320×568 covering the trip create form, chat with composer, photo archive uploads, and the group polls screen/editor. No overflow or layout exceptions; a real-device pass is still recommended.
- Expense settlement and custom splits (`feature/expense-settlement`, December 30, 2026): 10 new widget/unit tests plus dated migration `20261230000000_expense_settlement.sql`. The migration must be applied to Supabase before live testing; the branch has not been merged into `main` yet.

Attendance percentages use guest-trip outcomes agreed by both the host and traveller. Early withdrawals, cancellations, and conflicting reports stay out of the percentage.

The report inbox records review notes and resolved or dismissed outcomes. Account-wide blocking remains future work.

Host member controls have been implemented and locally tested. The migration `supabase/migrations/20261218000000_host_member_controls.sql` has been applied to the shared backend, confirmed on December 26, 2026. In a hosted trip, open Trip group → Manage members. Only the host can remove a current guest or allow a removed guest to rejoin. Removal frees a place, blocks rejoining that trip, and revokes new group, chat, profile and album access unless another shared trip or reviewer permission independently grants access. Previously issued photo links can remain usable for up to five minutes, and already downloaded content cannot be recalled. Future commitments are withdrawn; confirmed past attendance is preserved. Allow rejoining restores permission only, so the traveller must join again subject to listing and capacity.

The two-account walkthrough for host controls (remove a guest, verify rejoining is blocked, allow rejoining, and join again) was confirmed working on December 26, 2026. These controls are trip-specific; global account bans and member blocking are separate future work.

## Remaining before launch

- Apply `20261230000000_expense_settlement.sql` and two-account test custom splits and settle up, then merge `feature/expense-settlement` into `main` and republish.
- Check the whole experience on phones, including forms, chat, and photo uploads.
- Run the real-organizer walkthrough near launch, as Vivek requested.

The hosted `reset_password` fix on `main` was already republished and confirmed working smoothly on December 26, 2026. README screenshots of the live landing and sign-up screens were captured on December 27, 2026 in `docs/screenshots`.

## Where to resume

Vivek is developing RoamFlock solo. The next steps are in order.

1. Apply the expense-settlement migration and two-account test custom splits and settle up; merge the branch and republish.
2. Check forms, chat, and photo uploads on a phone.
3. Run the real-organizer walkthrough near launch, as Vivek requested.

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
| `lib/group_polls.dart` | Host-created activity/date polls and guarded voting |
| `lib/trip_chat.dart` | Group messages |
| `lib/photo_archive.dart` | Photo uploads, gallery, and removal |
| `lib/traveller_profile.dart` | Traveller profiles and profile photos |
| `lib/reporting.dart` | Reports and the private reviewer inbox |
| `lib/password_recovery.dart` | Reset-email request and new-password flow |
| `supabase/migrations` | Versioned database and storage rules |
| `test` | Automated Flutter tests |

The README includes the commands for running, checking, and building the app.

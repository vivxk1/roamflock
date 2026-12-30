# RoamFlock

**Commitment-first group travel.** RoamFlock helps travellers discover trips, meet a group, and commit when they are ready to go — treating "in the group chat" and "actually going" as separate facts, and building a confirmed attendance record only from trips both the host and traveller agree took place.

**Live demo:** https://wbapp-ukwzxxxmfny1jbhny8wt2b.app.workbuddy.cc/?sharecode=I3QS744Q3S

**Stack:** Flutter / Dart client · Supabase Postgres, Auth, Storage, RLS policies and security-definer RPCs · 25 dated SQL migrations · 70 automated tests.

**Highlights**
- Public trip discovery with starting-city, travel-style, availability, budget and date filters applied *before* pagination, so matches on later pages are never missed.
- Two-stage join/commit rosters with guest counts excluding the host, optional guest limits, and host-controlled guest removal that revokes group, chat, profile and album access and lets the host decide whether rejoining is allowed.
- Mutually confirmed attendance history that excludes withdrawals, cancellations and conflicting reports; group chat, photo archive, group polls, packing lists, budgets, expenses with equal or custom splits and settle-up balances, traveller profiles and a private report-review inbox.

## Screenshots

Captured from the published web app:

| Landing (desktop) | Landing (mobile) | Account creation |
| --- | --- | --- |
| ![RoamFlock landing on desktop](docs/screenshots/landing-desktop.jpg) | ![RoamFlock landing on mobile](docs/screenshots/landing-mobile.jpg) | ![RoamFlock sign-up form](docs/screenshots/02-sign-up-mobile.jpg) |

Start with [Project status](PROJECT_STATUS.md) for completed features, pending checks, and where to resume.

## Run locally

Install Flutter with Dart 3.14.2 or a compatible later Dart 3 release, then run these commands from the project folder.

```sh
flutter pub get
flutter run -d web-server --web-hostname localhost --web-port 3000
```

Open http://localhost:3000 in your browser. Create your own RoamFlock account or sign in to an existing one.

The current Supabase project URL and publishable client key are configured in `lib/main.dart`. The publishable key is intended for client applications. Access to data is controlled by the database and storage policies.

## Check changes

```sh
flutter analyze
flutter test
flutter build web
```

## Save your work

Keep each feature on a separate branch while testing it. Push the branch to GitHub to back it up before merging into `main`.

Database changes belong in a new, dated SQL migration under `supabase/migrations`. Coordinate with the project owner before applying migrations to the shared Supabase project. The existing project already has its earlier migrations applied.

Report review is restricted to designated reviewer accounts. The reporting migration configures the project owner's reviewer account. A separate backend needs its own reviewer account configured.

Password recovery uses the redirect `http://localhost:3000/?reset_password=1` during local development. For the hosted web app, add `https://<your-host>/**` to the Supabase Authentication redirect list so email confirmations and password resets return to the app.

Keep local environment files and private credentials outside commits. The repository's ignore rules cover local environment files, signing keys, and generated build files.

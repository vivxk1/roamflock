# RoamFlock

RoamFlock helps travellers discover trips, meet a group, and commit when they are ready to go.

The app includes trip previews, itineraries, guest limits, commitments, confirmed attendance records, group chat, traveller profiles, shared photos, packing lists, budgets, expenses, and private report review.

Start with [Project status](PROJECT_STATUS.md) for completed features, pending checks, and the suggested first task.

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

## Work together

Create a branch for each change and open a pull request for review before merging into `main`. Include a short description of the behavior you changed and how you checked it.

Database changes belong in a new, dated SQL migration under `supabase/migrations`. Coordinate with the project owner before applying migrations to the shared Supabase project. The existing project already has its earlier migrations applied.

Report review is restricted to designated reviewer accounts. The reporting migration configures the project owner's reviewer account. A separate backend needs its own reviewer account configured.

Password recovery uses the redirect `http://localhost:3000/?reset_password=1` during local development. Add that URL to the Supabase Authentication redirect list when configuring a separate backend.

Keep local environment files and private credentials outside commits. The repository's ignore rules cover local environment files, signing keys, and generated build files.

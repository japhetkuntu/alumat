# AlumUnion member app

One Flutter app for members of every institution on the platform. Members sign in with their email;
the app finds their account in each institution and never asks for an institution's address or slug.
The plan, decisions and phases are in [docs/mobile-app-plan.md](../docs/mobile-app-plan.md).

## Set up

Needs Flutter 3.50 (stable). For iOS, Xcode and CocoaPods; for Android, Android Studio.

```bash
cd mobile
flutter pub get
dart run build_runner build
```

Run `dart run build_runner build` again after changing a `@freezed`, `@JsonSerializable` or
`@riverpod` class. Generated files (`*.g.dart`, `*.freezed.dart`) are not committed.

## Run

Each environment is a file in `env/`, passed at build time:

```bash
flutter run --dart-define-from-file=env/dev.json
```

| File | API |
| --- | --- |
| `env/dev.json` | The local member API at `http://localhost:5200`. The app names the institution with the `X-Institution-Slug` header, which the API honours only in Development. |
| `env/staging.json` | `https://{slug}.staging.alumunion.com` (placeholder until staging exists) |
| `env/prod.json` | `https://{slug}.alumunion.com` |

Local sign-in: the dev API does not send email. It logs each sign-in code as
`Development only: app sign-in code for … is …`. Use a throwaway local member, never a real account.

The iOS simulator reaches `localhost` directly. The Android emulator does not: point `DEV_API_URL`
at `http://10.0.2.2:5200/api/v1/` in a copy of `env/dev.json`.

## Check

```bash
dart format lib test
flutter analyze
flutter test
```

CI runs the same on every change under `mobile/` (`.github/workflows/mobile.yml`).

## Layout

```
lib/
  app/        app root, router and route names, environment config
  core/       API clients and auth interceptor, sessions and secure storage, theme, shared widgets
  features/   one folder per feature: data (API calls), domain (models), presentation (screens, state)
```

- State: Riverpod with code generation. Models: freezed. Navigation: go_router.
- One session per institution, kept in the Keychain or Keystore. Accounts in different
  institutions are separate, with their own password and tokens; the app can hold several and switch.
- Each request goes to the institution's own address, so a token only works where it was issued.

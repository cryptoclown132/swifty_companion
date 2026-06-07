# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Swifty Companion is a Flutter mobile app that lets users look up 42 school intranet profiles via the 42 OAuth2 API. All Flutter source lives in `swifty_flutter/`.

## Setup

Create `swifty_flutter/.env` with your 42 API credentials (already registered as a Flutter asset):

```
CLIENT_ID=your_client_id_here
CLIENT_SECRET=your_client_secret_here
```

The OAuth2 redirect URL is `swiftycompanion://callback` — registered in `ios/Runner/Info.plist` as a custom URL scheme.

## Commands

All commands should be run from `swifty_flutter/`:

```bash
flutter pub get          # install dependencies
flutter run              # run on connected device/simulator
flutter analyze          # lint (flutter_lints/flutter.yaml rules)
flutter test             # run all tests
flutter test test/widget_test.dart  # run a single test file
flutter build ios        # build for iOS
```

## Architecture

The app uses `provider` for state management with a clean service → provider → view layering:

- **`services/auth_service.dart`** — Singleton. Handles 42 OAuth2 Authorization Code flow via `flutter_appauth`. Tokens (access, refresh, expiry) are persisted in `flutter_secure_storage`. `getValidToken()` auto-refreshes 30 s before expiry; call it before every API request.
- **`services/api_service.dart`** — Singleton. Makes authenticated HTTP requests to `https://api.intra.42.fr/v2`. Only exposes `fetchUser(login)`. Throws typed exceptions: `UserNotFoundException`, `NetworkException`, `ApiException`, `AuthException`.
- **`providers/user_provider.dart`** — `ChangeNotifier` sitting between the UI and services. Views call `searchUser(login)` and react to `isLoading`, `errorMessage`, and `user`.
- **`models/user.dart`** — Plain Dart models (`User`, `Skill`, `Project`). `User.fromJson` prefers cursus ID 21 (main 42 cursus) when parsing skills/level. Only `finished` projects are included.
- **`views/`** — Three screens: `LoginView` (OAuth trigger), `SearchView` (login input + search), `ProfileView` (user detail).
- **`widgets/`** — Presentational widgets: `UserHeader`, `SkillCard`, `ProjectTile`, `InfoTile`.
- **`main.dart`** — Loads `.env`, provides `UserProvider`, then `_StartupRouter` checks secure storage to decide between `LoginView` and `SearchView` as the initial route.

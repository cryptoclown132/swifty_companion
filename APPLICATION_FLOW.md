# Swifty Companion — Application Flow

A step-by-step walkthrough of how the app behaves from launch to displaying a
42 student profile. File references use `swifty_flutter/lib/…`.

## Architecture at a glance

```
View  ──calls──▶  Provider/Notifier  ──calls──▶  Service  ──HTTP──▶  42 API
(UI)              (state)                        (logic)
 ▲                     │
 └──────reacts─────────┘
```

- **Views** (`views/`) — screens the user sees.
- **State** — `userProvider` (`providers/user_notifier.dart`), a Riverpod
  `AsyncNotifier<User?>`.
- **Services** (`services/`) — `AuthService` (OAuth + tokens) and `ApiService`
  (HTTP calls). Both are singletons.
- **Models** (`models/user.dart`) — plain Dart `User`, `Skill`, `Project`.

---

## Step 1 — App startup

1. `main()` (`main.dart`) runs `WidgetsFlutterBinding.ensureInitialized()`.
2. It loads the API credentials from `.env` via `dotenv.load()` —
   `CLIENT_ID` and `CLIENT_SECRET`.
3. The app is wrapped in a Riverpod `ProviderScope` and started with
   `runApp()`.
4. `SwiftyCompanionApp` builds a `MaterialApp` whose `home` is
   `_StartupRouter`.

## Step 2 — Startup routing (logged in?)

`_StartupRouter` (`main.dart`) decides the first screen:

1. It calls `AuthService.instance.isLoggedIn()`, which checks
   `flutter_secure_storage` for a saved `access_token`.
2. While waiting, a `CircularProgressIndicator` is shown.
3. **Token found** → routes to `SearchView` (skip login).
4. **No token** → routes to `LoginView`.

## Step 3 — Login (42 OAuth2 Authorization Code flow)

Triggered when the user taps **"Login with 42 Intranet"** in `LoginView`.

1. `LoginView._login()` sets a loading state and calls
   `AuthService.instance.login()`.
2. `AuthService.login()` calls `flutter_appauth`'s
   `authorizeAndExchangeCode()` with:
   - the 42 `authorize` / `token` endpoints,
   - `clientId` + `clientSecret` from `.env`,
   - redirect URL `swiftycompanion://callback`,
   - scope `public`.
3. **Authorization** — a secure browser opens the 42 login page. The user
   signs in and approves. 42 redirects back to `swiftycompanion://callback`
   (the custom URL scheme registered in `ios/Runner/Info.plist`) with an
   authorization code.
4. **Token exchange** — `flutter_appauth` POSTs the code (plus
   `client_id`/`client_secret`) to the 42 `token` endpoint and receives an
   `access_token`, `refresh_token`, and expiry.
5. `AuthService._storeTokens()` persists all three in
   `flutter_secure_storage`.
6. On success, `LoginView` navigates to `SearchView`.
7. On failure, an `AuthException` is caught and shown in a red error box
   (e.g. `invalid_client` = wrong `CLIENT_SECRET`).

## Step 4 — Search for a student

On `SearchView`:

1. The user types a 42 login and taps **Search** (or submits the field).
2. `_search()` validates the form, then calls
   `ref.read(userProvider.notifier).searchUser(login)`.
3. `UserNotifier.searchUser()`:
   - sets `state = AsyncLoading()` — the UI shows a spinner and disables
     the input;
   - calls `ApiService.instance.fetchUser(login)`.

## Step 5 — Fetch the user from the 42 API

`ApiService.fetchUser()` (`services/api_service.dart`):

1. Calls `AuthService.getValidToken()` first (see Step 7).
2. Sends `GET https://api.intra.42.fr/v2/users/{login}` with the
   `Authorization: Bearer <token>` header (15 s timeout).
3. Handles the response by status code:
   - **200** → parse JSON into a `User` via `User.fromJson()`.
   - **401** → `ApiException` (unauthorized).
   - **404** → `UserNotFoundException`.
   - **429** → `ApiException` (rate limited).
   - other / no network → `ApiException` / `NetworkException`.

`User.fromJson()` extracts the profile, picks **cursus ID 21** (the main 42
cursus) for level and skills, and keeps only **finished** projects.

## Step 6 — Update state & show the profile

Back in `UserNotifier.searchUser()`:

1. **Success** — skills are sorted alphabetically and
   `state = AsyncData(user)`.
2. **Failure** — the typed exception's message becomes
   `state = AsyncError(message)`.
3. `SearchView` is watching `userProvider`, so it rebuilds:
   - `AsyncLoading` → spinner;
   - `AsyncError` → red error box with the message;
   - `AsyncData` with a user → `_search()` navigates to `ProfileView`.
4. `ProfileView` reads the user with `ref.watch(userProvider).value!` and
   renders the header, details, campus globe, skills chart, and the
   filterable/searchable project list.
5. When the user navigates back, `SearchView` calls
   `ref.read(userProvider.notifier).clear()` so the next search starts fresh.

## Step 7 — Automatic token refresh

Every API request goes through `AuthService.getValidToken()`:

1. Reads the stored `access_token` and its `expires_at`.
2. **Still valid** (more than 30 s of life left) → returns it as-is.
3. **Expired/expiring** → calls `_refreshToken()`, which POSTs the
   `refresh_token` to the 42 `token` endpoint for a new `access_token`,
   stores it, and returns it.
4. **Refresh fails** → tokens are cleared (`logout()`) and an
   `AuthException` ("Session expired") is thrown — the user must log in
   again.

## Step 8 — Logout

The logout button in `SearchView`:

1. Calls `AuthService.logout()`, which clears all tokens from secure
   storage (`deleteAll()`).
2. Navigates back to `LoginView`.

---

## Error handling summary

| Where | Exception | Shown as |
|---|---|---|
| Login | `AuthException` | Red box on `LoginView` |
| Search — login not found | `UserNotFoundException` | Red box on `SearchView` |
| Search — no connection | `NetworkException` | Red box on `SearchView` |
| Search — API/token error | `ApiException` / `AuthException` | Red box on `SearchView` |

All search-time errors flow through the `AsyncError` state of
`userProvider`, so the UI never has to juggle separate loading/error flags.

---

## Screen flow

```
        ┌──────────────┐   token in storage?   ┌──────────────┐
launch ▶│ _StartupRouter│──────── yes ─────────▶│  SearchView  │
        └──────┬───────┘                       └──────┬───────┘
               │ no                                   │ search ok
               ▼                                      ▼
        ┌──────────────┐   login ok            ┌──────────────┐
        │  LoginView   │──────────────────────▶│ ProfileView  │
        └──────────────┘                       └──────────────┘
```

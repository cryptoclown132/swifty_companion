# Swifty Companion — Application Guide

A detailed, file-by-file explanation of how the whole Flutter app works: what each piece does, how they connect, and the reasoning behind the design.

---

## 1. What the app does

Swifty Companion is a mobile app for the **42 school intranet**. A student signs in with their 42 account (OAuth2), then searches any 42 login and sees that user's profile: avatar, level, wallet, skills chart, completed projects, and even a rotating 3D globe that pinpoints their home campus.

Core user flow (3 screens):

1. **LoginView** — "Login with 42 Intranet" button → opens 42's OAuth page in the system browser.
2. **SearchView** — enter a login, hit search.
3. **ProfileView** — everything about the found user.

If the user already has valid tokens in secure storage, step 1 is skipped on subsequent launches.

---

## 2. Project structure

```
swifty_flutter/
├── .env                      # CLIENT_ID / CLIENT_SECRET (registered as asset)
├── pubspec.yaml              # dependencies + asset registration
├── assets/
│   ├── land_110m.json        # Natural Earth land polygons (for the globe)
│   └── borders_110m.json     # Country borders (for the globe)
├── ios/Runner/
│   ├── Info.plist            # declares swiftycompanion:// URL scheme
│   └── Runner.entitlements
└── lib/
    ├── main.dart             # entry point + startup routing
    ├── models/
    │   └── user.dart         # User, Skill, Project + campus coords
    ├── services/
    │   ├── auth_service.dart # OAuth2 + token refresh (singleton)
    │   └── api_service.dart  # 42 API HTTP calls (singleton)
    ├── providers/
    │   └── user_provider.dart # ChangeNotifier between UI & services
    ├── views/
    │   ├── login_view.dart
    │   ├── search_view.dart
    │   └── profile_view.dart
    └── widgets/
        ├── user_header.dart        # avatar + animated ring + level bar
        ├── info_tile.dart          # single "label: value" row
        ├── project_tile.dart       # PASS/FAIL row
        ├── skill_bubble_chart.dart # packed-bubbles skill viz
        ├── skill_radar_chart.dart  # (alternative) radar/spider chart
        ├── skill_card.dart         # simple per-skill progress row
        ├── campus_globe.dart       # interactive 3D globe
        ├── scramble_text.dart      # "split-flap" animated text
        └── logo_42.dart            # hand-drawn 42 logo (CustomPainter)
```

---

## 3. Dependencies (pubspec.yaml)

| Package | Role |
|---|---|
| `http` | HTTP calls to `api.intra.42.fr` |
| `flutter_dotenv` | Load CLIENT_ID / CLIENT_SECRET from `.env` |
| `provider` | State management |
| `flutter_appauth` | OAuth2 Authorization Code flow |
| `flutter_web_auth_2` | Web-auth fallback |
| `flutter_secure_storage` | Token persistence (Keychain / Keystore) |
| `cached_network_image` | Avatar loading with cache + placeholder |
| `shared_preferences` | (included, not actively used yet) |

---

## 4. Entry point — `lib/main.dart`

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');
  runApp(const SwiftyCompanionApp());
}
```

1. Initializes Flutter bindings (required before any async work pre-`runApp`).
2. Loads the `.env` file so `CLIENT_ID` / `CLIENT_SECRET` are available to `AuthService`.
3. Boots `SwiftyCompanionApp`.

`SwiftyCompanionApp` wraps the whole tree in:
- `ChangeNotifierProvider<UserProvider>` so any descendant view can `context.watch<UserProvider>()`.
- `MaterialApp` with a Material 3 theme seeded on 42's teal (`#00BABC`).

The initial route is `_StartupRouter`, a tiny `FutureBuilder` that calls `AuthService.instance.isLoggedIn()`:
- While pending → a centered `CircularProgressIndicator`.
- `true` → go straight to `SearchView` (returning user).
- `false` → `LoginView` (first launch or after logout).

This is what makes the "stay logged in across restarts" behavior work.

---

## 5. Authentication — `lib/services/auth_service.dart`

Singleton (`AuthService.instance`) that wraps `flutter_appauth` and persists tokens in `flutter_secure_storage` (Keychain on iOS, Keystore on Android).

### OAuth2 endpoints & redirect

```dart
authorization = https://api.intra.42.fr/oauth/authorize
token         = https://api.intra.42.fr/oauth/token
redirect      = swiftycompanion://callback
```

The `swiftycompanion` custom scheme is declared in `ios/Runner/Info.plist` under `CFBundleURLSchemes`. When 42's auth page redirects to it, iOS hands control back to the app.

### Storage keys

- `access_token` — Bearer token used on every API call.
- `refresh_token` — used silently when the access token is near expiry.
- `expires_at` — ISO-8601 string. Refresh happens 30 s **before** this.

### Public API

| Method | Behavior |
|---|---|
| `login()` | Opens 42 login in the system browser, exchanges the auth code for tokens, stores them. Throws `AuthException` on cancel/failure. |
| `getValidToken()` | Returns a valid access token. Silently refreshes if expired (30 s buffer). **Call before every API request.** |
| `isLoggedIn()` | True if `access_token` exists in storage. |
| `logout()` | Wipes all keys via `_storage.deleteAll()`. |

### Refresh flow

`_refreshToken()` uses the stored refresh token to ask for a new access token. If the server doesn't return a new refresh token, the old one is preserved (`result.refreshToken ?? refreshToken`). If the refresh itself fails, the service calls `logout()` and throws `AuthException('Session expired.')` — the UI then bounces the user to `LoginView`.

### Why this design
- **Singleton** → one token/state source. No risk of two services refreshing simultaneously.
- **Secure storage** → tokens survive app kills/reinstalls of the process, but are not readable by other apps.
- **30-second buffer** → avoids the race where a token is still "valid" when the request starts but expires mid-flight.

---

## 6. 42 API client — `lib/services/api_service.dart`

Singleton calling `https://api.intra.42.fr/v2`. Every request:

1. Calls `AuthService.instance.getValidToken()` first.
2. Sends `Authorization: Bearer <token>` + `Accept: application/json`.
3. Uses a 15-second timeout.

### Exceptions (typed so the UI can show the right message)

- `UserNotFoundException(login)` — 404
- `NetworkException(message)` — `SocketException` or timeout
- `ApiException(message, statusCode)` — 401 / 429 / everything else
- `AuthException` — bubbles up from `AuthService` if the token refresh fails

### Methods

- **`fetchUser(login)`** — `GET /users/{login}` → `User.fromJson`. Handles all status codes explicitly (200/401/404/429/other).
- **`fetchCursusSkillNames(cursusId)`** — `GET /cursus/{id}/skills?page[size]=100`. Returns `[]` on any non-fatal error — callers degrade gracefully rather than blowing up the UI over a missing cursus list.

---

## 7. Models — `lib/models/user.dart`

Plain Dart value classes (no `freezed`, no codegen).

### `Skill`
```dart
final String name;
final double level;      // e.g. 5.42
final double percentage; // fractional part × 100, clamped 0-100
```
The 42 API gives `level` as `5.42` meaning "level 5, 42% to level 6", so we compute `percentage = (level % 1) * 100`.

### `Project`
```dart
final String name;
final String status;   // "finished", "in_progress", ...
final String? grade;   // final_mark as string, or null
final bool validated;  // the "validated?" boolean from the API
```
`isCompleted` returns `status == 'finished'`. Only completed projects make it to the UI (filtered in `User.fromJson`).

### `User`

Core fields: `login`, `displayName`, `email`, `phone`, `location`, `imageUrl`, `level`, `wallet`, `correctionPoints`, `skills`, `projects`.

Extras: `cursusId`, `campus`, `campusLat`, `campusLng`.

#### `User.fromJson` — the "real" parsing logic

1. **Cursus selection.** A 42 user can have multiple cursus (Piscine, 42cursus, etc.). We prefer **cursus ID 21 = main 42 cursus**, falling back to the last cursus if 21 isn't present.
2. **Level & skills** come from that chosen cursus only.
3. **Projects** — only those with `status == 'finished'` are kept.
4. **Avatar** — prefers `image.versions.large`, falls back to `medium`, then the bare `image.link`.
5. **Phone** — 42 returns the string `'hidden'` for private phones. We translate that to `null`.
6. **Campus resolution.**
   - Find the `campus_users` entry with `is_primary == true` (fall back to first).
   - Use its `campus_id` to look up the name in the top-level `campus` list.
   - Look up coordinates in the hard-coded `User.campusCoords` map (Paris, Wolfsburg, etc.). If the exact name doesn't match, a partial match is tried (so `"42 Paris"` resolves to `"Paris"`).

`campusCoords` holds ~45 known 42 campuses with `[lat, lng]` — this is the data the campus globe uses to render pins and is intentionally static (no extra API calls).

`copyWith` exists so `UserProvider.searchUser` can re-emit the same `User` with a sorted `skills` list without having to rewrite every constructor arg.

---

## 8. State management — `lib/providers/user_provider.dart`

A simple `ChangeNotifier` holding three pieces of state:

```dart
User?   _user;
bool    _isLoading;
String? _errorMessage;
```

### `searchUser(login)`

1. Empty login → set error, notify, return.
2. Set `isLoading = true`, clear previous error/user, notify.
3. Call `ApiService.instance.fetchUser(login.trim())`.
4. Sort skills alphabetically (`copyWith(skills: sorted)`) so the UI is deterministic.
5. Catch each exception type separately so the message shown in the UI is specific (network vs. not-found vs. auth vs. generic).
6. `finally`: `isLoading = false`, notify.

`clearUser()` is called when returning from `ProfileView` so the next search starts fresh.

### Why a Provider at all?
- Keeps the views dumb — they only read state and call one method.
- Decouples UI from HTTP. Swapping `ApiService` for a mock in tests is trivial.
- `ChangeNotifier` is the lowest-ceremony option for this app size; `Bloc`/`Riverpod` would be overkill.

---

## 9. Views

### 9.1 `views/login_view.dart`

Stateful. One button, one error box.

- Button calls `AuthService.instance.login()`.
- On success → `Navigator.pushReplacement` to `SearchView` (so the user can't "back" into the login screen).
- On `AuthException` → render the message in an `errorContainer`-colored box.
- `_isLoading` disables the button and swaps its icon to a spinner.

Design touches:
- 42 logo drawn by `Logo42` (no image asset).
- Uses `FilledButton.icon` for a clean Material 3 look.

### 9.2 `views/search_view.dart`

Stateful, wraps a `Form` around a `TextFormField` + `FilledButton`.

- Uses `context.watch<UserProvider>()` so the button/field auto-disable while `isLoading`.
- `_search()` validates the form, unfocuses the keyboard, calls `provider.searchUser(...)`.
- If a user was found → `Navigator.push` to `ProfileView`. After pop, `provider.clearUser()` resets state.
- App bar has a logout button → wipes storage and pushes back to `LoginView`.
- Errors render in an inline `errorContainer` row with an icon.

### 9.3 `views/profile_view.dart`

The big one. `SingleChildScrollView` with these sections (divided by `_sectionDivider`):

1. **Header** — `UserHeader`: avatar with animated ring, display name, `@login`, level progress bar.
2. **Details** — `Card` of `InfoTile` rows: Login, Email, Wallet, Evaluations, Location, Campus, Phone (if present). Each row has a staggered `delay` so the "scramble" animation cascades top-to-bottom.
3. **Campus Location** — `CampusGlobe` (only rendered if `campusLat`/`campusLng` resolved).
4. **Skills** — `SkillBubbleChart` inside a `Card`. Empty state if none.
5. **Projects** — search field + filter chips (All / Pass / Fail) + the filtered list of `ProjectTile`s. The list is height-capped at 10 × 56 px and scrolls internally.

Local state:
- `_filter` — the enum choice.
- `_search` — the project-name query (case-insensitive contains).

`_filtered()` composes filter-by-status and filter-by-query in one pass.

---

## 10. Widgets

### 10.1 `widgets/logo_42.dart`

`CustomPainter` that draws the angular "42" logo from polygons on a 100×100 design grid, scaled to whatever size the caller wants. No image asset, no SVG runtime — just primitives.

### 10.2 `widgets/scramble_text.dart`

"Split-flap" / airport-board animation:
- Each char starts as a random glyph from `A-Z0-9a-z@._-/#`.
- Chars "unlock" left-to-right with a 65 ms stagger.
- Each char scrambles for 400 ms before snapping to the real letter.
- Spaces never scramble.
- `delay:` lets callers stagger the whole widget (used by `InfoTile`).

A `Timer.periodic` at 45 ms increments an `_elapsed` counter; when `_elapsed >= i * stagger + hold`, char `i` is locked. The ticker cancels itself once all chars are resolved.

### 10.3 `widgets/user_header.dart`

- Circular avatar loaded via `CachedNetworkImage`.
- Wrapped in a `Hero` so tapping it opens a blurred-backdrop full-screen view (`_FullImagePage`) with a hero transition.
- Around the avatar: an `AnimationController.repeat()` drives a `_RingPainter` that draws a rotating sweep-gradient arc + a leading dot (that "orbiting" pulse you see).
- Below: `ScrambleText` for display name + `@login`, and a linear progress bar for the level fraction.

### 10.4 `widgets/info_tile.dart`

Row: icon + bold label + `ScrambleText` value. The `delay` param is what the parent passes to stagger the cascade.

### 10.5 `widgets/project_tile.dart`

One row per project:
- Green check + "PASS" badge if validated, red cross + "FAIL" otherwise.
- Shows `final_mark` (e.g. `125`) if present, colored to match.
- Background is a 7%-tinted version of the pass/fail color for visual rhythm.

### 10.6 `widgets/skill_bubble_chart.dart`

This is the most involved widget.

**Concept:** bubble chart where each skill is a circle. Bubble area ∝ level. Ring around the bubble shows `%` to next level. Pinch-to-zoom, tap/hover to pop a tooltip.

**Layout pipeline (in `_computeLayout`):**
1. Radius per skill = lerp from `_kBubMinR` (7 px) to `_kBubMaxR` (44 px) by `level / maxLevel`.
2. `_packBubbles(radii)` — force-directed circle packing:
   - Seed: largest bubble at center, rest evenly around it.
   - 450 iterations of: repulsive force between overlapping pairs (proportional to overlap), plus gravity toward origin so the cluster stays tight.
   - `alpha` cools from 0.5 → 0 to converge.
3. Normalize: if the layout is larger than 90% of the virtual canvas (`_kVirtR = 150`), scale everything down so it fits.
4. Compute `_maxScale` = how far the user can zoom before the outermost bubble edge would leave the canvas.

**Rendering (`_BubblePainter`):**
- Inactive bubbles drawn first, active one on top.
- Unearned skills (level 0) → muted gray, tiny.
- Earned skills → primary color fill with alpha scaled by level, plus a progress ring with a circular arc for the `%`.
- Label inside the bubble only when the bubble is ≥13 px radius (otherwise unreadable).
- Tooltip in screen-space (so it never gets clipped by the zoom transform).
- A zoom badge ("1.4×") appears bottom-right when scaled.

**Interaction:**
- `_onScaleStart/Update`: pinch zoom, clamped `[1.0, _maxScale]`.
- `_onTapUp`: toggle selection.
- `_onHover`: hover highlight on desktop/web.
- Hit-testing converts screen-space to virtual-space (inverting the zoom + draw scale).

Below the chart: a sortable legend table (Skill / Level / %) with highlight sync on hover/tap.

### 10.7 `widgets/skill_radar_chart.dart`

An alternative to the bubble chart — a classic spider/radar chart. Same interactive features (tap, hover, pinch-zoom, tooltip, legend), rendered with `CustomPainter`. Currently `ProfileView` uses the bubble chart; this is the radar-chart counterpart kept in the codebase.

### 10.8 `widgets/campus_globe.dart`

Interactive 3D globe showing the student's home campus.

**Data:**
- `assets/land_110m.json` — Natural Earth 110m land polygons (`List<[List<[lng, lat]>>]]`). Loaded once via `rootBundle.loadString`, cached in a top-level variable (`_landPolygons`).
- `assets/borders_110m.json` — country borders, same format.
- Campus pins come from `User.campusCoords`.

**Projection:** standard orthographic. `_projectZ(lat, lon)`:
1. Convert to 3D unit vector.
2. Apply rotation around Y (longitude) then around X (latitude).
3. Return `(Offset(cx + x*r, cy - y*r), z)`. `z >= 0` ⇒ front hemisphere, visible.

Backside points of polygons are clamped to the globe rim via `_clampToRim`, and the outer circle clip hides the rim-hugging segments — otherwise land that wraps the back would produce stretched artifacts.

**Rendering order** (all inside a `canvas.clipPath(circle)`):
1. Sphere: radial-gradient ocean (darker toward edges for a pseudo-3D sphere look).
2. Lat/lng grid (30° spacing, thin white alpha).
3. Land polygons: filled green + thin stroke.
4. Country borders.
5. Campus pins: teal dots for every campus in `campusCoords`.
6. Student's campus: red dot with a blurred glow + label with semi-opaque background.
7. Outside the clip: atmosphere rim (subtle primary-color glow) + specular top-left highlight.

**Interaction:**
- `_onScaleUpdate`: drag → rotates (`focalPointDelta * 0.005`). Two-finger pinch → `_scale` in `[0.8, 3.5]`.
- `_onScaleEnd`: if flick velocity > 0.3, kicks off a 1.5-s inertia animation (`_applyMomentum`) with a quadratic decay.
- Intro: 800 ms `easeOutBack` scale-in when the widget first mounts.
- Latitude clamped to `[-π/2, π/2]` so you can't flip upside down.

### 10.9 `widgets/skill_card.dart`

Simple progress-bar row for a single skill (name + `Lvl X.XX` + percentage bar). Not used in the current `ProfileView` (the bubble chart replaced it) but kept as a lightweight alternative.

---

## 11. End-to-end data flow (a search, start to finish)

1. User types `norminet` in `SearchView`.
2. `_search()` → `context.read<UserProvider>().searchUser('norminet')`.
3. `UserProvider` sets `isLoading = true`, notifies → button shows spinner.
4. `ApiService.fetchUser('norminet')`:
   - `AuthService.getValidToken()` → if expired, silently refreshes via refresh token.
   - `http.get('/v2/users/norminet', Bearer …)` with 15 s timeout.
   - 200 → `User.fromJson` (picks cursus 21, resolves campus, filters finished projects).
5. Back in `UserProvider`: sort skills, assign `_user`, clear error, notify.
6. `SearchView` sees `provider.user != null` → `Navigator.push(ProfileView)`.
7. `ProfileView` reads `user` via `context.read<UserProvider>().user!` and renders:
   - `UserHeader` (avatar, name, level)
   - Details card (with staggered scramble animations)
   - `CampusGlobe` (loads land/border JSON once, then paints)
   - `SkillBubbleChart` (force-directed packing → paint)
   - Filterable project list
8. User hits back → `ProfileView` pops → `SearchView`'s `_search` resumes → `provider.clearUser()` so a new search starts clean.

---

## 12. Error paths

| Situation | Where it's caught | What the user sees |
|---|---|---|
| No internet | `ApiService` → `SocketException` → `NetworkException` | Inline red box: "Network error: No internet connection." |
| Login not on intranet | `ApiService` 404 → `UserNotFoundException` | `"norminett" was not found on the 42 intranet.` |
| Rate limited | `ApiService` 429 → `ApiException(429)` | "API error 429: Rate limit reached. Try again shortly." |
| Access token expired | `AuthService.getValidToken` refreshes silently | (invisible to user) |
| Refresh fails | `AuthService._refreshToken` → `logout()` + throw | "Session expired. Please log in again." — next launch → `LoginView` |
| Login cancelled | `AuthService.login` → `AuthException('Login was cancelled.')` | Red box on `LoginView` |
| Missing `.env` | `AuthService._clientId/Secret` throws on first use | `LoginView` shows the `.env` error |

---

## 13. iOS integration notes

- `ios/Runner/Info.plist` must declare the `swiftycompanion` URL scheme under `CFBundleURLTypes` — this is the callback target `flutter_appauth` listens for.
- `Runner.entitlements` is present (staged as `AM` in git) for any capability toggles (e.g. associated domains if you move to universal links later).
- On iOS, secure storage = Keychain; tokens survive app reinstalls unless you explicitly clear them.

---

## 14. Where to go next

If you want to extend the app, natural spots:

- **Add theming.** `SwiftyCompanionApp` currently only sets a light theme. Provide a `darkTheme` (the widgets already branch on `theme.brightness` in a few places — the globe especially).
- **Swap charts.** `profile_view.dart` imports `SkillBubbleChart`; `SkillRadarChart` is drop-in compatible — just change the import + constructor.
- **More API endpoints.** `ApiService` only exposes `fetchUser` + `fetchCursusSkillNames`. Add project logs, coalitions, etc. by following the same pattern (call `getValidToken`, wrap in typed exceptions).
- **Pagination.** If you add project search across all users, remember the 42 API uses `page[size]` / `page[number]` query params.
- **Tests.** `test/widget_test.dart` exists but is currently minimal. The services are easy to test because they're singletons behind a clean interface — swap `ApiService.instance` with a fake in widget tests.

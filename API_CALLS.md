# API Calls — How the App Talks to 42

Every piece of data the app shows comes from the **42 intranet API** at
`https://api.intra.42.fr`. This document lists every endpoint the app hits,
why, with what headers, and what it does with the response.

All HTTP code lives in two files:

- `swifty_flutter/lib/services/auth_service.dart` — the OAuth2 token endpoint
  (login + refresh).
- `swifty_flutter/lib/services/api_service.dart` — everything else.

## Base URLs

| Purpose | URL |
|---|---|
| OAuth2 endpoints | `https://api.intra.42.fr/oauth/...` |
| Data API (v2) | `https://api.intra.42.fr/v2/...` |

## Authentication header

Every data call carries the same two headers:

```http
Authorization: Bearer <access_token>
Accept: application/json
```

The access token comes from `AuthService.getValidToken()`, which silently
refreshes it when needed (see `REFRESH_TOKEN.md`).

---

## Call 1 — `POST /oauth/token` (login)

**Triggered by:** the user tapping "Login with 42 Intranet" on `LoginView`.
**Made by:** `flutter_appauth` inside `AuthService.login()`
(`auth_service.dart:40`), as part of `authorizeAndExchangeCode()`.

```http
POST https://api.intra.42.fr/oauth/token
Content-Type: application/x-www-form-urlencoded

grant_type=authorization_code
&code=<code from /oauth/authorize redirect>
&client_id=<CLIENT_ID>
&client_secret=<CLIENT_SECRET>
&redirect_uri=swiftycompanion://callback
```

**Response (200):**

```json
{
  "access_token":  "...",
  "refresh_token": "...",
  "expires_in":    7200,
  "token_type":    "bearer",
  "scope":         "public",
  "created_at":    1717000000
}
```

**What the app does with it:** `_storeTokens()` writes `access_token`,
`refresh_token`, and a computed `expires_at` into `flutter_secure_storage`.

**Failure case:** HTTP 401 `invalid_client` if `CLIENT_SECRET` is wrong.

---

## Call 2 — `POST /oauth/token` (refresh)

**Triggered by:** any API call whose access token has expired (or is within
30 s of expiring).
**Made by:** `flutter_appauth` inside `AuthService._refreshToken()`
(`auth_service.dart:114`), via `_appAuth.token()`.

Same endpoint as Call 1 — only the grant differs:

```http
POST https://api.intra.42.fr/oauth/token

grant_type=refresh_token
&refresh_token=<stored refresh_token>
&client_id=<CLIENT_ID>
&client_secret=<CLIENT_SECRET>
&redirect_uri=swiftycompanion://callback
```

**Response:** same shape as Call 1.

**What the app does with it:** `_storeTokens()` overwrites the access token
and expiry; the refresh token is updated if 42 sent a new one, otherwise the
old one is kept.

**Failure case:** the catch block wipes all tokens via `logout()` and throws
`AuthException('Session expired.')`.

---

## Call 3 — `GET /v2/users/{login}` (the main one)

This is the only data endpoint the user-facing flow actually relies on. It
returns *everything* the profile screen displays in a single response.

**Triggered by:** the user typing a login and tapping **Search** on
`SearchView`.
**Made by:** `ApiService.fetchUser()` (`api_service.dart:74`).

```http
GET https://api.intra.42.fr/v2/users/<login>
Authorization: Bearer <access_token>
Accept: application/json
```

The `<login>` segment is URL-encoded with `Uri.encodeComponent()` and a 15 s
timeout is applied.

### Status-code handling

| Status | App behaviour |
|---|---|
| **200** | Parse JSON via `User.fromJson()` |
| **401** | Throw `ApiException('Unauthorized.')` |
| **404** | Throw `UserNotFoundException(login)` → `"<login>" was not found.` |
| **429** | Throw `ApiException('Rate limit reached. Try again shortly.')` |
| other | Throw `ApiException('Unexpected error.', statusCode: ...)` |
| no network | Throw `NetworkException('No internet connection.')` |

### What the response looks like (trimmed)

```json
{
  "login":            "jkroeger",
  "displayname":      "Julien Kröger",
  "email":            "julien.kroeger@student.42.fr",
  "phone":            "hidden",
  "location":         null,
  "wallet":           42,
  "correction_point": 7,
  "image":            { "versions": { "large": "...", "medium": "..." }, "link": "..." },

  "cursus_users": [
    {
      "cursus_id": 21,
      "level":     8.42,
      "skills":    [{ "name": "Unix", "level": 5.3 }, ...]
    },
    ...
  ],

  "projects_users": [
    {
      "project":  { "name": "ft_printf" },
      "final_mark":  100,
      "validated?": true,
      "status":   "finished"
    },
    ...
  ],

  "campus":       [{ "id": 1, "name": "Paris" }, ...],
  "campus_users": [{ "campus_id": 1, "is_primary": true }, ...]
}
```

### What `User.fromJson()` extracts

The same parser does a lot of work in one pass (`models/user.dart`):

- **Cursus selection** — picks the entry with `cursus_id == 21` (the main 42
  cursus). Falls back to the last cursus if 21 isn't present.
- **`level`** — read from the selected cursus.
- **`skills`** — read from the selected cursus's `skills[]`.
- **`projects`** — built from `projects_users[]`, keeping only entries where
  `isCompleted` is true (i.e. `finished`).
- **`imageUrl`** — `image.versions.large` → `medium` → `link`, in that order.
- **`campus`** — joined from `campus_users[]` (primary one) and `campus[]`
  (by id).
- **`campusLat` / `campusLng`** — looked up locally from the hard-coded
  `User.campusCoords` map (exact match first, then partial like
  `"42 Paris"` → `"Paris"`).
- **`phone`** — kept as-is, but the string `"hidden"` is mapped to `null` so
  the UI doesn't render the literal word.
- **`email`**, **`location`**, **`wallet`**, **`correctionPoints`** — direct
  fields.

The profile screen consumes these directly — **no other endpoint is needed
to draw it**.

---

## Call 4 — `GET /v2/cursus/{id}/skills` (optional, currently unused)

There is also a method `ApiService.fetchCursusSkillNames(cursusId)` that
fetches the full list of skill names for a given cursus:

```http
GET https://api.intra.42.fr/v2/cursus/21/skills?page[size]=100
Authorization: Bearer <access_token>
```

**Returns:** an array of skill objects; the method maps them to `name`s.

**Failure handling:** any error → returns `[]`. This is intentional —
callers degrade gracefully (unknown skills just don't appear).

**Status:** the method exists in `ApiService` but **no view currently calls
it**. It's available for charts that want to show all possible skills, not
just the ones the user has.

---

## Summary

```
┌────────────────────────────────────────────────────────────────────┐
│                       42 intranet API                              │
├────────────────────────────────────────────────────────────────────┤
│  POST /oauth/token   ← login (code exchange)        AuthService    │
│  POST /oauth/token   ← refresh (refresh_token)      AuthService    │
│  GET  /v2/users/:login  ← profile data              ApiService     │
│  GET  /v2/cursus/:id/skills  ← (defined, unused)    ApiService     │
└────────────────────────────────────────────────────────────────────┘
```

- **Auth** uses `/oauth/token` twice — once for initial code exchange, then
  silently whenever the access token nears expiry.
- **Data** the user actually sees comes from a **single** call:
  `GET /v2/users/:login`. Everything on `ProfileView` — name, avatar, level,
  wallet, skills, projects, campus — is parsed from that one JSON document.
- All data calls carry `Authorization: Bearer <token>` and a 15 s timeout.
- All failures are mapped to typed exceptions (`UserNotFoundException`,
  `NetworkException`, `ApiException`, `AuthException`) that the UI shows in
  its red error box.

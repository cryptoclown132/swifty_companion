# Token Refresh — How It Works

How the app keeps a 42 API session alive without making the user log in
again. All of this lives in `swifty_flutter/lib/services/auth_service.dart`.

## The problem it solves

42's `access_token` is short-lived (it expires, typically after ~2 hours).
After that, any API call returns `401 Unauthorized`. Logging in again every
two hours would be terrible UX — so 42 also issues a long-lived
`refresh_token` that can be traded for a **new** `access_token` silently, with
no user interaction.

The app's job: detect that the access token is stale and swap it
automatically, transparently, before each request.

## The three stored values

When login (or a refresh) succeeds, `_storeTokens()` writes three values into
`flutter_secure_storage` (encrypted, survives app restarts):

| Key | Meaning |
|---|---|
| `access_token` | Sent as `Bearer` on every API call. Short-lived. |
| `refresh_token` | Traded for a new access token. Long-lived. |
| `expires_at` | ISO-8601 timestamp — *when* the access token dies. |

`expires_at` is the key to the whole mechanism: it lets the app know a token
is stale **without** first making a failing API call.

---

## Step 1 — Every request goes through `getValidToken()`

`ApiService` never reads the stored token directly. Before each HTTP call it
asks `AuthService.getValidToken()` for a token it can trust:

```dart
// inside ApiService.fetchUser()
final token = await AuthService.instance.getValidToken();
```

So `getValidToken()` is the single gatekeeper — refresh logic lives in exactly
one place.

## Step 2 — `getValidToken()` decides: reuse or refresh

```dart
Future<String> getValidToken() async {
  final accessToken  = await _storage.read(key: _keyAccessToken);
  final expiresAtRaw = await _storage.read(key: _keyExpiresAt);

  if (accessToken != null && expiresAtRaw != null) {
    final expiresAt = DateTime.parse(expiresAtRaw);
    // Token still valid (with a 30 s safety buffer)
    if (DateTime.now().isBefore(expiresAt.subtract(const Duration(seconds: 30)))) {
      return accessToken;          // ── fast path: reuse ──
    }
  }

  return _refreshToken();          // ── slow path: refresh ──
}
```

Two outcomes:

- **Fast path (reuse)** — there *is* an access token, and *now* is earlier
  than `expiresAt` minus 30 seconds. The stored token is returned as-is. No
  network call.
- **Slow path (refresh)** — the token is missing, expired, or within 30 s of
  expiring → fall through to `_refreshToken()`.

### Why the 30-second buffer?

`expiresAt.subtract(Duration(seconds: 30))` refreshes the token *slightly
early*. If the app used the token right up to the exact expiry moment, a
request could leave the device valid and arrive at 42's server already
expired (clock skew + network latency) → a `401`. Refreshing 30 s early
removes that race.

## Step 3 — `_refreshToken()` trades the refresh token

```dart
Future<String> _refreshToken() async {
  final refreshToken = await _storage.read(key: _keyRefreshToken);
  if (refreshToken == null) {
    throw const AuthException('No refresh token — user must log in again.');
  }

  try {
    final result = await _appAuth.token(
      TokenRequest(
        _clientId, _redirectUrl,
        clientSecret: _clientSecret,
        refreshToken: refreshToken,
        serviceConfiguration: const AuthorizationServiceConfiguration(
          authorizationEndpoint: _authorizationEndpoint,
          tokenEndpoint:         _tokenEndpoint,
        ),
      ),
    );

    if (result?.accessToken == null) {
      throw const AuthException('Refresh returned no access token.');
    }

    await _storeTokens(
      result!.accessToken,
      result.refreshToken ?? refreshToken,   // keep old one if none returned
      result.accessTokenExpirationDateTime,
    );

    return result.accessToken!;
  } on AuthException {
    rethrow;
  } catch (e) {
    await logout();                          // wipe tokens
    throw AuthException('Session expired. Please log in again. ($e)');
  }
}
```

What happens here:

1. **No refresh token?** → throw immediately. There is nothing to refresh
   with; the user must log in again.
2. **Call the token endpoint** — `flutter_appauth`'s `_appAuth.token()` POSTs
   a `grant_type=refresh_token` request to `https://api.intra.42.fr/oauth/token`
   with the `refresh_token`, `client_id`, and `client_secret`. (This is the
   same endpoint the *initial* login uses for code exchange — only the grant
   type differs.)
3. **No access token back?** → treat as failure, throw.
4. **Persist the new tokens** via `_storeTokens()`:
   - the new `access_token`,
   - the new `refresh_token` **or** the old one if 42 didn't send a new one
     (`result.refreshToken ?? refreshToken`),
   - the new `expires_at`.
5. **Return** the fresh access token to `getValidToken()`, which returns it to
   `ApiService` — the original request proceeds as if nothing happened.

## Step 4 — When refresh fails

If the token endpoint call throws (refresh token revoked, expired, network
error, bad client secret…), the `catch` block:

1. Calls `logout()` → `_storage.deleteAll()` wipes **all** tokens.
2. Throws `AuthException('Session expired. Please log in again.')`.

Wiping the tokens matters: the *next* app launch, `_StartupRouter` sees no
`access_token`, `isLoggedIn()` returns `false`, and the user is routed to
`LoginView`. A failed refresh cleanly degrades into "please log in again"
instead of leaving the app in a broken half-authenticated state.

The `on AuthException { rethrow; }` line ensures the deliberate throws from
steps 1 and 3 are *not* caught by the generic `catch` — they pass straight
through without triggering an unnecessary `logout()`.

---

## Where the error surfaces

The `AuthException` from a failed refresh travels up:

```
_refreshToken()  ──throws──▶  getValidToken()  ──▶  ApiService.fetchUser()
        ──▶  UserNotifier.searchUser()  ──▶  state = AsyncError(...)
        ──▶  SearchView shows the red error box
```

So a dead session during a search shows up as a normal red error message —
"Session expired. Please log in again." — and the wiped tokens send the user
back to login on the next launch.

## Decision flow

```
        getValidToken()
              │
   read access_token + expires_at
              │
        ┌─────┴──────┐
   token present      missing /
   AND now < expiry   expired /
   minus 30s          near expiry
        │                  │
        ▼                  ▼
   return stored      _refreshToken()
   access token             │
   (no network)      refresh_token present?
                        ┌───┴────┐
                       no        yes
                        │         │
            y         │
                            ┌─────┴──────┐
                         success      failure
                            │            │
                            ▼            ▼
                   _storeTokens()   logout() + throw
                   return new       "Session expired"
                   access token
```

## Key takeaways

- **One gatekeeper** — every API request calls `getValidToken()`; refresh
  logic exists in exactly one place.
- **Proactive, not reactive** — the app refreshes based on the stored
  `expires_at` *before* a request, rather than waiting for a `401` and
  retrying.
- **30-second buffer** — refreshing slightly early avoids a clock-skew race.
- **Refresh token rotation is handled** — if 42 returns a new refresh token
  it's saved; if not, the old one is kept.
- **Failure is clean** — a dead refresh wipes all tokens, so the app falls
  back to the login screen instead of getting stuck.

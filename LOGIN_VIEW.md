# LoginView — How the 42 Login Works

A deep dive into `LoginView` and every piece of code it connects to: the
button tap, the OAuth2 redirect to 42, token storage, and the hand-off to
`SearchView`. File paths are under `swifty_flutter/`.

## The cast

| Piece | File | Role |
|---|---|---|
| `LoginView` | `lib/views/login_view.dart` | The screen + the button |
| `AuthService` | `lib/services/auth_service.dart` | OAuth2 logic + token storage |
| `flutter_appauth` | package | Opens the 42 page, does the OAuth dance |
| `flutter_secure_storage` | package | Persists tokens encrypted on-device |
| URL scheme | `ios/Runner/Info.plist` | Lets 42 redirect *back into the app* |
| `_StartupRouter` | `lib/main.dart` | Sends you here (or skips you) on launch |

---

## 1. The screen itself

`LoginView` is a `StatefulWidget`. Its state holds just two fields:

```dart
bool _isLoading = false;   // true while the OAuth flow is in progress
String? _error;            // non-null when login failed → red error box
```

The UI is a centered column: the 42 logo, a title, and one
`FilledButton.icon`. The button:

- shows a spinner + "Connecting…" when `_isLoading` is true,
- shows a login icon + "Login with 42 Intranet" otherwise,
- is disabled (`onPressed: null`) while loading so it can't be double-tapped.

Below the button, an error `Container` is rendered **only if `_error != null`**.

## 2. The button tap — `_login()`

Tapping the button calls `_login()` (`login_view.dart:22`). Step by step:

```dart
Future<void> _login() async {
  setState(() { _isLoading = true; _error = null; });   // 1. enter loading

  try {
    await AuthService.instance.login();                 // 2. do the OAuth flow

    if (!mounted) return;                               // 3. widget still alive?
    Navigator.of(context).pushReplacement(              // 4. go to SearchView
      MaterialPageRoute(builder: (_) => const SearchView()),
    );
  } on AuthException catch (e) {
    setState(() => _error = e.message);                 // 5a. known failure
  } catch (e) {
    setState(() => _error = 'Unexpected error: $e');    // 5b. anything else
  } finally {
    if (mounted) setState(() => _isLoading = false);    // 6. leave loading
  }
}
```

1. **Enter loading** — clears any old error, spins the button.
2. **Run the flow** — `AuthService.instance.login()` (singleton; see §3). This
   is the `await` that opens 42 and waits for the whole exchange to finish.
3. **`mounted` guard** — the OAuth flow takes seconds; if the screen was
   disposed meanwhile, stop (using `context` after dispose would crash).
4. **Navigate** — `pushReplacement` swaps `LoginView` for `SearchView`, so the
   back gesture can't return to the login screen.
5. **Errors** — an `AuthException` (expected, e.g. wrong secret, user
   cancelled) shows its `.message`; any other error shows a generic line.
6. **`finally`** — always stop the spinner, whether it succeeded or failed.

## 3. The OAuth flow — `AuthService.login()`

`AuthService` is a singleton (`AuthService.instance`). `login()`
(`auth_service.dart:40`) drives `flutter_appauth`:

```dart
final result = await _appAuth.authorizeAndExchangeCode(
  AuthorizationTokenRequest(
    clientId,                                  // from .env: CLIENT_ID
    _redirectUrl,                              // 'swiftycompanion://callback'
    clientSecret: _clientSecret,               // from .env: CLIENT_SECRET
    serviceConfiguration: const AuthorizationServiceConfiguration(
      authorizationEndpoint: 'https://api.intra.42.fr/oauth/authorize',
      tokenEndpoint:         'https://api.intra.42.fr/oauth/token',
    ),
    scopes: ['public'],
    preferEphemeralSession: true,              // don't reuse Safari cookies
  ),
);
```

`authorizeAndExchangeCode()` performs **two HTTP steps in one call**:

### 3a. Authorization — the redirect *to* 42

- `flutter_appauth` opens a secure in-app browser at the **authorize
  endpoint**, passing `client_id`, `redirect_uri`, and `scope`.
- The user sees the real **42 intranet login page**, signs in, and approves.
- 42 redirects to `swiftycompanion://callback?code=...` — a **custom URL
  scheme**, not a website.

### 3b. The redirect *back* — custom URL scheme

iOS only re-opens the app from that `swiftycompanion://` URL because the
scheme is registered in `ios/Runner/Info.plist`:

```xml
<key>CFBundleURLTypes</key>
<array>
  <dict>
    <key>CFBundleURLSchemes</key>
    <array><string>swiftycompanion</string></array>
  </dict>
</array>
```

Without this entry, 42's redirect would fail and the app would never get the
code. The scheme (`swiftycompanion`) must match the `_redirectUrl` constant.

### 3c. Token exchange

- `flutter_appauth` takes the `code` from the callback URL and POSTs it —
  together with `client_id` and `client_secret` — to the **token endpoint**.
- 42 returns an `access_token`, a `refresh_token`, and an expiry timestamp.
- If `client_secret` is wrong, this step returns HTTP 401 `invalid_client`
  (authorization in 3a still succeeds, because it never checks the secret).

## 4. Storing the tokens

On success, `login()` calls `_storeTokens()` (`auth_service.dart:154`), which
writes three values into `flutter_secure_storage` (encrypted Keychain on iOS):

| Key | Value |
|---|---|
| `access_token` | used as `Bearer` on every API call |
| `refresh_token` | used to silently get a new access token |
| `expires_at` | ISO-8601 timestamp; checked before each request |

Persisting here is what makes the login **survive app restarts**.

## 5. Failure path

Anything that goes wrong inside `login()` is wrapped:

```dart
} on AuthException {
  rethrow;                                   // already friendly → pass through
} catch (e) {
  throw AuthException('Login failed: $e');    // wrap raw errors
}
```

So `LoginView` always receives an `AuthException`, reads its `.message`, and
shows it in the red box. Examples: `Login was cancelled.`,
`CLIENT_ID is not set in .env`, `Login failed: ... invalid_client ...`.

## 6. The redirect to SearchView

When `login()` returns without throwing:

1. Tokens are now in secure storage.
2. `_login()` runs `Navigator.pushReplacement(... SearchView())`.
3. `pushReplacement` (not `push`) **removes `LoginView` from the stack** — the
   user can't swipe back to a login screen they've already passed.

## 7. The next launch — skipping login entirely

This is the other half of the connection. On the *next* app start,
`_StartupRouter` (`main.dart`) calls `AuthService.isLoggedIn()`:

```dart
Future<bool> isLoggedIn() async {
  final token = await _storage.read(key: 'access_token');
  return token != null;
}
```

- **Token exists** → `_StartupRouter` shows `SearchView` directly —
  `LoginView` is never built.
- **No token** → `_StartupRouter` shows `LoginView` — back to §1.

`logout()` (called from `SearchView`) does the reverse: `_storage.deleteAll()`
wipes the tokens, so the *following* launch lands on `LoginView` again.

---

## Full sequence

```
LoginView
  │  user taps "Login with 42 Intranet"
  ▼
_login()  ──────────────▶  AuthService.login()
                                 │
                                 ▼
                    flutter_appauth.authorizeAndExchangeCode()
                                 │
        ┌────────────────────────┼────────────────────────┐
        ▼                        ▼                        ▼
  open 42 login          user signs in           42 redirects to
  (authorize EP)         & approves              swiftycompanion://callback
                                                          │
                                                          ▼
                                       exchange code → tokens (token EP)
                                                          │
                                                          ▼
                                       _storeTokens() → secure storage
                                 │
        success ◀────────────────┘────────────────▶ failure
        │                                            │
        ▼                                            ▼
  pushReplacement(SearchView)                  setState(_error) → red box
```

## Key takeaways

- `LoginView` itself is thin — it only manages a button, a spinner, and an
  error string. **All real work is delegated to `AuthService`.**
- The **custom URL scheme in `Info.plist`** is the bridge that lets 42 hand
  control back to the app — it must match `swiftycompanion://callback`.
- `pushReplacement` (not `push`) is what makes login a one-way door.
- Token persistence + `_StartupRouter` mean login happens **once**, not every
  launch.

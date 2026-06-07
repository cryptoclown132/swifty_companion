# Bug Report — Swifty Companion

A code review of `swifty_flutter/lib/**` looking for crashes, broken flows,
edge cases, and design issues. Items are grouped by severity. Each entry
points to a concrete file:line and explains the trigger.

Conventions: 🔴 critical · 🟠 high · 🟡 medium · 🟢 low.

---

## 🔴 Critical — will crash or break the app

### B-1. `User.fromJson` crashes on any malformed project

**File:** `lib/models/user.dart:177-181` (and `Project.fromJson` at line 41-48).

```dart
final List<Project> projects =
    (json['projects_users'] as List<dynamic>? ?? [])
        .map((p) => Project.fromJson(p as Map<String, dynamic>))   // parses ALL
        .where((p) => p.isCompleted)                                // then filters
        .toList();
```

Projects are parsed **before** they're filtered. If any entry in
`projects_users` (even one we don't care about) has:

- `json['project']` missing or `null` → `NoSuchMethodError` on `['name']`;
- `json['project']['name']` not a String → `TypeError`;
- `json['status']` missing → `TypeError on null as String`.

The whole `User.fromJson` throws, `fetchUser` re-throws as
`ApiException('Could not parse user data: …')` and the search appears
broken for that user — even though the *finished* projects might all be
valid.

**Fix:** filter first, then parse; and harden `Project.fromJson` with `?` /
defaults.

### B-2. `Skill.fromJson` crashes on null level or name

**File:** `lib/models/user.dart:14-21`.

```dart
final level = (json['level'] as num).toDouble();       // null → crash
return Skill(name: json['name'] as String, ...);       // null → crash
```

Same failure pattern as B-1: one bad skill = the whole user fetch fails.
Defensive parsing (`(json['level'] as num?)?.toDouble() ?? 0`) would avoid
this.

### B-3. `ProfileView` dereferences user with `!`

**File:** `lib/views/profile_view.dart:46`.

```dart
final user = ref.watch(userProvider).value!;
```

If `userProvider` is ever `AsyncData(null)`, `AsyncLoading`, or `AsyncError`
while `ProfileView` is on screen, the `!` throws. Current navigation path
keeps this safe, but it's fragile — any future code that calls
`userProvider.notifier.clear()` while the view is mounted (e.g. a
session-expired error during a refresh) crashes the view.

**Fix:** `state.when(data: …, loading: …, error: …)` or a guard with
`Navigator.pop`.

### B-4. Stale `expires_at` after a refresh that doesn't return one

**File:** `lib/services/auth_service.dart:154-168`.

```dart
if (expiresAt != null) {
  await _storage.write(key: _keyExpiresAt, value: expiresAt.toIso8601String());
}
```

`_storeTokens` only writes `expires_at` when the new value is non-null. If a
refresh succeeds but the response lacks `expires_in`, the **old** expiry
timestamp stays in storage. On the next call, `getValidToken` sees a stale
(already-passed) expiry, refreshes again, gets another token without
expiry, refreshes again… potentially every API call triggers a refresh.

**Fix:** clear the old `expires_at` before writing, or compute a default
expiry from `DateTime.now() + Duration(hours: 2)`.

---

## 🟠 High — security / broken flows

### B-5. `CLIENT_SECRET` ships inside the app bundle

**File:** `pubspec.yaml:69-72` (`.env` declared as a Flutter asset).

The OAuth client secret is bundled with the IPA/APK. Anyone who downloads
the app can extract it (unzip the IPA, read `flutter_assets/.env`). 42 OAuth
apps are confidential clients; their secret should not live on user
devices. With this secret an attacker can impersonate the app's identity to
42's API (e.g. `client_credentials` grant for the public scope, rate-limit
exhaustion).

**Fixes (any one):**
- Move the token exchange to a small backend proxy and ship only a public
  identifier in the app.
- Switch the 42 OAuth app to **PKCE without a client secret** if 42
  supports it for public clients (not currently the case at 42, so likely
  needs option 1).

### B-6. Failed refresh with `null access_token` does NOT log out

**File:** `lib/services/auth_service.dart:103-106, 145-147`.

```dart
if (result?.accessToken == null) {
  throw const AuthException('Refresh returned no access token.');   // (A)
}
…
} on AuthException {
  rethrow;                  // (B) — does NOT call logout()
}
```

The deliberate throw at (A) is an `AuthException`, and the catch (B) lets it
escape *before* the `logout()` cleanup runs. The tokens stay in storage.
Every subsequent search hits the same code path, throws the same error, and
the user is permanently stuck unable to log out from the search screen
without manual app reinstall.

**Fix:** call `logout()` before throwing in (A), or change (B) to also clear
tokens when the message is "Refresh returned no access token."

### B-7. Logout doesn't end the OAuth session at 42

**File:** `lib/services/auth_service.dart:92-94`.

```dart
Future<void> logout() async {
  await _storage.deleteAll();
}
```

Local tokens are wiped, but no `end_session` / token revocation is sent to
42. Existing tokens remain valid on the server until their natural expiry.
Mitigated by `preferEphemeralSession: true`, but still: a logged-out
device's token, if leaked, is usable for hours.

**Fix:** POST to 42's revoke endpoint (if exposed), or accept this as a
known limitation.

### B-8. Concurrent refresh race

**File:** `lib/services/auth_service.dart:69-83`.

If two parallel API calls both find the token expired, both call
`_refreshToken()` simultaneously. If 42 rotates the refresh token on use
(the spec allows it), the second call uses an already-consumed refresh
token → returns `invalid_grant` → tokens wiped → user kicked back to login.

Currently the app only makes one HTTP call at a time, so this won't fire in
practice — but the moment anything adds a parallel fetch (e.g. eager
prefetch of skill metadata via the unused `fetchCursusSkillNames`), the bug
becomes live.

**Fix:** memoize an in-flight refresh `Future` so concurrent callers await
the same one.

---

## 🟡 Medium — edge cases & UX

### B-9. Project filter operates on parsed list, ignoring non-finished entries' shape

Related to B-1: even if B-1 is fixed by guarded parsing, a finished project
without a name or `validated?` boolean still ends up in the list with
suspect data (e.g. `validated == false` because of the `== true` test,
which silently coerces null/non-bool to false).

### B-10. `flutter test` fails — stale template test

**File:** `test/widget_test.dart`.

```
Error: Couldn't find constructor 'MyApp'.
    await tester.pumpWidget(const MyApp());
```

The default Flutter counter-app test was never updated to reference
`SwiftyCompanionApp`. CI / `flutter test` is broken.

### B-11. Search trigger is keyboard "Search" but form not revalidated on tap-Search

Tapping the `FilledButton` validates via `_formKey.currentState?.validate()`.
Submitting via the keyboard's `Search` action calls `_search()` which does
the same thing — fine. But the field's `onChanged` doesn't clear stale
error UI from a previous search; users see "User not found" until they
re-submit. Minor UX.

### B-12. `ProfileView` keeps stale filter/search when navigating to a new user

**File:** `lib/views/profile_view.dart:27-28`.

If you search user A → push profile, swipe back, search user B → push
profile, the `_ProjectFilter` and `_search` local state are reset because
`ProfileView` is a new instance. That's actually correct. But because
`SearchView` calls `clear()` *after the pop completes*, a brief
`AsyncData(null)` window exists where if the new push happened during the
same frame, B-3 could trigger.

### B-13. Hardcoded campus coordinates can drift

**File:** `lib/models/user.dart:110-154`.

Adding a new 42 campus requires editing the source. The fallback (no globe
shown) is graceful, but the list will get stale.

### B-14. No retry / backoff on transient `NetworkException`

**File:** `lib/services/api_service.dart:86-90`.

A momentary loss of cellular → user must re-tap Search. No exponential
backoff or auto-retry.

### B-15. 15-second HTTP timeout is aggressive on cellular

**File:** `lib/services/api_service.dart:41`.

`static const _timeout = Duration(seconds: 15);` — on a poor connection a
legitimate request will time out and surface as a `NetworkException` even
though it would have succeeded.

### B-16. Logging out mid-search shows a confusing error

**File:** `lib/views/search_view.dart:49-55`.

If a search is in flight and the user taps Logout, tokens are deleted; the
in-flight `fetchUser` then fails (401 or unauthorized), showing a red
error on a screen that's about to navigate away. Cosmetic.

### B-17. `_isLoading` set after `pushReplacement` in `LoginView._login`

**File:** `lib/views/login_view.dart:39-41`.

The `finally` block runs `setState(_isLoading = false)` after
`pushReplacement`. The `if (mounted)` guard protects against the crash, but
the flag toggling on a widget that's already been replaced is wasted work.
Harmless.

### B-18. `isLoggedIn()` is naive

**File:** `lib/services/auth_service.dart:86-89`.

```dart
final token = await _storage.read(key: 'access_token');
return token != null;
```

A stale token without a refresh token (e.g. partial storage write after a
crash) is treated as "logged in". `_StartupRouter` sends the user to
`SearchView`; the first request fails; they're bounced back to login. Works
*eventually*, but the startup feels broken.

**Fix:** also verify a refresh token is present (or an unexpired access
token).

---

## 🟢 Low — style / maintenance

### B-19. Pre-existing analyzer warnings

`flutter analyze` reports 23 info-level issues:
- `surfaceVariant` deprecated in `widgets/skill_card.dart` and
  `widgets/user_header.dart` (3 occurrences).
- `unnecessary_underscores` in `widgets/user_header.dart` (9 occurrences).

None block compilation.

### B-20. iOS deployment target mismatch in Pods

Build log shows several Pods set `IPHONEOS_DEPLOYMENT_TARGET=9.0` while the
supported range is 12.0+:

- `flutter_appauth-flutter_appauth_privacy`
- `flutter_secure_storage-flutter_secure_storage`
- `AppAuth-AppAuthCore_Privacy`, `AppAuth`

Warnings only today; future Xcode versions may turn these into errors.

### B-21. `fetchCursusSkillNames` is dead code

**File:** `lib/services/api_service.dart:46-68`.

The method exists but no view calls it. It also swallows all errors
silently (`catch (_)`). Either wire it up or delete it.

### B-22. `Logo42` colour and animation duplication

(Not investigated in detail; brief look at file sizes suggests
`skill_radar_chart.dart` (547 lines) and `skill_bubble_chart.dart` (595
lines) duplicate substantial logic.)

### B-23. Logout button only on SearchView

**File:** `lib/views/search_view.dart:67-71`.

Users on `ProfileView` have to navigate back to log out. Tiny UX issue.

### B-24. `ScrambleText` `_tick` calls `setState` after possible dispose

**File:** `lib/widgets/scramble_text.dart:71-95`.

The ticker is cancelled in `dispose()`, but if a `_tick` is already running
when `dispose` fires (e.g. during a frame), it could call `setState` on an
unmounted widget. Wrapping the body in `if (!mounted) return;` would close
the window.

### B-25. `Project.grade` is a `String?` produced via `toString()`

**File:** `lib/models/user.dart:45`.

```dart
grade: json['final_mark']?.toString(),
```

A `final_mark` of `0` (integer zero — a legitimate failing grade) renders
as `"0"` and **is** displayed in `ProjectTile` because the `if (grade !=
null)` guard passes. Probably intended, but worth noting that "no grade
yet" and "graded 0" are indistinguishable from the integer side.

### B-26. `Project.fromJson` boolean coercion

**File:** `lib/models/user.dart:46`.

```dart
validated: json['validated?'] == true,
```

Any non-`true` value (including `null`, `false`, `0`, `1`, strings) becomes
`false`. Tolerant — possibly too tolerant; an unexpected schema change
silently flips projects to "failed".

---

## Summary table

| Severity | Count | Headline |
|---|---|---|
| 🔴 Critical | 4 | Parser crashes (B-1, B-2), unsafe `!` (B-3), stale expiry (B-4) |
| 🟠 High | 4 | Bundled secret (B-5), stuck-state on refresh (B-6), no revoke (B-7), refresh race (B-8) |
| 🟡 Medium | 10 | UX, broken test, hardcoded data, timeouts |
| 🟢 Low | 8 | Lints, dead code, cosmetics |

## What I'd fix first

1. **B-1 / B-2** — guarded JSON parsing. Currently any 42 user with an
   unusual project will appear broken.
2. **B-4** — store an `expires_at` even when 42 omits it; otherwise
   refresh-loops can wear out the refresh token.
3. **B-5** — move the OAuth secret off the device. Most important from a
   security standpoint, though it's a structural change.
4. **B-6** — make the "no access token in refresh response" path call
   `logout()` so the user can actually recover.
5. **B-10** — repair `widget_test.dart` so CI works again.

Everything else is incremental hardening.

// lib/services/auth_service.dart
//
// Handles the 42 OAuth2 Authorization Code flow using flutter_appauth.
// Tokens are persisted in flutter_secure_storage so the user stays logged in
// across app restarts. The access token is refreshed automatically when it
// expires (covers the bonus requirement).

import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AuthException implements Exception {
  final String message;
  const AuthException(this.message);
  @override
  String toString() => 'AuthException: $message';
}

class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  final _appAuth = const FlutterAppAuth();
  final _storage = const FlutterSecureStorage();

  // Storage keys
  static const _keyAccessToken  = 'access_token';
  static const _keyRefreshToken = 'refresh_token';
  static const _keyExpiresAt    = 'expires_at'; // ISO-8601 string

  // 42 OAuth2 endpoints
  static const _authorizationEndpoint = 'https://api.intra.42.fr/oauth/authorize';
  static const _tokenEndpoint         = 'https://api.intra.42.fr/oauth/token';
  static const _redirectUrl           = 'swiftycompanion://callback';

  // ── Public interface ────────────────────────────────────────────────────────

  /// Opens the 42 login page in the browser, waits for the user to authenticate,
  /// then stores the returned tokens. Throws [AuthException] on failure.
  Future<void> login() async {
    final clientId = _clientId;

    try {
      final result = await _appAuth.authorizeAndExchangeCode(
        AuthorizationTokenRequest(
          clientId,
          _redirectUrl,
          clientSecret: _clientSecret,
          serviceConfiguration: const AuthorizationServiceConfiguration(
            authorizationEndpoint: _authorizationEndpoint,
            tokenEndpoint: _tokenEndpoint,
          ),
          scopes: ['public'],
          preferEphemeralSession: true,
        ),
      );

      if (result == null) throw const AuthException('Login was cancelled.');
      await _storeTokens(result.accessToken, result.refreshToken, result.accessTokenExpirationDateTime);
    } on AuthException {
      rethrow;
    } catch (e) {
      throw AuthException('Login failed: $e');
    }
  }

  /// Returns a valid access token. Refreshes silently if expired.
  /// Call this before every API request.
  Future<String> getValidToken() async {
    final accessToken  = await _storage.read(key: _keyAccessToken);
    final expiresAtRaw = await _storage.read(key: _keyExpiresAt);

    if (accessToken != null && expiresAtRaw != null) {
      final expiresAt = DateTime.parse(expiresAtRaw);
      // Token still valid (with 30 s buffer)
      if (DateTime.now().isBefore(expiresAt.subtract(const Duration(seconds: 30)))) {
        return accessToken;
      }
    }

    // Try to refresh
    return _refreshToken();
  }

  /// Whether the user has previously logged in (tokens exist in storage).
  Future<bool> isLoggedIn() async {
    final token = await _storage.read(key: _keyAccessToken);
    return token != null;
  }

  /// Clears all stored tokens (logout).
  Future<void> logout() async {
    await _storage.deleteAll();
  }

  // ── Private helpers ─────────────────────────────────────────────────────────

  String get _clientId {
    final id = dotenv.env['CLIENT_ID'];
    if (id == null || id.isEmpty || id == 'your_client_id_here') {
      throw const AuthException('CLIENT_ID is not set in .env');
    }
    return id;
  }

  String get _clientSecret {
    final secret = dotenv.env['CLIENT_SECRET'];
    if (secret == null || secret.isEmpty || secret == 'your_client_secret_here') {
      throw const AuthException('CLIENT_SECRET is not set in .env');
    }
    return secret;
  }

  Future<String> _refreshToken() async {
    final refreshToken = await _storage.read(key: _keyRefreshToken);
    if (refreshToken == null) {
      throw const AuthException('No refresh token — user must log in again.');
    }

    try {
      final result = await _appAuth.token(
        TokenRequest(
          _clientId,
          _redirectUrl,
          clientSecret: _clientSecret,
          refreshToken: refreshToken,
          serviceConfiguration: const AuthorizationServiceConfiguration(
            authorizationEndpoint: _authorizationEndpoint,
            tokenEndpoint: _tokenEndpoint,
          ),
        ),
      );

      if (result?.accessToken == null) {
        throw const AuthException('Refresh returned no access token.');
      }

      await _storeTokens(
        result!.accessToken,
        result.refreshToken ?? refreshToken, // keep old refresh token if none returned
        result.accessTokenExpirationDateTime,
      );

      return result.accessToken!;
    } on AuthException {
      rethrow;
    } catch (e) {
      // Refresh failed — force re-login
      await logout();
      throw AuthException('Session expired. Please log in again. ($e)');
    }
  }

  Future<void> _storeTokens(
    String? accessToken,
    String? refreshToken,
    DateTime? expiresAt,
  ) async {
    if (accessToken != null) {
      await _storage.write(key: _keyAccessToken, value: accessToken);
    }
    if (refreshToken != null) {
      await _storage.write(key: _keyRefreshToken, value: refreshToken);
    }
    if (expiresAt != null) {
      await _storage.write(key: _keyExpiresAt, value: expiresAt.toIso8601String());
    }
  }
}
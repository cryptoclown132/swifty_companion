// lib/services/api_service.dart

import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

import 'auth_service.dart';
import '../../models/user.dart';

// ── Exceptions ────────────────────────────────────────────────────────────────

class UserNotFoundException implements Exception {
  final String login;
  const UserNotFoundException(this.login);
  @override
  String toString() => '"$login" was not found on the 42 intranet.';
}

class NetworkException implements Exception {
  final String message;
  const NetworkException(this.message);
  @override
  String toString() => 'Network error: $message';
}

class ApiException implements Exception {
  final int? statusCode;
  final String message;
  const ApiException(this.message, {this.statusCode});
  @override
  String toString() => 'API error ${statusCode ?? ''}: $message';
}

// ── Service ───────────────────────────────────────────────────────────────────

class ApiService {
  ApiService._();
  static final ApiService instance = ApiService._();

  static const _baseUrl = 'https://api.intra.42.fr/v2';
  static const _timeout = Duration(seconds: 15);

  /// Returns all skill names for [cursusId] (e.g. 21 = main 42 cursus).
  /// Returns an empty list on any non-fatal error so callers can degrade
  /// gracefully (unknown skills simply won't appear in the chart).
  Future<List<String>> fetchCursusSkillNames(int cursusId) async {
    final token = await AuthService.instance.getValidToken();

    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/cursus/$cursusId/skills?page[size]=100'),
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      ).timeout(_timeout);

      if (response.statusCode != 200) return [];

      final data = jsonDecode(response.body) as List<dynamic>;
      return data
          .map((s) => s['name'] as String? ?? '')
          .where((n) => n.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Fetches a 42 user by login.
  ///
  /// Throws [UserNotFoundException], [NetworkException], [ApiException],
  /// or [AuthException].
  Future<User> fetchUser(String login) async {
    final token = await AuthService.instance.getValidToken();

    late http.Response response;
    try {
      response = await http.get(
        Uri.parse('$_baseUrl/users/${Uri.encodeComponent(login.trim())}'),
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      ).timeout(_timeout);
    } on SocketException {
      throw const NetworkException('No internet connection.');
    } catch (e) {
      throw NetworkException('Request failed: $e');
    }

    switch (response.statusCode) {
      case 200:
        try {
          return User.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
        } catch (e) {
          throw ApiException('Could not parse user data: $e');
        }
      case 401:
        throw const ApiException('Unauthorized.', statusCode: 401);
      case 404:
        throw UserNotFoundException(login);
      case 429:
        throw const ApiException('Rate limit reached. Try again shortly.', statusCode: 429);
      default:
        throw ApiException('Unexpected error.', statusCode: response.statusCode);
    }
  }
}
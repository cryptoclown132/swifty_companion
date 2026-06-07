// lib/providers/user_notifier.dart
//
// Sits between the UI and the services.
// Holds the currently-searched user as an AsyncValue<User?> — a single type
// that unifies the loading / error / data states (no stale flag combinations).

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/user.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart'; // AuthException lives here

class UserNotifier extends AsyncNotifier<User?> {
  /// No user is loaded until the first search runs.
  @override
  Future<User?> build() async => null;

  /// Fetches a user by login and updates [state].
  Future<void> searchUser(String login) async {
    if (login.trim().isEmpty) {
      state = AsyncError('Please enter a login.', StackTrace.current);
      return;
    }

    state = const AsyncLoading();

    try {
      final user = await ApiService.instance.fetchUser(login.trim());
      final sorted = [...user.skills]..sort((a, b) => a.name.compareTo(b.name));
      state = AsyncData(user.copyWith(skills: sorted));
    } on UserNotFoundException catch (e) {
      state = AsyncError(e.toString(), StackTrace.current);
    } on NetworkException catch (e) {
      state = AsyncError(e.toString(), StackTrace.current);
    } on AuthException catch (e) {
      state = AsyncError(e.toString(), StackTrace.current);
    } on ApiException catch (e) {
      state = AsyncError(e.toString(), StackTrace.current);
    } catch (_) {
      state = AsyncError(
        'Something went wrong. Please try again.',
        StackTrace.current,
      );
    }
  }

  /// Resets to an empty state so a new search starts fresh.
  void clear() => state = const AsyncData(null);
}

final userProvider =
    AsyncNotifierProvider<UserNotifier, User?>(UserNotifier.new);

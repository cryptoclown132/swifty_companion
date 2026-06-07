// lib/views/search_view.dart
//
// View 2 — Search screen. The user types a 42 login and hits search.
// On success, navigates to ProfileView. On error, shows an inline message.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/user_notifier.dart';
import '../services/auth_service.dart';
import '../widgets/logo_42.dart';
import 'login_view.dart';
import 'profile_view.dart';

class SearchView extends ConsumerStatefulWidget {
  const SearchView({super.key});

  @override
  ConsumerState<SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends ConsumerState<SearchView> {
  final _controller = TextEditingController();
  final _formKey    = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();

    await ref.read(userProvider.notifier).searchUser(_controller.text);

    if (!mounted) return;

    if (ref.read(userProvider).value != null) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ProfileView()),
      );
      // Clear the result when we come back so a new search starts fresh
      ref.read(userProvider.notifier).clear();
    }
  }

  Future<void> _logout() async {
    await AuthService.instance.logout();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const LoginView()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme        = Theme.of(context);
    final userState    = ref.watch(userProvider);
    final isLoading    = userState.isLoading;
    final errorMessage = userState.hasError ? userState.error.toString() : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Swifty Companion'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Log out',
            onPressed: _logout,
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Logo42(size: 72, color: theme.colorScheme.primary),
                ),
                const SizedBox(height: 20),
                Text(
                  'Search a student',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 32),

                // ── Text field ────────────────────────────────────────────────
                TextFormField(
                  controller: _controller,
                  enabled: !isLoading,
                  textInputAction: TextInputAction.search,
                  autocorrect: false,
                  onFieldSubmitted: (_) => _search(),
                  decoration: InputDecoration(
                    hintText: 'Enter a 42 login…',
                    prefixIcon: const Icon(Icons.search),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Please enter a login.';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 16),

                // ── Search button ─────────────────────────────────────────────
                FilledButton(
                  onPressed: isLoading ? null : _search,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Text(
                          'Search',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                ),

                // ── Error message ─────────────────────────────────────────────
                if (errorMessage != null) ...[
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline,
                            color: theme.colorScheme.onErrorContainer),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            errorMessage,
                            style: TextStyle(
                                color: theme.colorScheme.onErrorContainer),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
// lib/views/profile_view.dart
//
// View 3 — Displays everything about the found user.
// Reads the User from userProvider (already fetched by SearchView).
// The AppBar back button navigates back to SearchView automatically.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/user.dart';
import '../providers/user_notifier.dart';
import '../widgets/user_header.dart';
import '../widgets/info_tile.dart';
import '../widgets/skill_bubble_chart.dart';
import '../widgets/project_tile.dart';
import '../widgets/campus_globe.dart';

enum _ProjectFilter { all, passed, failed }

class ProfileView extends ConsumerStatefulWidget {
  const ProfileView({super.key});

  @override
  ConsumerState<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends ConsumerState<ProfileView> {
  _ProjectFilter _filter = _ProjectFilter.all;
  String _search = '';

  List<Project> _filtered(List<Project> projects) {
    var list = projects;
    if (_filter == _ProjectFilter.passed) {
      list = list.where((p) => p.validated).toList();
    } else if (_filter == _ProjectFilter.failed) {
      list = list.where((p) => !p.validated).toList();
    }
    if (_search.isNotEmpty) {
      final q = _search.toLowerCase();
      list = list.where((p) => p.name.toLowerCase().contains(q)).toList();
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userProvider).value!;
    final theme = Theme.of(context);
    final filtered = _filtered(user.projects);

    return Scaffold(
      appBar: AppBar(
        title: Text(user.login),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Header: avatar + name + level bar ──────────────────────────
            UserHeader(user: user),

            const SizedBox(height: 28),
            _sectionDivider(theme, 'Details'),
            const SizedBox(height: 12),

            // ── Details: at least 4 fields ─────────────────────────────────
            Card(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    InfoTile(
                      icon: Icons.person,
                      label: 'Login',
                      value: user.login,
                      delay: const Duration(milliseconds: 0),
                    ),
                    const Divider(height: 20),
                    InfoTile(
                      icon: Icons.email,
                      label: 'Email',
                      value: user.email ?? 'N/A',
                      delay: const Duration(milliseconds: 120),
                    ),
                    const Divider(height: 20),
                    InfoTile(
                      icon: Icons.account_balance_wallet,
                      label: 'Wallet',
                      value: '${user.wallet} ₳',
                      delay: const Duration(milliseconds: 240),
                    ),
                    const Divider(height: 20),
                    InfoTile(
                      icon: Icons.rate_review,
                      label: 'Evaluations',
                      value: '${user.correctionPoints} pts',
                      delay: const Duration(milliseconds: 360),
                    ),
                    const Divider(height: 20),
                    InfoTile(
                      icon: Icons.location_on,
                      label: 'Location',
                      value: user.location ?? 'Not on campus',
                      delay: const Duration(milliseconds: 480),
                    ),
                    const Divider(height: 20),
                    InfoTile(
                      icon: Icons.school,
                      label: 'Campus',
                      value: user.campus ?? 'Unknown',
                      delay: const Duration(milliseconds: 600),
                    ),
                    if (user.phone != null) ...[
                      const Divider(height: 20),
                      InfoTile(
                        icon: Icons.phone,
                        label: 'Phone',
                        value: user.phone!,
                        delay: const Duration(milliseconds: 720),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),

            // ── Campus Globe ───────────────────────────────────────────────
            if (user.campusLat != null && user.campusLng != null) ...[
              _sectionDivider(theme, 'Campus Location'),
              const SizedBox(height: 12),
              Card(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                clipBehavior: Clip.antiAlias,
                child: CampusGlobe(
                  latitude: user.campusLat!,
                  longitude: user.campusLng!,
                  campusName: user.campus ?? 'Campus',
                ),
              ),
              const SizedBox(height: 24),
            ],

            // ── Skills ─────────────────────────────────────────────────────
            _sectionDivider(theme, 'Skills (${user.skills.length})'),
            const SizedBox(height: 12),

            if (user.skills.isEmpty)
              _emptyState(theme, 'No skills recorded yet.')
            else
              Card(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                child: SkillBubbleChart(skills: user.skills),
              ),

            const SizedBox(height: 24),

            // ── Projects ───────────────────────────────────────────────────
            _sectionDivider(theme, 'Projects (${user.projects.length})'),
            const SizedBox(height: 12),

            if (user.projects.isEmpty)
              _emptyState(theme, 'No completed projects yet.')
            else ...[
              // ── Filter bar ───────────────────────────────────────────────
              Row(
                children: [
                  // Search field
                  Expanded(
                    child: SizedBox(
                      height: 38,
                      child: TextField(
                        onChanged: (v) => setState(() => _search = v),
                        style: theme.textTheme.bodySmall,
                        decoration: InputDecoration(
                          hintText: 'Search projects…',
                          hintStyle: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          prefixIcon:
                              const Icon(Icons.search, size: 18),
                          prefixIconConstraints:
                              const BoxConstraints(minWidth: 36),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 0),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                                color: theme.colorScheme.outlineVariant),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                                color: theme.colorScheme.outlineVariant),
                          ),
                          isDense: true,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Filter chips
                  _filterChip(theme, 'All', _ProjectFilter.all),
                  const SizedBox(width: 4),
                  _filterChip(theme, 'Pass', _ProjectFilter.passed),
                  const SizedBox(width: 4),
                  _filterChip(theme, 'Fail', _ProjectFilter.failed),
                ],
              ),
              const SizedBox(height: 8),

              // ── Filtered count ───────────────────────────────────────────
              if (filtered.length != user.projects.length)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '${filtered.length} of ${user.projects.length} projects',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),

              // ── Project list ─────────────────────────────────────────────
              if (filtered.isEmpty)
                _emptyState(theme, 'No projects match the filter.')
              else
                Card(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: SizedBox(
                      height: filtered.length > 10
                          ? 10 * 56.0
                          : filtered.length * 56.0,
                      child: ListView.builder(
                        padding: EdgeInsets.zero,
                        itemCount: filtered.length,
                        itemExtent: 56,
                        itemBuilder: (_, i) =>
                            ProjectTile(project: filtered[i]),
                      ),
                    ),
                  ),
                ),
            ],

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(ThemeData theme, String label, _ProjectFilter value) {
    final selected = _filter == value;
    return GestureDetector(
      onTap: () => setState(() => _filter = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? theme.colorScheme.primary
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: selected
                ? theme.colorScheme.onPrimary
                : theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _sectionDivider(ThemeData theme, String title) {
    return Row(
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Divider(
            color: theme.colorScheme.outlineVariant,
          ),
        ),
      ],
    );
  }

  Widget _emptyState(ThemeData theme, String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          message,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
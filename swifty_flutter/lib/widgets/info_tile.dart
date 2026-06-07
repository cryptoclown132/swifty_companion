// lib/widgets/info_tile.dart

import 'package:flutter/material.dart';
import 'scramble_text.dart';

class InfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  /// Passed from the parent to stagger the scramble across tiles.
  final Duration delay;

  const InfoTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.delay = Duration.zero,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: 10),
        Text(
          '$label: ',
          style: theme.textTheme.bodyMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
        Expanded(
          child: ScrambleText(
            value,
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.start,
            delay: delay,
          ),
        ),
      ],
    );
  }
}

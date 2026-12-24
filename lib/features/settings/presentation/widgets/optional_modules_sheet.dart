import 'package:flutter/material.dart';

/// Flat Carbon/Bone/Ember modal bottom sheet for toggling optional modules.
class OptionalModulesSheet extends StatelessWidget {
  const OptionalModulesSheet({
    super.key,
    required this.isCodeforcesEnabled,
    required this.onToggleCodeforces,
    this.onOpenCodeforces,
  });

  static const String codeforcesEnabledKey = 'module.codeforces.enabled';

  final bool isCodeforcesEnabled;
  final ValueChanged<bool> onToggleCodeforces;
  final VoidCallback? onOpenCodeforces;

  /// Presents [OptionalModulesSheet] as a flat modal bottom sheet.
  static Future<void> show(
    BuildContext context, {
    required bool isCodeforcesEnabled,
    required ValueChanged<bool> onToggleCodeforces,
    VoidCallback? onOpenCodeforces,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: scheme.surface,
      isScrollControlled: true,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      builder: (_) => OptionalModulesSheet(
        isCodeforcesEnabled: isCodeforcesEnabled,
        onToggleCodeforces: onToggleCodeforces,
        onOpenCodeforces: onOpenCodeforces,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ColoredBox(
      color: scheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'SETTINGS',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Optional Modules',
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 18),
              Divider(height: 1, thickness: 1, color: scheme.outlineVariant),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Codeforces',
                            style: TextStyle(
                              color: scheme.onSurface,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Auto-verify accepted solves, upsolve queue, tag mastery & contests.',
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 13,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Switch(
                      key: const ValueKey(codeforcesEnabledKey),
                      value: isCodeforcesEnabled,
                      onChanged: onToggleCodeforces,
                      activeThumbColor: scheme.onPrimary,
                      activeTrackColor: scheme.primary,
                      inactiveThumbColor: scheme.onSurfaceVariant,
                      inactiveTrackColor: scheme.outlineVariant,
                      trackOutlineColor: WidgetStatePropertyAll<Color>(
                        scheme.outlineVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (isCodeforcesEnabled) ...[
                Divider(height: 1, thickness: 1, color: scheme.outlineVariant),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onOpenCodeforces,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Open Codeforces',
                              style: TextStyle(
                                color: scheme.primary,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right,
                            color: scheme.primary,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

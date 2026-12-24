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

  static const Color _bgColor = Color(0xFF141416);
  static const Color _dividerColor = Color(0xFF1E1E21);
  static const Color _titleColor = Color(0xFFF2EFE9);
  static const Color _mutedColor = Color(0xFFA3A09B);
  static const Color _accentColor = Color(0xFFF2EFE9);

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
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: _bgColor,
      isScrollControlled: true,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        side: BorderSide(color: _dividerColor),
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
    return ColoredBox(
      color: _bgColor,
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
                    color: _dividerColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'SETTINGS',
                style: TextStyle(
                  color: _mutedColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Optional Modules',
                style: TextStyle(
                  color: _titleColor,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 18),
              const Divider(height: 1, thickness: 1, color: _dividerColor),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Codeforces',
                            style: TextStyle(
                              color: _titleColor,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Auto-verify accepted solves, upsolve queue, tag mastery & contests.',
                            style: TextStyle(
                              color: _mutedColor,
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
                      activeThumbColor: _titleColor,
                      activeTrackColor: _accentColor,
                      inactiveThumbColor: _mutedColor,
                      inactiveTrackColor: _dividerColor,
                      trackOutlineColor: const WidgetStatePropertyAll<Color>(
                        _dividerColor,
                      ),
                    ),
                  ],
                ),
              ),
              if (isCodeforcesEnabled) ...[
                const Divider(height: 1, thickness: 1, color: _dividerColor),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onOpenCodeforces,
                    borderRadius: BorderRadius.circular(8),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Open Codeforces',
                              style: TextStyle(
                                color: _accentColor,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right,
                            color: _accentColor,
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

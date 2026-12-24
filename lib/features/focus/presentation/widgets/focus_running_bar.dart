import 'package:flutter/material.dart';

import '../cubit/focus_state.dart';

/// Flat minimal Keystone bar displaying the active focus countdown and actions.
class FocusRunningBar extends StatelessWidget {
  const FocusRunningBar({
    super.key,
    required this.state,
    required this.onFinish,
    required this.onAbandon,
  });

  static const Color _backgroundColor = Color(0xFF141416);
  static const Color _trackColor = Color(0xFF26262A);
  static const Color _emberColor = Color(0xFFF2EFE9);
  static const Color _primaryTextColor = Color(0xFFF4F4F5);
  static const Color _mutedTextColor = Color(0xFFA1A1AA);

  final FocusRunning state;
  final VoidCallback onFinish;
  final VoidCallback onAbandon;

  @override
  Widget build(BuildContext context) {
    final totalSeconds = state.session.plannedMinutes * 60;
    final remainingSeconds = state.remainingDuration.inSeconds.clamp(
      0,
      totalSeconds > 0 ? totalSeconds : 0,
    );
    final progress = totalSeconds > 0
        ? ((totalSeconds - remainingSeconds) / totalSeconds).clamp(0.0, 1.0)
        : 1.0;

    return Material(
      color: _backgroundColor,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LinearProgressIndicator(
            value: progress,
            minHeight: 2,
            backgroundColor: _trackColor,
            valueColor: const AlwaysStoppedAnimation<Color>(_emberColor),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  color: _emberColor,
                ),
                const SizedBox(width: 10),
                Text(
                  _formatMmSs(state.remainingDuration),
                  style: const TextStyle(
                    color: _primaryTextColor,
                    fontFamily: 'monospace',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  state.session.kind.toUpperCase(),
                  style: const TextStyle(
                    color: _mutedTextColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.0,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: onAbandon,
                  style: TextButton.styleFrom(
                    foregroundColor: _mutedTextColor,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                    ),
                  ),
                  child: const Text(
                    'End',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: onFinish,
                  style: TextButton.styleFrom(
                    backgroundColor: _emberColor,
                    foregroundColor: _primaryTextColor,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                    ),
                  ),
                  child: const Text(
                    'Finish',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _formatMmSs(Duration duration) {
    final totalSeconds = duration.isNegative ? 0 : duration.inSeconds;
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}

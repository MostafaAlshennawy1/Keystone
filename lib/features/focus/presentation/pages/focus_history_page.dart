import 'package:flutter/material.dart';

import '../../../../core/time/clock.dart';
import '../../domain/entities/focus_session.dart';
import '../../domain/repositories/focus_repository.dart';

/// Flat Carbon/Bone/Ember history view of past focus sessions grouped by day.
class FocusHistoryPage extends StatefulWidget {
  const FocusHistoryPage({
    super.key,
    required this.repository,
    this.clock,
  });

  final FocusRepository repository;
  final Clock? clock;

  @override
  State<FocusHistoryPage> createState() => _FocusHistoryPageState();
}

class _FocusHistoryPageState extends State<FocusHistoryPage> {
  static const List<String> _months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  bool _loading = true;
  String? _errorMessage;
  List<FocusSession> _sessions = const <FocusSession>[];

  Clock get _clock => widget.clock ?? const SystemClock();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    final result = await widget.repository.getAllSessions();
    if (!mounted) return;

    if (result.failure != null) {
      setState(() {
        _loading = false;
        _errorMessage = result.failure!.message;
      });
      return;
    }

    final active = (result.value ?? const <FocusSession>[])
        .where((session) => !session.isDeleted)
        .toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

    setState(() {
      _loading = false;
      _sessions = active;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bgColor = theme.scaffoldBackgroundColor;
    final hairlineBorder = theme.dividerColor;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        foregroundColor: cs.onSurface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'Focus History',
          style: TextStyle(
            color: cs.onSurface,
            fontSize: 18,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: hairlineBorder),
        ),
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hairlineBorder = theme.dividerColor;

    if (_loading) {
      return Center(
        child: CircularProgressIndicator(color: cs.primary, strokeWidth: 2),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 14),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _load,
                style: OutlinedButton.styleFrom(
                  foregroundColor: cs.onSurface,
                  side: BorderSide(color: cs.outlineVariant),
                ),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_sessions.isEmpty) {
      return Center(
        child: Text(
          'No focus sessions yet.',
          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 15),
        ),
      );
    }

    final nowLocal = _clock.now().toLocal();
    final today = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
    final weekStart = today.subtract(const Duration(days: 6));

    var weekMinutes = 0;
    var weekCount = 0;
    final grouped = <DateTime, List<FocusSession>>{};

    for (final session in _sessions) {
      final localStart = session.startedAt.toLocal();
      final dayKey = DateTime(localStart.year, localStart.month, localStart.day);
      grouped.putIfAbsent(dayKey, () => <FocusSession>[]).add(session);

      if (!dayKey.isBefore(weekStart) &&
          !dayKey.isAfter(today) &&
          session.endedAt != null &&
          session.actualMinutes > 0) {
        weekMinutes += session.actualMinutes;
        weekCount++;
      }
    }

    final sortedDays = grouped.keys.toList()..sort((a, b) => b.compareTo(a));
    final weekHours = weekMinutes ~/ 60;
    final weekRemMinutes = (weekMinutes % 60).toString().padLeft(2, '0');
    final sessionLabel = weekCount == 1 ? 'session' : 'sessions';

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
          children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: cs.surface,
            border: Border.all(color: hairlineBorder),
            borderRadius: const BorderRadius.all(Radius.circular(8)),
          ),
          child: Row(
            children: [
              Icon(Icons.timer_outlined, size: 18, color: cs.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${weekHours}h ${weekRemMinutes}m this week \u00B7 $weekCount $sessionLabel',
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        for (final day in sortedDays) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8, left: 2),
            child: Text(
              _formatDayLabel(day, today),
              style: TextStyle(
                color: cs.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.0,
              ),
            ),
          ),
          Container(
            margin: const EdgeInsets.only(bottom: 18),
            decoration: BoxDecoration(
              color: cs.surface,
              border: Border.all(color: hairlineBorder),
              borderRadius: const BorderRadius.all(Radius.circular(8)),
            ),
            child: Column(
              children: [
                for (var i = 0; i < grouped[day]!.length; i++) ...[
                  _SessionRow(session: grouped[day]![i]),
                  if (i < grouped[day]!.length - 1)
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: hairlineBorder,
                    ),
                ],
              ],
            ),
          ),
        ],
      ],
    ),
      ),
    );
  }

  String _formatDayLabel(DateTime day, DateTime today) {
    final yesterday = today.subtract(const Duration(days: 1));
    if (day == today) return 'Today';
    if (day == yesterday) return 'Yesterday';
    return '${_months[day.month - 1]} ${day.day}, ${day.year}';
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.session});

  final FocusSession session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final completedGreen = theme.brightness == Brightness.dark
        ? const Color(0xFF6EE7B7)
        : const Color(0xFF15803D);
    final localStart = session.startedAt.toLocal();
    final timeText =
        '${localStart.hour.toString().padLeft(2, '0')}:${localStart.minute.toString().padLeft(2, '0')}';

    final (badgeText, badgeColor) = switch (session.status) {
      FocusSession.statusCompleted => ('Completed', completedGreen),
      FocusSession.statusAbandoned => ('Abandoned', cs.primary),
      _ => ('Running', cs.onSurfaceVariant),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Text(
              timeText,
              style: TextStyle(
                color: cs.onSurfaceVariant,
                fontSize: 13,
                fontFamily: 'monospace',
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${session.actualMinutes}m / ${session.plannedMinutes}m',
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (session.taskId != null && session.taskId!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.link,
                        size: 12,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          session.taskId!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: cs.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              border: Border.all(color: badgeColor.withValues(alpha: 0.45)),
              borderRadius: const BorderRadius.all(Radius.circular(12)),
            ),
            child: Text(
              badgeText,
              style: TextStyle(
                color: badgeColor,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../codeforces_api.dart';
import '../../domain/codeforces_analytics.dart';

/// Optional Codeforces companion view styled in flat Carbon / Bone / Ember.
///
/// Strictly self-contained inside `lib/modules/codeforces/`.
class CodeforcesPage extends StatefulWidget {
  const CodeforcesPage({
    super.key,
    this.defaultHandle = defaultCodeforcesHandle,
    this.api,
    this.initialSubmissions,
    this.initialUpsolveQueue,
    this.initialWeakTags,
    this.initialContests,
    this.isWebOverride,
  });

  static const String defaultCodeforcesHandle = '';

  final String defaultHandle;
  final CodeforcesApi? api;
  final List<CfSubmissionRecord>? initialSubmissions;
  final List<UpsolveItem>? initialUpsolveQueue;
  final List<TagMasteryItem>? initialWeakTags;
  final List<CfContestDto>? initialContests;

  /// Optional test hook for simulating web-disabled mode in widget tests.
  final bool? isWebOverride;

  @override
  State<CodeforcesPage> createState() => _CodeforcesPageState();
}

class _CodeforcesPageState extends State<CodeforcesPage> {
  late final TextEditingController _handleController;
  late List<UpsolveItem> _upsolveQueue;
  late List<TagMasteryItem> _weakTags;
  late List<CfContestDto> _contests;

  bool _isLoading = false;
  String? _errorMessage;

  bool get _webDisabled => widget.isWebOverride ?? false;

  @override
  void initState() {
    super.initState();
    _handleController = TextEditingController(text: widget.defaultHandle);

    final preloadedSubmissions = widget.initialSubmissions;
    _upsolveQueue = widget.initialUpsolveQueue ??
        (preloadedSubmissions != null
            ? CodeforcesAnalytics.deriveUpsolveQueue(preloadedSubmissions)
            : const <UpsolveItem>[]);
    _weakTags = widget.initialWeakTags ??
        (preloadedSubmissions != null
            ? CodeforcesAnalytics.deriveTagMastery(preloadedSubmissions)
            : const <TagMasteryItem>[]);
    _contests = widget.initialContests ?? const <CfContestDto>[];
  }

  @override
  void dispose() {
    _handleController.dispose();
    super.dispose();
  }

  Future<void> _syncHandle() async {
    if (_webDisabled) return;

    final handle = _handleController.text.trim();
    if (handle.isEmpty) {
      setState(() {
        _errorMessage = 'Enter a Codeforces handle to sync.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final client = widget.api ?? CodeforcesApi();
    final statusResult = await client.fetchUserStatus(handle: handle);
    final contestResult = await client.fetchContestList();

    if (!mounted) return;

    final records = statusResult.data
        .map(
          (dto) => CfSubmissionRecord(
            id: dto.id,
            problemKey: dto.problemKey,
            verdict: dto.verdict,
            submittedAt: dto.submittedAt,
            rating: dto.rating,
            tags: dto.tags,
          ),
        )
        .toList(growable: false);

    final upcoming = contestResult.data
        .where((c) => c.phase == 'BEFORE')
        .toList(growable: false)
      ..sort((a, b) {
        final aTime = a.startTime ?? DateTime.utc(2100);
        final bTime = b.startTime ?? DateTime.utc(2100);
        return aTime.compareTo(bTime);
      });

    setState(() {
      _isLoading = false;
      _errorMessage = statusResult.error ?? contestResult.error;
      if (statusResult.error == null) {
        _upsolveQueue = CodeforcesAnalytics.deriveUpsolveQueue(records);
        _weakTags = CodeforcesAnalytics.deriveTagMastery(records);
      }
      if (contestResult.error == null) {
        _contests = upcoming;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bgColor = theme.scaffoldBackgroundColor;
    final borderColor = theme.dividerColor;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        foregroundColor: cs.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text(
          'Codeforces',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: borderColor),
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
            children: [
          if (_webDisabled) ...[
            Container(
              key: const Key('cf_web_disabled_banner'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cs.primary),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: cs.primary, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Codeforces live sync is disabled on web builds. '
                      'Open Keystone on desktop or mobile to refresh data.',
                      style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          _buildHandleRow(context),
          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              style: TextStyle(color: cs.primary, fontSize: 13),
            ),
          ],
          const SizedBox(height: 24),
          _SectionHeader(
            title: 'Upsolve Queue',
            count: _upsolveQueue.length,
          ),
          const SizedBox(height: 10),
          if (_upsolveQueue.isEmpty)
            const _EmptyCard(message: 'No pending upsolves yet.')
          else
            ..._upsolveQueue.map((item) => _UpsolveCard(item: item)),
          const SizedBox(height: 24),
          _SectionHeader(
            title: 'Weak Tags',
            count: _weakTags.length,
          ),
          const SizedBox(height: 10),
          if (_weakTags.isEmpty)
            const _EmptyCard(message: 'Not enough tag data yet.')
          else
            ..._weakTags.map((tag) => _WeakTagCard(item: tag)),
          const SizedBox(height: 24),
          _SectionHeader(
            title: 'Upcoming Contests',
            count: _contests.length,
          ),
          const SizedBox(height: 10),
          if (_contests.isEmpty)
            const _EmptyCard(message: 'No upcoming contests loaded.')
          else
            ..._contests.map((contest) => _ContestCard(contest: contest)),
        ],
      ),
        ),
      ),
    );
  }

  Widget _buildHandleRow(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: TextField(
            key: const Key('cf_handle_field'),
            controller: _handleController,
            enabled: !_webDisabled && !_isLoading,
            style: TextStyle(color: cs.onSurface, fontSize: 14),
            decoration: InputDecoration(
              labelText: 'Codeforces Handle',
              labelStyle: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
              filled: true,
              fillColor: cs.surface,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: cs.outlineVariant),
              ),
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: cs.outlineVariant),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: cs.primary),
              ),
            ),
            onSubmitted: (_) => _syncHandle(),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            key: const Key('cf_sync_button'),
            onPressed: (_webDisabled || _isLoading) ? null : _syncHandle,
            style: ElevatedButton.styleFrom(
              backgroundColor: cs.primary,
              foregroundColor: cs.onPrimary,
              disabledBackgroundColor: cs.surface,
              disabledForegroundColor: cs.onSurfaceVariant,
              elevation: 0,
              shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18),
            ),
            child: _isLoading
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: cs.onPrimary,
                    ),
                  )
                : const Text(
                    'Sync',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Text(
          title.toUpperCase(),
          style: TextStyle(
            color: cs.onSurfaceVariant,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '$count',
          style: TextStyle(
            color: cs.onSurface,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Text(
        message,
        style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
      ),
    );
  }
}

class _UpsolveCard extends StatelessWidget {
  const _UpsolveCard({required this.item});

  final UpsolveItem item;

  Uri? _problemUri(String problemKey) {
    final match = RegExp(r'^(\d+)([A-Za-z]\d*)$').firstMatch(problemKey.trim());
    if (match == null) return null;
    final contestId = match.group(1);
    final index = match.group(2);
    return Uri.parse('https://codeforces.com/problemset/problem/$contestId/$index');
  }

  Future<void> _openProblem(BuildContext context) async {
    final uri = _problemUri(item.problemKey);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Could not open ${uri.toString()}'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _openProblem(context),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.problemKey,
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (item.tags.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    item.tags.join(' · '),
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (item.rating != null)
                Text(
                  '${item.rating}',
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              Text(
                '${item.attempts} ${item.attempts == 1 ? 'attempt' : 'attempts'}',
                style: TextStyle(
                  color: cs.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
          ),
        ),
      ),
    );
  }
}

class _WeakTagCard extends StatelessWidget {
  const _WeakTagCard({required this.item});

  final TagMasteryItem item;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pct = (item.solveRate * 100).round();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              item.tag,
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            '${item.solved}/${item.attempted} ($pct%)',
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContestCard extends StatelessWidget {
  const _ContestCard({required this.contest});

  final CfContestDto contest;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hours = contest.durationSeconds ~/ 3600;
    final mins = (contest.durationSeconds % 3600) ~/ 60;
    final durationLabel = mins > 0 ? '${hours}h ${mins}m' : '${hours}h';
    final startLabel = contest.startTime == null
        ? 'TBA'
        : '${contest.startTime!.toUtc().toIso8601String().substring(0, 16)} UTC';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            contest.name,
            style: TextStyle(
              color: cs.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$startLabel · $durationLabel',
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

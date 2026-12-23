import 'package:equatable/equatable.dart';

/// Pure submission input for Codeforces analytics derivations.
class CfSubmissionRecord extends Equatable {
  const CfSubmissionRecord({
    required this.id,
    required this.problemKey,
    required this.verdict,
    required this.submittedAt,
    this.rating,
    this.tags = const <String>[],
  });

  final int id;
  final String problemKey;
  final String verdict;
  final DateTime submittedAt;
  final int? rating;
  final List<String> tags;

  bool get isAccepted => verdict == 'OK';

  @override
  List<Object?> get props => [
    id,
    problemKey,
    verdict,
    submittedAt,
    rating,
    tags,
  ];
}

/// An attempted but not yet accepted problem queued for upsolving.
class UpsolveItem extends Equatable {
  const UpsolveItem({
    required this.problemKey,
    required this.attempts,
    required this.lastSubmittedAt,
    this.rating,
    this.tags = const <String>[],
  });

  final String problemKey;
  final int attempts;
  final DateTime lastSubmittedAt;
  final int? rating;
  final List<String> tags;

  @override
  List<Object?> get props => [problemKey, attempts, lastSubmittedAt, rating, tags];
}

/// Mastery summary for a single Codeforces problem tag.
class TagMasteryItem extends Equatable {
  const TagMasteryItem({
    required this.tag,
    required this.attempted,
    required this.solved,
    required this.solveRate,
  });

  final String tag;
  final int attempted;
  final int solved;
  final double solveRate;

  @override
  List<Object?> get props => [tag, attempted, solved, solveRate];
}

/// Pure derivations for the Codeforces upsolve queue and weak-tag mastery list.
abstract final class CodeforcesAnalytics {
  /// Returns attempted problems with zero `OK` verdicts, ordered most recently
  /// attempted first.
  static List<UpsolveItem> deriveUpsolveQueue(
    List<CfSubmissionRecord> submissions,
  ) {
    final grouped = <String, List<CfSubmissionRecord>>{};
    for (final sub in submissions) {
      if (sub.problemKey.isEmpty) continue;
      grouped.putIfAbsent(sub.problemKey, () => <CfSubmissionRecord>[]).add(sub);
    }

    final queue = <UpsolveItem>[];
    for (final entry in grouped.entries) {
      final list = entry.value;
      if (list.any((s) => s.isAccepted)) continue;

      var latest = list.first;
      int? rating;
      List<String> tags = const <String>[];
      for (final sub in list) {
        if (sub.submittedAt.isAfter(latest.submittedAt)) {
          latest = sub;
        }
        rating ??= sub.rating;
        if (tags.isEmpty && sub.tags.isNotEmpty) {
          tags = sub.tags;
        }
      }

      queue.add(
        UpsolveItem(
          problemKey: entry.key,
          attempts: list.length,
          lastSubmittedAt: latest.submittedAt,
          rating: rating,
          tags: List<String>.unmodifiable(tags),
        ),
      );
    }

    queue.sort((a, b) {
      final byDate = b.lastSubmittedAt.compareTo(a.lastSubmittedAt);
      if (byDate != 0) return byDate;
      return a.problemKey.compareTo(b.problemKey);
    });

    return List<UpsolveItem>.unmodifiable(queue);
  }

  /// Returns up to [limit] lowest-mastery tags having at least [minAttempted]
  /// distinct attempted problems.
  static List<TagMasteryItem> deriveTagMastery(
    List<CfSubmissionRecord> submissions, {
    int minAttempted = 3,
    int limit = 10,
  }) {
    final solvedByProblem = <String, bool>{};
    final tagsByProblem = <String, Set<String>>{};

    for (final sub in submissions) {
      if (sub.problemKey.isEmpty) continue;
      solvedByProblem[sub.problemKey] =
          (solvedByProblem[sub.problemKey] ?? false) || sub.isAccepted;
      if (sub.tags.isNotEmpty) {
        tagsByProblem
            .putIfAbsent(sub.problemKey, () => <String>{})
            .addAll(sub.tags);
      }
    }

    final attemptedCount = <String, int>{};
    final solvedCount = <String, int>{};

    for (final entry in tagsByProblem.entries) {
      final isSolved = solvedByProblem[entry.key] ?? false;
      for (final tag in entry.value) {
        attemptedCount[tag] = (attemptedCount[tag] ?? 0) + 1;
        if (isSolved) {
          solvedCount[tag] = (solvedCount[tag] ?? 0) + 1;
        }
      }
    }

    final mastery = <TagMasteryItem>[];
    for (final entry in attemptedCount.entries) {
      final attempted = entry.value;
      if (attempted < minAttempted) continue;
      final solved = solvedCount[entry.key] ?? 0;
      mastery.add(
        TagMasteryItem(
          tag: entry.key,
          attempted: attempted,
          solved: solved,
          solveRate: solved / attempted,
        ),
      );
    }

    mastery.sort((a, b) {
      final byRate = a.solveRate.compareTo(b.solveRate);
      if (byRate != 0) return byRate;
      final byAttempts = b.attempted.compareTo(a.attempted);
      if (byAttempts != 0) return byAttempts;
      return a.tag.compareTo(b.tag);
    });

    final capped = mastery.length > limit ? mastery.sublist(0, limit) : mastery;
    return List<TagMasteryItem>.unmodifiable(capped);
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:syncpulse/modules/codeforces/domain/codeforces_analytics.dart';

void main() {
  final base = DateTime.utc(2026, 12, 20);

  test('deriveUpsolveQueue excludes solved problems and sorts newest first', () {
    final queue = CodeforcesAnalytics.deriveUpsolveQueue([
      CfSubmissionRecord(
        id: 1,
        problemKey: '100A',
        verdict: 'WRONG_ANSWER',
        submittedAt: base,
        rating: 1000,
        tags: const ['dp'],
      ),
      CfSubmissionRecord(
        id: 2,
        problemKey: '100A',
        verdict: 'OK',
        submittedAt: base.add(const Duration(minutes: 5)),
        rating: 1000,
        tags: const ['dp'],
      ),
      CfSubmissionRecord(
        id: 3,
        problemKey: '200B',
        verdict: 'WRONG_ANSWER',
        submittedAt: base.add(const Duration(hours: 1)),
        rating: 1200,
        tags: const ['graphs'],
      ),
    ]);

    expect(queue.map((e) => e.problemKey).toList(), ['200B']);
    expect(queue.first.attempts, 1);
  });

  test('deriveTagMastery filters tags with < 3 attempts and sorts weakest first', () {
    final mastery = CodeforcesAnalytics.deriveTagMastery([
      CfSubmissionRecord(
        id: 1,
        problemKey: '1A',
        verdict: 'WRONG_ANSWER',
        submittedAt: base,
        tags: const ['dp', 'rare'],
      ),
      CfSubmissionRecord(
        id: 2,
        problemKey: '2A',
        verdict: 'WRONG_ANSWER',
        submittedAt: base,
        tags: const ['dp'],
      ),
      CfSubmissionRecord(
        id: 3,
        problemKey: '3A',
        verdict: 'OK',
        submittedAt: base,
        tags: const ['dp'],
      ),
    ]);

    expect(mastery, hasLength(1));
    expect(mastery.first.tag, 'dp');
    expect(mastery.first.attempted, 3);
    expect(mastery.first.solved, 1);
  });
}

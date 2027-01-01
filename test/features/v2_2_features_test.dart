import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:syncpulse/features/export/domain/encrypted_backup_envelope.dart';
import 'package:syncpulse/features/export/domain/keystone_exporter.dart';
import 'package:syncpulse/features/focus/domain/entities/focus_session.dart';
import 'package:syncpulse/features/focus/domain/focus_cycle.dart';
import 'package:syncpulse/features/progress/domain/progress_rules.dart';
import 'package:syncpulse/features/progress/presentation/widgets/annual_activity_heatmap.dart';
import 'package:syncpulse/features/tasks/data/models/task_model.dart';
import 'package:syncpulse/features/tasks/domain/entities/task_entity.dart';
import 'package:syncpulse/modules/codeforces/domain/codeforces_analytics.dart';

void main() {
  setUpAll(() => sqfliteFfiInit());

  group('T1.N SubTask notes & backward compatibility', () {
    test('omits null/empty note in JSON and reads legacy JSON safely', () {
      const legacy = SubTask(id: 's1', title: 'Step 1');
      expect(legacy.toJson().containsKey('note'), isFalse);
      final parsedLegacy = SubTask.fromJson({'id': 's1', 'title': 'Old'});
      expect(parsedLegacy.note, isNull);

      const noted = SubTask(id: 's2', title: 'Step 2', note: ' Check edge case ');
      expect(noted.hasNote, isTrue);
      expect(noted.toJson()['note'], 'Check edge case');
      expect(SubTask.fromJson(noted.toJson()).note, 'Check edge case');
    });
  });

  group('T2.13 Exporter & CSV formula injection protection', () {
    test('sanitizes formula prefixes and exports Markdown notes', () {
      final task = TaskModel(
        id: 't1',
        title: '=CMD("bad")',
        description: 'Main note',
        estimatedMinutes: 50,
        subtasks: const [SubTask(id: 's1', title: 'Sub', note: 'Sub note')],
        updatedAt: DateTime.utc(2027, 1, 1),
      );
      final csv = KeystoneExporter.exportTasksCsv([task]);
      expect(csv, contains("'=CMD"));
      expect(csv, startsWith('\uFEFF'));

      final md = KeystoneExporter.exportMarkdownReport(
        title: 'Weekly',
        tasks: [task],
        sessions: [
          FocusSession(
            id: 'f1',
            startedAt: DateTime.utc(2027, 1, 1, 9),
            endedAt: DateTime.utc(2027, 1, 1, 9, 45),
            plannedMinutes: 50,
            actualMinutes: 45,
            status: FocusSession.statusCompleted,
            focusQuality: FocusSession.qualityDeep,
            reflectionNote: 'Zero distractions',
            updatedAt: DateTime.utc(2027, 1, 1, 9, 45),
          ),
        ],
      );
      expect(md, contains('Main note'));
      expect(md, contains('Sub note'));
      expect(md, contains('Zero distractions'));
    });
  });

  group('T2.10 Cycles, T2.11 Envelope & T2.15 CF Filter', () {
    test('FocusCycleState serializes cleanly', () {
      final s = FocusCycleState(
        presetId: '2x50',
        currentLeg: 1,
        totalLegs: 2,
        focusMinutes: 50,
        breakMinutes: 10,
        phase: FocusCycleState.phaseBreak,
        breakEndsAtUtc: DateTime.utc(2027, 1, 1, 11, 0),
      );
      expect(FocusCycleState.tryParse(s.toJsonString()), s);
    });

    test('EncryptedBackupService detects envelope format', () {
      expect(
        EncryptedBackupService.isEncryptedEnvelope(
          '{"format":"keystone_enc_v1","ct":"abc"}',
        ),
        isTrue,
      );
      expect(
        EncryptedBackupService.isEncryptedEnvelope('{"tasks":[]}'),
        isFalse,
      );
    });

    test('CodeforcesAnalytics.filterUpsolveQueue filters rating & tags', () {
      final queue = [
        UpsolveItem(
          problemKey: '1900A',
          attempts: 2,
          lastSubmittedAt: DateTime.utc(2027, 1, 1),
          rating: 900,
          tags: const ['greedy'],
        ),
        UpsolveItem(
          problemKey: '1900D',
          attempts: 3,
          lastSubmittedAt: DateTime.utc(2027, 1, 1),
          rating: 1600,
          tags: const ['dp', 'math'],
        ),
      ];
      final filtered = CodeforcesAnalytics.filterUpsolveQueue(
        queue,
        minRating: 1200,
        maxRating: 1800,
        tags: const {'dp'},
      );
      expect(filtered.map((e) => e.problemKey).toList(), ['1900D']);
    });
  });

  group('T2.8 AnnualActivityHeatmap', () {
    testWidgets('renders cells without overflow', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnnualActivityHeatmap(
              today: DateTime(2027, 1, 1),
              days: const [
                DailyStatsRecord(
                  day: '2027-01-01',
                  focusMinutes: 95,
                  solves: 0,
                  tasksDone: 2,
                  points: 4,
                  rating: 802,
                  isWorkDay: true,
                  froze: false,
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('YEARLY CONSISTENCY'), findsOneWidget);
    });
  });
}

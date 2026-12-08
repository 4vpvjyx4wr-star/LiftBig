import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/backup/backup_parser.dart';
import 'package:liftbig/catalog/custom_library.dart';
import 'package:liftbig/data/app_database.dart';
import 'package:liftbig/journal/journal_repository.dart';

void main() {
  test('custom lifts keep coaching fields and survive backup round trip', () async {
    final journal = JournalRepository(AppDatabase(NativeDatabase.memory()));
    addTearDown(() => journal.db.close());

    final saved = await journal.saveCustomLift(
      name: 'Landmine Twist',
      muscleGroups: const ['core'],
      tags: const ['Isolation'],
      equipment: 'Barbell',
      summary: 'Anti-rotation work',
      isCardio: false,
      iconKey: 'core',
      instructions: const ['Set the bar in a landmine', 'Rotate through the trunk'],
      tips: const ['Keep hips quiet'],
      cues: const ['Long spine'],
      tutorialUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
    );
    expect(saved.instructions, hasLength(2));
    expect(saved.tips.single, 'Keep hips quiet');
    expect(saved.cues.single, 'Long spine');
    expect(saved.tutorialUrl, contains('youtube'));

    final exported = await journal.exportBackupJson();
    final parsed = parseLiftBigBackup(exported);
    expect(parsed.customLifts, isNotNull);
    expect(parsed.customLifts, isNotEmpty);

    final other = JournalRepository(AppDatabase(NativeDatabase.memory()));
    addTearDown(() => other.db.close());
    await other.importBackup(parsed);
    final restored = await other.customLiftById(saved.id);
    expect(restored?.name, 'Landmine Twist');
    expect(restored?.tips, ['Keep hips quiet']);
    expect(restored?.tutorialUrl, saved.tutorialUrl);

    await other.deleteCustomLift(saved.id);
    expect(await other.customLiftById(saved.id), isNull);
    expect(await other.listCustomLiftTombstones(), contains(saved.id));
  });

  test('coaching text helpers split and join lines', () {
    expect(
      coachingLinesFromText('Brace\n\nExhale on the twist\n'),
      ['Brace', 'Exhale on the twist'],
    );
    expect(
      coachingTextFromLines(const ['Brace', 'Exhale']),
      'Brace\nExhale',
    );
  });
}

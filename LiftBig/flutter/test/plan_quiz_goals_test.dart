import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/catalog/liftbig_catalog.dart';
import 'package:liftbig/plans/plan_quiz.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every quiz plan with new goals has real workouts', () async {
    final catalog = await LiftBigCatalog.load();
    for (final id in [
      'catalog-pl-beginner-3d',
      'catalog-pl-intermediate-4d',
      'catalog-sbd-strength',
      'catalog-fat-loss-fb-3d',
      'catalog-fat-loss-ul-4d',
      'catalog-glute-focus-4d',
      'catalog-upper-arms-focus-4d',
    ]) {
      final entry = catalog.quiz.firstWhere((item) => item.id == id);
      expect(entry.workoutIds, isNotEmpty, reason: id);
      for (final workoutId in entry.workoutIds) {
        expect(catalog.workoutById(workoutId), isNotNull, reason: '$id $workoutId');
      }
    }
  });

  test('powerlifting answers get a powerlifting plan first', () async {
    final catalog = await LiftBigCatalog.load();
    final matches = recommendPlans(
      catalog.quiz,
      const QuizAnswers(
        experience: 'beginner',
        goal: 'powerlifting',
        daysPerWeek: 3,
        duration: 'standard',
        equipment: 'commercialGym',
        style: 'compound',
      ),
    );
    expect(matches.first.entry.goals, contains('powerlifting'));
    expect(matches.first.entry.category, isNot('experienced'));
  });

  test('weight loss answers get a weight loss plan first', () async {
    final catalog = await LiftBigCatalog.load();
    final matches = recommendPlans(
      catalog.quiz,
      const QuizAnswers(
        experience: 'intermediate',
        goal: 'weightLoss',
        daysPerWeek: 4,
        duration: 'standard',
        equipment: 'commercialGym',
        style: 'supersets',
      ),
    );
    expect(matches.first.entry.goals, contains('weightLoss'));
  });

  test('a glute focus moves the glute plan up', () async {
    final catalog = await LiftBigCatalog.load();
    const base = QuizAnswers(
      experience: 'intermediate',
      goal: 'size',
      daysPerWeek: 4,
      duration: 'standard',
      equipment: 'commercialGym',
      style: 'bodybuilding',
    );
    final glute = catalog.quiz.firstWhere((item) => item.id == 'catalog-glute-focus-4d');
    final focused = base.copyWith(focus: {'glutes'});
    expect(scoreQuizEntry(glute, focused), greaterThan(scoreQuizEntry(glute, base)));
    expect(matchReasons(glute, focused), contains('Glutes focus'));
  });

  test('focus adds a few accessories to matching days without duplicates', () async {
    final catalog = await LiftBigCatalog.load();
    final entry = catalog.quiz.firstWhere((item) => item.id == 'catalog-pl-beginner-3d');
    final workouts = [for (final id in entry.workoutIds) catalog.workoutById(id)!];
    final augmented = augmentForFocus(workouts, {'arms', 'abs'}, catalog.lifts);

    var added = 0;
    for (var i = 0; i < workouts.length; i++) {
      final extra = augmented[i].lifts.length - workouts[i].lifts.length;
      expect(extra, lessThanOrEqualTo(2));
      added += extra;
      final ids = augmented[i].lifts.map((lift) => lift.libraryId).whereType<String>().toList();
      expect(ids.toSet().length, ids.length, reason: augmented[i].name);
    }
    expect(added, inInclusiveRange(2, 4));
    expect(
      augmented.expand((workout) => workout.lifts).where((lift) => lift.notes == quizAddedNote),
      hasLength(added),
    );
    expect(augmentForFocus(workouts, const {}, catalog.lifts), same(workouts));
  });
}

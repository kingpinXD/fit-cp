import 'package:fit_cp/features/coach/coach_setup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CoachSetup.composePrompt', () {
    test('4-day intermediate hypertrophy full gym, no injuries, no extras', () {
      const setup = CoachSetup(
        days: 4,
        experience: CoachExperience.intermediate,
        goal: CoachGoal.muscle,
        equipment: CoachEquipment.fullGym,
      );
      expect(
        setup.composePrompt(),
        'Build me a 4-day per week hypertrophy programme. '
        'Intermediate level. Full commercial gym with all equipment. '
        'No injuries. Generate now.',
      );
    });

    test('5-day advanced strength home gym, lower-back injury, no extras', () {
      const setup = CoachSetup(
        days: 5,
        experience: CoachExperience.advanced,
        goal: CoachGoal.strength,
        equipment: CoachEquipment.homeGym,
        injuries: 'lower back, no deadlifts',
      );
      expect(
        setup.composePrompt(),
        'Build me a 5-day per week strength programme. '
        'Advanced level. Home gym with a rack and barbell. '
        'Injuries / movements to avoid: lower back, no deadlifts. '
        'Generate now.',
      );
    });

    test('3-day beginner both dumbbells only, no injuries, evening extra', () {
      const setup = CoachSetup(
        days: 3,
        experience: CoachExperience.beginner,
        goal: CoachGoal.both,
        equipment: CoachEquipment.dumbbellsOnly,
        extraNotes: 'prefer evening sessions',
      );
      expect(
        setup.composePrompt(),
        'Build me a 3-day per week strength + hypertrophy programme. '
        'Beginner level. Dumbbells only. '
        'No injuries. Additional notes from user: prefer evening sessions. '
        'Generate now.',
      );
    });
  });

  group('CoachSetup.copyWith', () {
    test('replaces fields immutably', () {
      const a = CoachSetup();
      final b = a.copyWith(days: 4, experience: CoachExperience.intermediate);
      expect(a.days, isNull);
      expect(a.experience, isNull);
      expect(b.days, 4);
      expect(b.experience, CoachExperience.intermediate);
      expect(b.goal, isNull);
    });
  });
}

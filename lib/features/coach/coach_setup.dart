// Stepped-questionnaire inputs the Coach screen collects before firing a
// single `/v1/agent/chat` round-trip. Lives separate from the notifier so the
// prompt composition is pure and unit-testable.

enum CoachExperience { beginner, intermediate, advanced }

enum CoachGoal { muscle, strength, both }

enum CoachEquipment { fullGym, homeGym, dumbbellsBench, dumbbellsOnly }

class CoachSetup {
  const CoachSetup({
    this.days,
    this.experience,
    this.goal,
    this.equipment,
    this.injuries = '',
    this.extraNotes = '',
  });

  final int? days;
  final CoachExperience? experience;
  final CoachGoal? goal;
  final CoachEquipment? equipment;
  final String injuries;
  final String extraNotes;

  CoachSetup copyWith({
    int? days,
    CoachExperience? experience,
    CoachGoal? goal,
    CoachEquipment? equipment,
    String? injuries,
    String? extraNotes,
  }) {
    return CoachSetup(
      days: days ?? this.days,
      experience: experience ?? this.experience,
      goal: goal ?? this.goal,
      equipment: equipment ?? this.equipment,
      injuries: injuries ?? this.injuries,
      extraNotes: extraNotes ?? this.extraNotes,
    );
  }

  /// Build the single user message we send to `/v1/agent/chat`. All required
  /// fields must be non-null — callers (the notifier) guard before calling.
  String composePrompt() {
    final goalProse = switch (goal!) {
      CoachGoal.muscle => 'hypertrophy',
      CoachGoal.strength => 'strength',
      CoachGoal.both => 'strength + hypertrophy',
    };
    final expProse = switch (experience!) {
      CoachExperience.beginner => 'Beginner',
      CoachExperience.intermediate => 'Intermediate',
      CoachExperience.advanced => 'Advanced',
    };
    final equipProse = switch (equipment!) {
      CoachEquipment.fullGym => 'Full commercial gym with all equipment',
      CoachEquipment.homeGym => 'Home gym with a rack and barbell',
      CoachEquipment.dumbbellsBench => 'Dumbbells and a bench only',
      CoachEquipment.dumbbellsOnly => 'Dumbbells only',
    };

    final trimmedInjuries = injuries.trim();
    final injuriesClause =
        trimmedInjuries.isEmpty || trimmedInjuries.toLowerCase() == 'none'
            ? 'No injuries.'
            : 'Injuries / movements to avoid: $trimmedInjuries.';

    final trimmedExtras = extraNotes.trim();
    final extraClause = trimmedExtras.isEmpty
        ? ''
        : ' Additional notes from user: $trimmedExtras.';

    return 'Build me a $days-day per week $goalProse programme. '
        '$expProse level. $equipProse. $injuriesClause$extraClause '
        'Generate now.';
  }
}

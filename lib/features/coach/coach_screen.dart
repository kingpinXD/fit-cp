import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/theme/colors.dart';
import 'coach_setup.dart';
import 'coach_state.dart';

class CoachScreen extends ConsumerStatefulWidget {
  const CoachScreen({super.key});

  @override
  ConsumerState<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends ConsumerState<CoachScreen> {
  final TextEditingController _injuriesCtrl = TextEditingController();
  final TextEditingController _extrasCtrl = TextEditingController();
  final FocusNode _injuriesFocus = FocusNode();
  final FocusNode _extrasFocus = FocusNode();
  int? _lastFocusStep;

  @override
  void dispose() {
    _injuriesCtrl.dispose();
    _extrasCtrl.dispose();
    _injuriesFocus.dispose();
    _extrasFocus.dispose();
    super.dispose();
  }

  Future<bool> _confirmDiscard() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: surfaceDark,
        title: const Text(
          'Discard setup?',
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel',
                style: TextStyle(color: textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard',
                style: TextStyle(color: errorRed)),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _syncControllers(CoachSetup setup) {
    if (_injuriesCtrl.text != setup.injuries) {
      _injuriesCtrl.value = TextEditingValue(
        text: setup.injuries,
        selection: TextSelection.collapsed(offset: setup.injuries.length),
      );
    }
    if (_extrasCtrl.text != setup.extraNotes) {
      _extrasCtrl.value = TextEditingValue(
        text: setup.extraNotes,
        selection: TextSelection.collapsed(offset: setup.extraNotes.length),
      );
    }
  }

  void _manageFocus(int step) {
    if (_lastFocusStep == step) return;
    _lastFocusStep = step;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (step == 4) {
        _injuriesFocus.requestFocus();
      } else if (step == 5) {
        _extrasFocus.requestFocus();
      } else {
        FocusManager.instance.primaryFocus?.unfocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(coachStateProvider);
    final notifier = ref.read(coachStateProvider.notifier);
    return Scaffold(
      backgroundColor: backgroundBlack,
      body: SafeArea(child: _body(state, notifier)),
    );
  }

  Widget _body(CoachState state, CoachNotifier notifier) {
    switch (state.phase) {
      case CoachPhase.intro:
        return _intro(notifier);
      case CoachPhase.setup:
        _syncControllers(state.setup);
        _manageFocus(state.setupStep);
        return _setup(state, notifier);
      case CoachPhase.awaitingResponse:
        return const _AwaitingView();
      case CoachPhase.preview:
      case CoachPhase.saving:
        return _preview(state, notifier);
      case CoachPhase.error:
        return _errorView(state, notifier);
    }
  }

  Widget _intro(CoachNotifier notifier) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'COACH',
              style: TextStyle(
                color: Colors.white,
                fontSize: 36,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              "Answer a few quick questions and I'll build your 12-week "
              'programme. The final generation takes 1–3 minutes.',
              textAlign: TextAlign.center,
              style: TextStyle(color: textSecondary, fontSize: 14),
            ),
            const SizedBox(height: 48),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: notifier.start,
                style: ElevatedButton.styleFrom(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Start coach session',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Cancel',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _setup(CoachState state, CoachNotifier notifier) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _setupTopBar(state, notifier),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            child: _stepBody(state, notifier),
          ),
        ),
        _setupBottomBar(state, notifier),
      ],
    );
  }

  Widget _setupTopBar(CoachState state, CoachNotifier notifier) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () async {
              if (state.setupStep > 0) {
                notifier.prevStep();
                return;
              }
              final ok = await _confirmDiscard();
              if (!mounted || !ok) return;
              notifier.discard();
              if (mounted) Navigator.of(context).pop();
            },
          ),
          const Expanded(
            child: Text(
              'Coach',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepBody(CoachState state, CoachNotifier notifier) {
    final step = state.setupStep;
    final setup = state.setup;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        Text(
          'Question ${step + 1} of $coachSetupStepCount',
          style: const TextStyle(color: textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 8),
        _StepDots(current: step, total: coachSetupStepCount),
        const SizedBox(height: 24),
        switch (step) {
          0 => _daysStep(setup, notifier),
          1 => _experienceStep(setup, notifier),
          2 => _goalStep(setup, notifier),
          3 => _equipmentStep(setup, notifier),
          4 => _injuriesStep(setup, notifier),
          5 => _extrasStep(setup, notifier),
          _ => const SizedBox.shrink(),
        },
      ],
    );
  }

  Widget _daysStep(CoachSetup setup, CoachNotifier notifier) {
    const days = [3, 4, 5, 6];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('How many days per week can you train?'),
        const SizedBox(height: 24),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.center,
          children: [
            for (final n in days)
              _DaysCard(
                value: n,
                selected: setup.days == n,
                onTap: () => notifier.updateSetup(setup.copyWith(days: n)),
              ),
          ],
        ),
      ],
    );
  }

  Widget _experienceStep(CoachSetup setup, CoachNotifier notifier) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading("What's your training experience?"),
        const SizedBox(height: 24),
        _OptionButton(
          label: 'Beginner — under 1 year',
          selected: setup.experience == CoachExperience.beginner,
          onTap: () => notifier.updateSetup(
            setup.copyWith(experience: CoachExperience.beginner),
          ),
        ),
        const SizedBox(height: 12),
        _OptionButton(
          label: 'Intermediate — 1 to 3 years',
          selected: setup.experience == CoachExperience.intermediate,
          onTap: () => notifier.updateSetup(
            setup.copyWith(experience: CoachExperience.intermediate),
          ),
        ),
        const SizedBox(height: 12),
        _OptionButton(
          label: 'Advanced — 3+ years',
          selected: setup.experience == CoachExperience.advanced,
          onTap: () => notifier.updateSetup(
            setup.copyWith(experience: CoachExperience.advanced),
          ),
        ),
      ],
    );
  }

  Widget _goalStep(CoachSetup setup, CoachNotifier notifier) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading("What's your primary goal?"),
        const SizedBox(height: 24),
        _OptionButton(
          label: 'Muscle / hypertrophy',
          selected: setup.goal == CoachGoal.muscle,
          onTap: () =>
              notifier.updateSetup(setup.copyWith(goal: CoachGoal.muscle)),
        ),
        const SizedBox(height: 12),
        _OptionButton(
          label: 'Strength',
          selected: setup.goal == CoachGoal.strength,
          onTap: () =>
              notifier.updateSetup(setup.copyWith(goal: CoachGoal.strength)),
        ),
        const SizedBox(height: 12),
        _OptionButton(
          label: 'Both — strength and muscle',
          selected: setup.goal == CoachGoal.both,
          onTap: () =>
              notifier.updateSetup(setup.copyWith(goal: CoachGoal.both)),
        ),
      ],
    );
  }

  Widget _equipmentStep(CoachSetup setup, CoachNotifier notifier) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('What equipment do you have access to?'),
        const SizedBox(height: 24),
        _OptionButton(
          label: 'Full gym — everything',
          selected: setup.equipment == CoachEquipment.fullGym,
          onTap: () => notifier.updateSetup(
            setup.copyWith(equipment: CoachEquipment.fullGym),
          ),
        ),
        const SizedBox(height: 12),
        _OptionButton(
          label: 'Home gym — rack and barbell',
          selected: setup.equipment == CoachEquipment.homeGym,
          onTap: () => notifier.updateSetup(
            setup.copyWith(equipment: CoachEquipment.homeGym),
          ),
        ),
        const SizedBox(height: 12),
        _OptionButton(
          label: 'Dumbbells and a bench',
          selected: setup.equipment == CoachEquipment.dumbbellsBench,
          onTap: () => notifier.updateSetup(
            setup.copyWith(equipment: CoachEquipment.dumbbellsBench),
          ),
        ),
        const SizedBox(height: 12),
        _OptionButton(
          label: 'Dumbbells only',
          selected: setup.equipment == CoachEquipment.dumbbellsOnly,
          onTap: () => notifier.updateSetup(
            setup.copyWith(equipment: CoachEquipment.dumbbellsOnly),
          ),
        ),
      ],
    );
  }

  Widget _injuriesStep(CoachSetup setup, CoachNotifier notifier) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Any injuries or movements to avoid?'),
        const SizedBox(height: 8),
        const Text(
          "Leave blank or type 'None' if nothing applies.",
          style: TextStyle(color: textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _injuriesCtrl,
          focusNode: _injuriesFocus,
          minLines: 3,
          maxLines: 4,
          style: const TextStyle(color: Colors.white),
          onChanged: (v) => notifier.updateSetup(setup.copyWith(injuries: v)),
          decoration: const InputDecoration(
            filled: true,
            fillColor: surfaceVariant,
            hintText: 'e.g. lower back pain, no overhead pressing',
            hintStyle: TextStyle(color: textSecondary),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
              borderSide: BorderSide.none,
            ),
            contentPadding:
                EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: () =>
                notifier.updateSetup(setup.copyWith(injuries: 'None')),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: outlineGray),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Skip — no injuries'),
          ),
        ),
      ],
    );
  }

  Widget _extrasStep(CoachSetup setup, CoachNotifier notifier) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Anything else?'),
        const SizedBox(height: 8),
        const Text(
          'Optional. Any preferences, schedule constraints, or context that '
          'might help.',
          style: TextStyle(color: textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _extrasCtrl,
          focusNode: _extrasFocus,
          minLines: 3,
          maxLines: 4,
          style: const TextStyle(color: Colors.white),
          onChanged: (v) =>
              notifier.updateSetup(setup.copyWith(extraNotes: v)),
          decoration: const InputDecoration(
            filled: true,
            fillColor: surfaceVariant,
            hintText: 'e.g. prefer machines for legs, only 45 min per session',
            hintStyle: TextStyle(color: textSecondary),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
              borderSide: BorderSide.none,
            ),
            contentPadding:
                EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
        ),
      ],
    );
  }

  Widget _setupBottomBar(CoachState state, CoachNotifier notifier) {
    final scheme = Theme.of(context).colorScheme;
    final isLast = state.setupStep == coachSetupStepCount - 1;
    final canNext = notifier.isCurrentStepValid();
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 52,
              child: OutlinedButton(
                onPressed: state.setupStep > 0 ? notifier.prevStep : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white),
                  disabledForegroundColor: textSecondary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Back',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: canNext ? notifier.nextStep : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  isLast ? 'Generate programme' : 'Next',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _preview(CoachState state, CoachNotifier notifier) {
    final scheme = Theme.of(context).colorScheme;
    final programme = state.proposedProgramme ?? const <String, dynamic>{};
    final summary = _summariseProgramme(programme);
    final programmeName = (programme['name'] as String?) ?? 'coach_programme';
    final saving = state.phase == CoachPhase.saving;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          const Text(
            'Programme ready',
            style: TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 24),
          Card(
            color: surfaceDark,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    summary.headline,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (summary.daysLine != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      summary.daysLine!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    programmeName,
                    style: const TextStyle(
                      color: textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          if (state.errorMessage != null) ...[
            Text(
              state.errorMessage!,
              style: const TextStyle(color: errorRed, fontSize: 13),
            ),
            const SizedBox(height: 12),
          ],
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final ok = await notifier.save(ref, programmeName);
                      if (!mounted) return;
                      if (ok) {
                        Navigator.of(context).pop();
                      } else {
                        final message = ref
                                .read(coachStateProvider)
                                .errorMessage ??
                            "Couldn't save programme — name may already "
                                'be in use.';
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(SnackBar(content: Text(message)));
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : const Text(
                      'Save & start',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: TextButton(
              onPressed: saving
                  ? null
                  : () async {
                      final ok = await _confirmDiscard();
                      if (!mounted || !ok) return;
                      notifier.discard();
                    },
              style: TextButton.styleFrom(
                foregroundColor: errorRed,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Discard',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorView(CoachState state, CoachNotifier notifier) {
    final scheme = Theme.of(context).colorScheme;
    final message = state.errorMessage ?? 'Something went wrong.';
    final code = state.errorCode ?? 'unknown';
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: errorRed.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: errorRed),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
                const SizedBox(height: 8),
                Text(
                  'Error code: $code',
                  style: const TextStyle(color: textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: notifier.retry,
              style: ElevatedButton.styleFrom(
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Try again',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: OutlinedButton(
              onPressed: () {
                notifier.discard();
                if (mounted) Navigator.of(context).pop();
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Cancel',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 22,
        fontWeight: FontWeight.bold,
      ),
    );
  }
}

class _StepDots extends StatelessWidget {
  const _StepDots({required this.current, required this.total});
  final int current;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < total; i++) ...[
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i <= current ? Colors.white : Colors.transparent,
              border: Border.all(color: Colors.white),
            ),
          ),
          if (i < total - 1) const SizedBox(width: 8),
        ],
      ],
    );
  }
}

class _DaysCard extends StatelessWidget {
  const _DaysCard({
    required this.value,
    required this.selected,
    required this.onTap,
  });

  final int value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = selected ? scheme.primary : surfaceVariant;
    final fg = selected ? scheme.onPrimary : Colors.white;
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 100,
        height: 100,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$value',
              style: TextStyle(
                color: fg,
                fontSize: 36,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'days',
              style: TextStyle(color: fg, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionButton extends StatelessWidget {
  const _OptionButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = selected ? scheme.primary : surfaceVariant;
    final fg = selected ? scheme.onPrimary : Colors.white;
    return SizedBox(
      height: 52,
      child: ElevatedButton(
        onPressed: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          elevation: 0,
          alignment: Alignment.centerLeft,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
          ),
        ),
      ),
    );
  }
}

class _AwaitingView extends StatelessWidget {
  const _AwaitingView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 48,
              height: 48,
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 3,
              ),
            ),
            SizedBox(height: 24),
            Text(
              'Generating your programme…',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Keep the app open. This takes up to 3 minutes.',
              style: TextStyle(color: textSecondary, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgrammeSummary {
  const _ProgrammeSummary({required this.headline, this.daysLine});
  final String headline;
  final String? daysLine;
}

_ProgrammeSummary _summariseProgramme(Map<String, dynamic> programme) {
  try {
    final blocks = programme['blocks'];
    if (blocks is! List || blocks.isEmpty) {
      return const _ProgrammeSummary(headline: '12 weeks · programme ready');
    }
    final firstBlock = blocks.first;
    if (firstBlock is! Map<String, dynamic>) {
      return const _ProgrammeSummary(headline: '12 weeks · programme ready');
    }
    final days = firstBlock['days'];
    if (days is! List || days.isEmpty) {
      return const _ProgrammeSummary(headline: '12 weeks · programme ready');
    }
    var totalExercises = 0;
    final dayNames = <String>[];
    for (final d in days) {
      if (d is! Map<String, dynamic>) continue;
      final name = d['day'];
      if (name is String && name.isNotEmpty) dayNames.add(name);
      final exs = d['exercises'];
      if (exs is List) totalExercises += exs.length;
    }
    final headline = '12 weeks · ${days.length} days/week · '
        '$totalExercises exercises';
    return _ProgrammeSummary(
      headline: headline,
      daysLine: dayNames.isEmpty ? null : 'Days: ${dayNames.join(', ')}',
    );
  } catch (_) {
    return const _ProgrammeSummary(headline: '12 weeks · programme ready');
  }
}

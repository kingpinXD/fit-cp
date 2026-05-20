import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/app_database.dart';
import '../../shared/theme/colors.dart';
import '../coach/coach_screen.dart';
import 'import_helper.dart';
import 'programme_notifier.dart';
import 'programme_providers.dart';
import 'widgets/exercise_detail.dart';
import 'widgets/exercise_list_item.dart';
import 'widgets/history_overlay.dart';
import 'widgets/programme_picker_dialog.dart';
import 'widgets/week_day_dropdowns.dart';

class ProgrammeScreen extends ConsumerStatefulWidget {
  const ProgrammeScreen({super.key, required this.onNavigateToSettings});

  final VoidCallback onNavigateToSettings;

  @override
  ConsumerState<ProgrammeScreen> createState() => _ProgrammeScreenState();
}

class _ProgrammeScreenState extends ConsumerState<ProgrammeScreen> {
  @override
  Widget build(BuildContext context) {
    // Wake the notifier on first frame so preload of bundled programmes
    // starts even on the import screen (which doesn't otherwise touch it).
    ref.watch(programmeNotifierProvider);
    final hasProgrammeAsync = ref.watch(hasProgrammeProvider);
    return hasProgrammeAsync.when(
      loading: () => const Scaffold(
        backgroundColor: backgroundBlack,
        body: Center(
            child: CircularProgressIndicator(color: Colors.white)),
      ),
      error: (_, _) => const _ImportVariant(),
      data: (has) => has ? _buildMain() : const _ImportVariant(),
    );
  }

  Widget _buildMain() {
    final programmeName = ref.watch(programmeNameProvider);
    final weeksAsync = ref.watch(weeksProvider);
    final completedWeeksAsync = ref.watch(completedWeeksProvider);
    final state = ref.watch(programmeNotifierProvider);
    final notifier = ref.read(programmeNotifierProvider.notifier);

    final weeks = weeksAsync.value ?? const <int>[];
    final completedWeeks = completedWeeksAsync.value ?? const <int>[];
    final weeksReady = weeksAsync.hasValue && !weeksAsync.isLoading;

    // Auto-select initial week once weeks load. We only act on `ready` data so
    // we don't pick from the previous programme's stale weeks during a switch.
    if (weeksReady && weeks.isNotEmpty && state.selectedWeek == null) {
      final target = state.initialDay?.weekNumber ?? weeks.last;
      final idx = weeks.indexOf(target).clamp(0, weeks.length - 1);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        notifier.selectWeek(weeks[idx]);
      });
    }

    final selectedWeek = state.selectedWeek;
    final daysAsync = selectedWeek == null
        ? const AsyncValue<List<String>>.data(<String>[])
        : ref.watch(daysProvider(selectedWeek));
    final completedDaysAsync = selectedWeek == null
        ? const AsyncValue<List<String>>.data(<String>[])
        : ref.watch(completedDaysProvider(selectedWeek));
    final days = daysAsync.value ?? const <String>[];
    final completedDays = completedDaysAsync.value ?? const <String>[];
    final daysReady = daysAsync.hasValue && !daysAsync.isLoading;

    if (daysReady &&
        days.isNotEmpty &&
        selectedWeek != null &&
        state.selectedDay == null) {
      // Consume `initialDay` once: if it matches the selected week and lives in
      // the loaded day list, jump there; otherwise fall back to the last day on
      // first run, or the first day on subsequent week changes.
      final initial = state.initialDay;
      String? target;
      if (initial != null && initial.weekNumber == selectedWeek) {
        final idx = days.indexOf(initial.dayName);
        if (idx >= 0) target = days[idx];
      }
      target ??= initial == null ? days.last : days.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        notifier.selectDay(target!);
        if (initial != null) notifier.clearInitialDay();
      });
    }

    // Derive the dropdown indices from notifier state — single source of truth.
    final weekIndex = (selectedWeek != null && weeks.contains(selectedWeek))
        ? weeks.indexOf(selectedWeek)
        : 0;
    final dayIndex =
        (state.selectedDay != null && days.contains(state.selectedDay))
            ? days.indexOf(state.selectedDay!)
            : 0;

    final selectedDay = state.selectedDay;
    final exercisesAsync = (selectedWeek != null && selectedDay != null)
        ? ref.watch(exercisesProvider(WeekDay(selectedWeek, selectedDay)))
        : const AsyncValue<List<ExerciseRow>>.data(<ExerciseRow>[]);
    final logsAsync = (selectedWeek != null && selectedDay != null)
        ? ref.watch(exerciseLogsProvider(WeekDay(selectedWeek, selectedDay)))
        : const AsyncValue<List<ExerciseLogRow>>.data(<ExerciseLogRow>[]);
    final exercises = exercisesAsync.value ?? const <ExerciseRow>[];
    final logs = logsAsync.value ?? const <ExerciseLogRow>[];
    final logsById = {for (final l in logs) l.exerciseId: l};

    final selectedExerciseLogAsync = state.selectedExercise == null
        ? const AsyncValue<ExerciseLogRow?>.data(null)
        : ref.watch(selectedExerciseLogProvider(state.selectedExercise!.id));

    final historyAsync = state.selectedExercise == null
        ? null
        : ref.watch(exerciseHistoryProvider(ExerciseHistoryQuery(
            state.selectedExercise!.exerciseName,
            state.selectedExercise!.weekNumber,
          )));

    return Scaffold(
      backgroundColor: backgroundBlack,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                _topBar(programmeName),
                _dropdownRow(
                  weeks,
                  completedWeeks,
                  days,
                  completedDays,
                  weekIndex,
                  dayIndex,
                ),
                Expanded(
                  child: GridView.count(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    crossAxisCount: 2,
                    childAspectRatio: 4.5,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                    children: [
                      for (final ex in exercises)
                        ExerciseListItem(
                          exercise: ex,
                          isSelected:
                              ex.id == state.selectedExercise?.id,
                          log: logsById[ex.id],
                          onTap: () {
                            notifier.selectExercise(ex);
                            notifier.setShowHistory(false);
                          },
                          onLongPress: () {
                            notifier.selectExercise(ex);
                            notifier.setShowHistory(true);
                          },
                        ),
                    ],
                  ),
                ),
                if (state.selectedExercise != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 4),
                    child: ExerciseDetail(
                      exercise: state.selectedExercise!,
                      existingLog: selectedExerciseLogAsync.value,
                      prefill: state.prefillEntry,
                      onPrefillConsumed: notifier.clearPrefill,
                      onDone: (weight, eq, comments, rpe) async {
                        await notifier.markDone(
                            state.selectedExercise!,
                            weight,
                            eq,
                            comments,
                            rpe);
                        notifier.setShowHistory(false);
                        _advanceToNext(notifier, exercises);
                      },
                      onSkip: () async {
                        await notifier.markSkipped(state.selectedExercise!);
                        notifier.setShowHistory(false);
                        _advanceToNext(notifier, exercises);
                      },
                    ),
                  ),
              ],
            ),
            if (state.showHistory &&
                state.selectedExercise != null &&
                historyAsync != null)
              HistoryOverlay(
                exerciseName: state.selectedExercise!.exerciseName,
                history: historyAsync.value ?? const [],
                onDismiss: () => notifier.setShowHistory(false),
                onCopy: (entry) {
                  notifier.prefillFromHistory(PrefillEntry(
                    weight: entry.userWeight,
                    equipment: entry.equipmentType,
                    observedRpe: entry.observedRpe,
                    comments: entry.userComments,
                  ));
                  notifier.setShowHistory(false);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _advanceToNext(ProgrammeNotifier notifier, List<ExerciseRow> exercises) {
    final current = ref.read(programmeNotifierProvider).selectedExercise;
    if (current == null) return;
    final idx = exercises.indexWhere((e) => e.id == current.id);
    if (idx < 0) return;
    final next = idx + 1 < exercises.length ? exercises[idx + 1] : current;
    notifier.selectExercise(next);
  }

  Widget _topBar(String programmeName) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            programmeName.isEmpty ? 'Fit' : programmeName,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          IconButton(
            onPressed: widget.onNavigateToSettings,
            icon: const Icon(Icons.more_vert, color: Colors.white),
            tooltip: 'Settings',
          ),
        ],
      ),
    );
  }

  Widget _dropdownRow(
    List<int> weeks,
    List<int> completedWeeks,
    List<String> days,
    List<String> completedDays,
    int weekIndex,
    int dayIndex,
  ) {
    final notifier = ref.read(programmeNotifierProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Card(
        color: scheme.surface,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: WeekDropdown(
                  weeks: weeks,
                  completedWeeks: completedWeeks,
                  selectedIndex: weekIndex,
                  onSelected: (i) {
                    notifier.selectWeek(weeks[i]);
                    notifier.selectDay(null);
                    notifier.selectExercise(null);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DayDropdown(
                  days: days,
                  completedDays: completedDays,
                  selectedIndex: dayIndex,
                  onSelected: (i) {
                    notifier.selectDay(days[i]);
                    notifier.selectExercise(null);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImportVariant extends ConsumerStatefulWidget {
  const _ImportVariant();

  @override
  ConsumerState<_ImportVariant> createState() => _ImportVariantState();
}

class _ImportVariantState extends ConsumerState<_ImportVariant> {
  bool _importing = false;

  Future<void> _doImport() async {
    setState(() => _importing = true);
    try {
      final sel = await pickProgrammeFile();
      if (sel == null) return;
      final notifier = ref.read(programmeNotifierProvider.notifier);
      final result = await applyImport(notifier, sel);
      if (mounted && result != null) {
        showImportSnack(context, result, sel.programmeName);
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  void _showPicker() async {
    await ref.read(programmeNotifierProvider.notifier).bootstrapped;
    if (!mounted) return;
    // Don't use the StreamProvider's .future — drift streams are lazy and
    // never resolve without an active listener. Subscribe directly.
    final available = await ref
        .read(programmeRepositoryProvider)
        .getAvailableProgrammes()
        .first;
    if (!mounted || available.isEmpty) return;
    final picked = await showDialog<String>(
      context: context,
      builder: (_) => ProgrammePickerDialog(
        programmes: available,
        onSelect: (p) => Navigator.of(context).pop(p.name),
      ),
    );
    if (picked != null && mounted) {
      await ref
          .read(programmeNotifierProvider.notifier)
          .switchProgramme(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: backgroundBlack,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'Fit',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Track your programme',
                  style: TextStyle(color: textSecondary, fontSize: 16),
                ),
                const SizedBox(height: 48),
                if (_importing)
                  const SizedBox(
                    width: 48,
                    height: 48,
                    child: CircularProgressIndicator(color: Colors.white),
                  )
                else ...[
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const CoachScreen(),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: scheme.primary,
                        foregroundColor: scheme.onPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'COACH',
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
                      onPressed: _showPicker,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'USE EXISTING',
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
                      onPressed: _doImport,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'IMPORT PROGRAMME',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

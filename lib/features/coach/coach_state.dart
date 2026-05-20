import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/import_result.dart';
import '../../data/remote/coach_api.dart';
import '../programme/programme_notifier.dart';
import 'coach_setup.dart';

enum CoachPhase { intro, setup, awaitingResponse, preview, saving, error }

/// Total questionnaire steps (0..lastStep inclusive). Kept here so the screen
/// and the notifier agree on the bound.
const int coachSetupStepCount = 6;
const int _lastStep = coachSetupStepCount - 1;

class CoachState {
  const CoachState({
    this.phase = CoachPhase.intro,
    this.setup = const CoachSetup(),
    this.setupStep = 0,
    this.messages = const <Map<String, dynamic>>[],
    this.proposedProgramme,
    this.errorMessage,
    this.errorCode,
  });

  final CoachPhase phase;
  final CoachSetup setup;
  final int setupStep;
  final List<Map<String, dynamic>> messages;
  final Map<String, dynamic>? proposedProgramme;
  final String? errorMessage;
  final String? errorCode;

  CoachState copyWith({
    CoachPhase? phase,
    CoachSetup? setup,
    int? setupStep,
    List<Map<String, dynamic>>? messages,
    Map<String, dynamic>? proposedProgramme,
    String? errorMessage,
    String? errorCode,
    bool clearProposedProgramme = false,
    bool clearError = false,
  }) {
    return CoachState(
      phase: phase ?? this.phase,
      setup: setup ?? this.setup,
      setupStep: setupStep ?? this.setupStep,
      messages: messages ?? this.messages,
      proposedProgramme: clearProposedProgramme
          ? null
          : (proposedProgramme ?? this.proposedProgramme),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      errorCode: clearError ? null : (errorCode ?? this.errorCode),
    );
  }
}

class CoachNotifier extends Notifier<CoachState> {
  @override
  CoachState build() => const CoachState();

  void start() {
    state = const CoachState(phase: CoachPhase.setup);
  }

  void updateSetup(CoachSetup setup) {
    state = state.copyWith(setup: setup);
  }

  bool isCurrentStepValid() => _stepValid(state.setupStep, state.setup);

  bool _stepValid(int step, CoachSetup s) {
    switch (step) {
      case 0:
        return s.days != null;
      case 1:
        return s.experience != null;
      case 2:
        return s.goal != null;
      case 3:
        return s.equipment != null;
      case 4:
      case 5:
        return true;
      default:
        return false;
    }
  }

  void nextStep() {
    if (!isCurrentStepValid()) return;
    if (state.setupStep >= _lastStep) {
      submitSetup();
      return;
    }
    state = state.copyWith(setupStep: state.setupStep + 1);
  }

  void prevStep() {
    if (state.setupStep == 0) return;
    state = state.copyWith(setupStep: state.setupStep - 1);
  }

  void goToStep(int step) {
    if (step < 0 || step > _lastStep) return;
    state = state.copyWith(setupStep: step);
  }

  Future<void> submitSetup() async {
    final s = state.setup;
    if (s.days == null ||
        s.experience == null ||
        s.goal == null ||
        s.equipment == null) {
      state = state.copyWith(
        phase: CoachPhase.error,
        errorMessage: 'Setup incomplete',
        errorCode: 'client_incomplete',
      );
      return;
    }

    final prompt = s.composePrompt();
    final outgoing = <Map<String, dynamic>>[
      {'role': 'user', 'content': prompt},
    ];

    state = state.copyWith(
      phase: CoachPhase.awaitingResponse,
      messages: outgoing,
      clearError: true,
      clearProposedProgramme: true,
    );

    try {
      final api = ref.read(coachApiProvider);
      final response = await api.chat(outgoing);
      final programme = response.proposedProgramme;
      if (programme == null) {
        state = state.copyWith(
          phase: CoachPhase.error,
          messages: response.messages,
          errorMessage:
              "Coach didn't return a programme. Please try again.",
          errorCode: 'no_programme',
        );
        return;
      }
      state = state.copyWith(
        phase: CoachPhase.preview,
        messages: response.messages,
        proposedProgramme: programme,
      );
    } on CoachException catch (e) {
      state = state.copyWith(
        phase: CoachPhase.error,
        errorMessage: e.userMessage,
        errorCode: e.code,
      );
    }
  }

  /// Drop back to the setup screen at the same step so the user can adjust
  /// answers and resubmit. Does not auto-resend.
  void retry() {
    state = state.copyWith(
      phase: CoachPhase.setup,
      clearError: true,
    );
  }

  void discard() {
    state = const CoachState();
  }

  Future<bool> save(WidgetRef widgetRef, String programmeName) async {
    final programme = state.proposedProgramme;
    if (programme == null) return false;

    state = state.copyWith(phase: CoachPhase.saving, clearError: true);

    final result = await widgetRef
        .read(programmeNotifierProvider.notifier)
        .importProgramme(jsonEncode(programme), programmeName);

    final ok =
        result == ImportResult.imported || result == ImportResult.switched;
    if (!ok) {
      state = state.copyWith(
        phase: CoachPhase.preview,
        errorMessage:
            "Couldn't save programme — name may already be in use.",
        errorCode: 'save_failed',
      );
    }
    return ok;
  }
}

final coachStateProvider =
    NotifierProvider<CoachNotifier, CoachState>(CoachNotifier.new);

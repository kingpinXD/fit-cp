import 'package:fit_cp/data/remote/coach_api.dart';
import 'package:fit_cp/features/coach/coach_setup.dart';
import 'package:fit_cp/features/coach/coach_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCoachApi implements CoachApi {
  _FakeCoachApi({this.response, this.error});

  final CoachResponse? response;
  final CoachException? error;
  final List<List<Map<String, dynamic>>> calls = [];

  @override
  Future<CoachResponse> chat(List<Map<String, dynamic>> messages) async {
    calls.add(List.of(messages));
    if (error != null) throw error!;
    return response!;
  }
}

CoachResponse _resp(
  List<Map<String, dynamic>> messages, {
  Map<String, dynamic>? programme,
}) {
  return CoachResponse(
    reply: 'ok',
    messages: messages,
    proposedProgramme: programme,
  );
}

const CoachSetup _validSetup = CoachSetup(
  days: 4,
  experience: CoachExperience.intermediate,
  goal: CoachGoal.muscle,
  equipment: CoachEquipment.fullGym,
);

const _programme = {
  'name': 'coach_test',
  'blocks': [
    {
      'days': [
        {'day': 'Full Body', 'exercises': <Map<String, dynamic>>[]},
      ],
    },
  ],
};

void main() {
  group('CoachNotifier', () {
    late ProviderContainer container;
    late _FakeCoachApi fake;

    ProviderContainer makeContainer(_FakeCoachApi api) {
      return ProviderContainer(overrides: [
        coachApiProvider.overrideWithValue(api),
      ]);
    }

    tearDown(() => container.dispose());

    test('initial state is intro with empty setup and trail', () {
      fake = _FakeCoachApi();
      container = makeContainer(fake);
      final state = container.read(coachStateProvider);
      expect(state.phase, CoachPhase.intro);
      expect(state.setupStep, 0);
      expect(state.setup.days, isNull);
      expect(state.messages, isEmpty);
      expect(state.proposedProgramme, isNull);
      expect(state.errorMessage, isNull);
    });

    test('start moves intro → setup at step 0 with fresh setup', () {
      fake = _FakeCoachApi();
      container = makeContainer(fake);
      container.read(coachStateProvider.notifier).start();
      final state = container.read(coachStateProvider);
      expect(state.phase, CoachPhase.setup);
      expect(state.setupStep, 0);
      expect(state.setup.days, isNull);
    });

    test('nextStep no-ops when current step is invalid', () {
      fake = _FakeCoachApi();
      container = makeContainer(fake);
      final notifier = container.read(coachStateProvider.notifier)..start();
      notifier.nextStep();
      expect(container.read(coachStateProvider).setupStep, 0);
    });

    test('nextStep advances when current step is valid', () {
      fake = _FakeCoachApi();
      container = makeContainer(fake);
      final notifier = container.read(coachStateProvider.notifier)..start();
      notifier.updateSetup(const CoachSetup(days: 4));
      notifier.nextStep();
      expect(container.read(coachStateProvider).setupStep, 1);
    });

    test('prevStep decrements and floors at 0', () {
      fake = _FakeCoachApi();
      container = makeContainer(fake);
      final notifier = container.read(coachStateProvider.notifier)..start();
      notifier.prevStep();
      expect(container.read(coachStateProvider).setupStep, 0);

      notifier.updateSetup(const CoachSetup(days: 4));
      notifier.nextStep();
      expect(container.read(coachStateProvider).setupStep, 1);
      notifier.prevStep();
      expect(container.read(coachStateProvider).setupStep, 0);
    });

    test('updateSetup replaces fields immutably', () {
      fake = _FakeCoachApi();
      container = makeContainer(fake);
      final notifier = container.read(coachStateProvider.notifier)..start();
      notifier.updateSetup(const CoachSetup(days: 5));
      expect(container.read(coachStateProvider).setup.days, 5);
      notifier.updateSetup(
        container.read(coachStateProvider).setup.copyWith(
              experience: CoachExperience.advanced,
            ),
      );
      final state = container.read(coachStateProvider);
      expect(state.setup.days, 5);
      expect(state.setup.experience, CoachExperience.advanced);
    });

    test('submitSetup happy path stores messages and switches to preview',
        () async {
      final serverMessages = <Map<String, dynamic>>[
        {'role': 'user', 'content': 'whatever'},
        {'role': 'assistant', 'content': 'done'},
      ];
      fake = _FakeCoachApi(
        response: _resp(serverMessages, programme: _programme),
      );
      container = makeContainer(fake);
      final notifier = container.read(coachStateProvider.notifier)..start();
      notifier.updateSetup(_validSetup);

      await notifier.submitSetup();
      final state = container.read(coachStateProvider);
      expect(state.phase, CoachPhase.preview);
      expect(state.proposedProgramme, _programme);
      expect(state.messages, serverMessages);
      expect(fake.calls.single.length, 1);
      expect(fake.calls.single.single['role'], 'user');
      expect(
        fake.calls.single.single['content'],
        _validSetup.composePrompt(),
      );
    });

    test('submitSetup with no programme returned ends in error', () async {
      final serverMessages = <Map<String, dynamic>>[
        {'role': 'user', 'content': 'whatever'},
        {'role': 'assistant', 'content': 'follow up'},
      ];
      fake = _FakeCoachApi(response: _resp(serverMessages));
      container = makeContainer(fake);
      final notifier = container.read(coachStateProvider.notifier)..start();
      notifier.updateSetup(_validSetup);

      await notifier.submitSetup();
      final state = container.read(coachStateProvider);
      expect(state.phase, CoachPhase.error);
      expect(state.errorCode, 'no_programme');
      expect(state.errorMessage,
          "Coach didn't return a programme. Please try again.");
    });

    test('submitSetup captures CoachException into error phase', () async {
      fake = _FakeCoachApi(
        error: CoachException('agent_error', 'Coach is having trouble.'),
      );
      container = makeContainer(fake);
      final notifier = container.read(coachStateProvider.notifier)..start();
      notifier.updateSetup(_validSetup);

      await notifier.submitSetup();
      final state = container.read(coachStateProvider);
      expect(state.phase, CoachPhase.error);
      expect(state.errorMessage, 'Coach is having trouble.');
      expect(state.errorCode, 'agent_error');
    });

    test('submitSetup with missing required field bails defensively',
        () async {
      fake = _FakeCoachApi();
      container = makeContainer(fake);
      final notifier = container.read(coachStateProvider.notifier)..start();
      await notifier.submitSetup();
      final state = container.read(coachStateProvider);
      expect(state.phase, CoachPhase.error);
      expect(state.errorCode, 'client_incomplete');
      expect(fake.calls, isEmpty);
    });

    test('retry returns to setup phase at the same step', () async {
      fake = _FakeCoachApi(
        error: CoachException('agent_error', 'oops'),
      );
      container = makeContainer(fake);
      final notifier = container.read(coachStateProvider.notifier)..start();
      notifier.updateSetup(_validSetup.copyWith(
        injuries: 'lower back',
        extraNotes: 'pm only',
      ));
      // Pretend the user is on the last step when submit fires.
      notifier.goToStep(5);
      await notifier.submitSetup();
      expect(container.read(coachStateProvider).phase, CoachPhase.error);

      final callsBefore = fake.calls.length;
      notifier.retry();
      final state = container.read(coachStateProvider);
      expect(state.phase, CoachPhase.setup);
      expect(state.setupStep, 5);
      expect(state.errorMessage, isNull);
      expect(state.setup.days, 4);
      expect(fake.calls.length, callsBefore,
          reason: 'retry must not auto-resend');
    });

    test('discard resets to initial intro state', () async {
      final serverMessages = <Map<String, dynamic>>[
        {'role': 'user', 'content': 'whatever'},
        {'role': 'assistant', 'content': 'done'},
      ];
      fake = _FakeCoachApi(
        response: _resp(serverMessages, programme: _programme),
      );
      container = makeContainer(fake);
      final notifier = container.read(coachStateProvider.notifier)..start();
      notifier.updateSetup(_validSetup);
      await notifier.submitSetup();

      notifier.discard();
      final state = container.read(coachStateProvider);
      expect(state.phase, CoachPhase.intro);
      expect(state.setupStep, 0);
      expect(state.setup.days, isNull);
      expect(state.messages, isEmpty);
      expect(state.proposedProgramme, isNull);
    });
  });
}

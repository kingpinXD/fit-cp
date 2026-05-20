import 'dart:convert';

import 'package:fit_cp/data/remote/coach_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('extractProposedProgramme', () {
    test('returns null when no tool message present', () {
      final messages = <Map<String, dynamic>>[
        {'role': 'user', 'content': 'hi'},
        {'role': 'assistant', 'content': 'asking some questions'},
      ];
      expect(extractProposedProgramme(messages), isNull);
    });

    test('returns null when latest tool result has status != ok', () {
      final messages = <Map<String, dynamic>>[
        {'role': 'user', 'content': 'hi'},
        {
          'role': 'tool',
          'tool_call_id': 'abc',
          'content': jsonEncode({
            'status': 'invalid',
            'errors': ['something']
          })
        },
      ];
      expect(extractProposedProgramme(messages), isNull);
    });

    test('returns inner programme map when status == ok', () {
      final programme = {
        'name': 'coach_2026_05_18',
        'blocks': [
          {
            'days': [
              {'name': 'Full Body', 'exercises': []},
            ]
          }
        ],
      };
      final messages = <Map<String, dynamic>>[
        {'role': 'user', 'content': 'build it'},
        {
          'role': 'tool',
          'tool_call_id': 'abc',
          'content': jsonEncode({'status': 'ok', 'programme': programme}),
        },
        {'role': 'assistant', 'content': 'here you go'},
      ];
      final result = extractProposedProgramme(messages);
      expect(result, isNotNull);
      expect(result!['name'], 'coach_2026_05_18');
    });
  });
}

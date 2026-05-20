import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

const String _coachBaseUrl =
    'https://fit-backend-1093127919791.us-central1.run.app';

const Duration _coachTimeout = Duration(minutes: 10);

/// Result of a single `/v1/agent/chat` round-trip. `proposedProgramme` is the
/// inner programme map if the agent emitted a `propose_programme` tool result
/// with `status: "ok"`, otherwise null and we stay in chat.
class CoachResponse {
  const CoachResponse({
    required this.reply,
    required this.messages,
    required this.proposedProgramme,
  });

  final String reply;
  final List<Map<String, dynamic>> messages;
  final Map<String, dynamic>? proposedProgramme;
}

/// Error surface for [CoachApi]. `userMessage` is the copy we show in the UI,
/// `code` is the server's `error.code` or a synthetic one for transport
/// failures.
class CoachException implements Exception {
  CoachException(this.code, this.userMessage);
  final String code;
  final String userMessage;

  @override
  String toString() => 'CoachException($code): $userMessage';
}

/// Reverse-scan a message trail for a `propose_programme` tool result. Returns
/// the inner programme map when `status == "ok"`, null otherwise. Shape per
/// `backend/docs/COACH_INTEGRATION_HANDOFF.md`.
Map<String, dynamic>? extractProposedProgramme(
  List<Map<String, dynamic>> messages,
) {
  for (final msg in messages.reversed) {
    if (msg['role'] != 'tool') continue;
    final content = msg['content'];
    if (content is! String) continue;
    try {
      final parsed = jsonDecode(content);
      if (parsed is! Map<String, dynamic>) continue;
      if (parsed['status'] == 'ok' &&
          parsed['programme'] is Map<String, dynamic>) {
        return parsed['programme'] as Map<String, dynamic>;
      }
    } catch (_) {
      continue;
    }
  }
  return null;
}

/// Token source — abstracted so tests can inject one without firing up
/// Firebase. Returns null when there's no signed-in user.
typedef CoachTokenProvider = Future<String?> Function({bool forceRefresh});

Future<String?> _defaultTokenProvider({bool forceRefresh = false}) async {
  try {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    return user.getIdToken(forceRefresh);
  } catch (_) {
    return null;
  }
}

class CoachApi {
  CoachApi({
    http.Client? client,
    CoachTokenProvider? tokenProvider,
    String baseUrl = _coachBaseUrl,
  })  : _client = client ?? http.Client(),
        _tokenProvider = tokenProvider ?? _defaultTokenProvider,
        _baseUrl = baseUrl;

  final http.Client _client;
  final CoachTokenProvider _tokenProvider;
  final String _baseUrl;

  Future<CoachResponse> chat(List<Map<String, dynamic>> messages) async {
    try {
      return await _send(messages, forceRefresh: false);
    } on CoachException catch (e) {
      // Single retry path: refresh the ID token once on 401 in case it expired.
      if (e.code != 'unauthorized') rethrow;
      return _send(messages, forceRefresh: true);
    }
  }

  Future<CoachResponse> _send(
    List<Map<String, dynamic>> messages, {
    required bool forceRefresh,
  }) async {
    final token = await _tokenProvider(forceRefresh: forceRefresh);
    if (token == null || token.isEmpty) {
      throw CoachException(
        'unauthorized',
        'Please sign in again.',
      );
    }
    final body = jsonEncode({'mode': 'coach', 'messages': messages});
    http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse('$_baseUrl/v1/agent/chat'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: body,
          )
          .timeout(_coachTimeout);
    } on TimeoutException {
      throw CoachException(
        'timeout',
        'Network problem. Check your connection and try again.',
      );
    } catch (_) {
      throw CoachException(
        'network',
        'Network problem. Check your connection and try again.',
      );
    }

    if (res.statusCode == 200) {
      // The server streams whitespace heartbeats while the agent loop runs
      // to keep the TCP socket warm on mobile networks; jsonDecode ignores
      // the leading whitespace. Agent-side failures land in the body as
      // {"error": {...}} with status 200 because the heartbeat already
      // committed the status line.
      final parsed = jsonDecode(res.body) as Map<String, dynamic>;
      final err = parsed['error'];
      if (err is Map<String, dynamic>) {
        final code = err['code'] as String? ?? 'unknown';
        throw _exceptionForCode(code, res.statusCode);
      }
      final reply = parsed['reply'] as String? ?? '';
      final raw = (parsed['messages'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>();
      return CoachResponse(
        reply: reply,
        messages: raw,
        proposedProgramme: extractProposedProgramme(raw),
      );
    }

    throw _mapErrorResponse(res);
  }

  CoachException _mapErrorResponse(http.Response res) {
    String code = 'unknown';
    try {
      final parsed = jsonDecode(res.body) as Map<String, dynamic>;
      final err = parsed['error'];
      if (err is Map<String, dynamic> && err['code'] is String) {
        code = err['code'] as String;
      }
    } catch (_) {
      // fall through with synthetic code
    }
    return _exceptionForCode(code, res.statusCode);
  }

  CoachException _exceptionForCode(String code, int statusCode) {
    switch (code) {
      case 'unauthorized':
        return CoachException('unauthorized', 'Please sign in again.');
      case 'invalid_mode':
      case 'invalid_request':
        return CoachException(code, 'Something went wrong. Try again.');
      case 'agent_max_iterations':
        return CoachException(
          code,
          "Couldn't generate a programme. Try rephrasing.",
        );
      case 'agent_error':
        return CoachException(
          code,
          'Coach is having trouble. Try again in a moment.',
        );
      default:
        if (statusCode == 401) {
          return CoachException('unauthorized', 'Please sign in again.');
        }
        if (statusCode >= 500) {
          return CoachException(
            'agent_error',
            'Coach is having trouble. Try again in a moment.',
          );
        }
        return CoachException(code, 'Something went wrong. Try again.');
    }
  }
}

final coachApiProvider = Provider<CoachApi>((ref) => CoachApi());

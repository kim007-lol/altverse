import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:au_reader/features/author/ai/ai_studio_models.dart';
import 'package:au_reader/core/services/api_service.dart';

void main() {
  Map<String, dynamic> fixture() => Map<String, dynamic>.from(
    jsonDecode(File('../contracts/ai-studio-fixture.json').readAsStringSync())
        as Map,
  );
  test('shared contract fixture preserves scope, revisions and quota', () {
    final state = AiStudioState.fromJson(
      fixture(),
      seriesId: 10,
      episodeId: 103,
    );
    expect(state.canGenerate, isTrue);
    expect(state.guards, {
      'expected_session_revision': 1,
      'expected_memory_revision': 4,
      'expected_canvas_fingerprint': 'fixture-canvas-v1',
    });
    expect(state.remaining('apply'), 3);
    expect(state.previousTail, 'Telepon Laras berdering.');
    expect(
      () => AiStudioState.fromJson(fixture(), seriesId: 11, episodeId: 103),
      throwsFormatException,
    );
  });
  test('incomplete AI output has a safe actionable explanation', () {
    final message = aiFailureMessage(
      ApiResponse(
        success: false,
        message: 'sensitive-upstream-canary',
        data: {'code': 'incomplete_output'},
      ),
    );
    expect(message, contains('terhenti sebelum selesai'));
    expect(message, contains('Drafmu belum diubah'));
    expect(message, contains('lebih singkat'));
    expect(
      RegExp(
        r'sensitive-upstream-canary|provider|token|6000|API',
      ).hasMatch(message),
      isFalse,
    );
  });
  test(
    'unconfigured provider fails closed without disabling manual memory',
    () {
      final data = fixture();
      data['capabilities'] = {
        'enabled': true,
        'configured': false,
        'can_generate': true,
      };
      final state = AiStudioState.fromJson(data, seriesId: 10, episodeId: 103);
      expect(state.canGenerate, isFalse);
      expect(state.canDigest, isFalse);
      expect(state.canApply, isFalse);
      expect(state.memoryRevision, 4);
    },
  );
  test(
    'configured but exhausted provider disables requests and preserves manual state',
    () {
      final data = fixture();
      data['capabilities'] = {
        'enabled': true,
        'configured': true,
        'available': false,
        'availability': 'exhausted',
        'can_generate': true,
        'can_digest': true,
        'can_apply': true,
      };
      final state = AiStudioState.fromJson(data, seriesId: 10, episodeId: 103);
      expect(state.canGenerate, isFalse);
      expect(state.canDigest, isFalse);
      expect(state.canApply, isTrue);
      expect(state.memoryRevision, 4);
      expect(
        aiFailureMessage(
          ApiResponse(
            success: false,
            message: '',
            data: {'code': 'provider_unavailable'},
          ),
        ),
        contains('sibuk'),
      );
      expect(
        aiFailureMessage(
          ApiResponse(success: false, message: '', data: {'code': 'not_found'}),
        ),
        contains('tidak ditemukan'),
      );
    },
  );
  test(
    'external digest capability does not enable native generation or apply',
    () {
      final data = fixture();
      data['capabilities'] = {
        'enabled': true,
        'configured': true,
        'can_generate': false,
        'can_digest': true,
        'can_apply': false,
      };
      final state = AiStudioState.fromJson(data, seriesId: 10, episodeId: 103);
      expect(state.canDigest, isTrue);
      expect(state.canGenerate, isFalse);
      expect(state.canApply, isFalse);
    },
  );
  test('blueprint edits and reorders never retain stale approval', () {
    final original = aiMap(fixture()['blueprint']);
    final changed = aiUpdateBeat(original, 0, {'description': 'Adegan baru'});
    expect(changed['approved'], isFalse);
    expect(aiMap(aiList(changed['beats']).first)['description'], 'Adegan baru');
    expect(
      aiMap(aiList(original['beats']).first)['description'],
      isNot('Adegan baru'),
    );
    final two = {
      ...changed,
      'beats': [
        ...aiList(changed['beats']),
        {'id': 'b2', 'title': 'Kedua'},
      ],
    };
    expect(aiMap(aiList(aiMoveBeat(two, 1, 0)['beats']).first)['id'], 'b2');
    expect(aiMap(aiList(two['beats']).first)['id'], 'b1');
  });
  test('job status, snapshot tickets and request ids fail safely', () {
    expect(
      AiStudioJob.fromJson({'id': 'j', 'status': 'succeeded'}).succeeded,
      isTrue,
    );
    expect(
      AiStudioJob.fromJson({'id': 'j', 'status': 'unknown'}).terminal,
      isTrue,
    );
    final ticket = AiCanvasTicket('7', 4);
    expect(ticket.matches('7', 4), isTrue);
    expect(ticket.matches('8', 4), isFalse);
    expect(ticket.matches('7', 5), isFalse);
    expect(
      aiRequestId(),
      matches(
        RegExp(
          r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
        ),
      ),
    );
  });
  test('contract errors explain action instead of exposing implementation', () {
    final response = ApiResponse(
      success: false,
      message: '',
      statusCode: 409,
      data: {'code': 'source_changed'},
    );
    expect(aiFailureMessage(response), contains('berubah'));
    expect(
      aiFailureMessage(
        ApiResponse(
          success: false,
          message: '',
          data: {'code': 'provider_unconfigured'},
        ),
      ),
      contains('belum'),
    );
    expect(
      aiFailureMessage(
        ApiResponse(
          success: false,
          message: 'Ringkasan maksimal 1.600 karakter.',
          data: {'code': 'needs_recap'},
        ),
      ),
      'Ringkasan maksimal 1.600 karakter.',
    );
    expect(
      aiFailureMessage(
        ApiResponse(
          success: false,
          message: '',
          data: {'code': 'attachment_limit'},
        ),
      ),
      contains('5 aktif per episode dan 20 per akun selama 24 jam'),
    );
  });
}

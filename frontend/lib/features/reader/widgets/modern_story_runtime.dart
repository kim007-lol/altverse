import '../../author/modern/modern_document.dart';

/// Matches the Web flow-state contract. Navigation never advances the story.
class ModernStoryRuntime {
  ModernStoryRuntime(Map<String, dynamic> raw, {this.ownerId = ''})
      : script = modernCopy(raw) {
    if (modernList(modernMap(script['flow'])['scenes']).isEmpty) {
      final list = <Map<String, dynamic>>[];
      for (final cp in modernList(script['checkpoints'])) {
        list.addAll(modernList(modernMap(cp)['scenes']).map(modernCopy));
      }
      for (var i = 0; i < list.length; i++) {
        list[i]['id'] = list[i]['id'] ?? 'legacy_$i';
      }
      for (var i = 0; i < list.length; i++) {
        final scene = list[i];
        final next = i + 1 < list.length ? list[i + 1]['id'] : '';
        scene.putIfAbsent('next', () => next);
        final options = modernList(scene['choices']).isNotEmpty
            ? modernList(scene['choices'])
            : modernList(scene['options']);
        if (options.isNotEmpty) {
          scene['type'] = 'choice';
          scene['choices'] = [
            for (final raw in options)
              {
                ...(raw is Map ? modernMap(raw) : {'text': '$raw'}),
                'to': modernMap(raw)['to'] ?? next,
              },
          ];
        }
      }
      if (list.isNotEmpty) {
        script['flow'] = {'start': list.first['id'], 'scenes': list};
      }
    }
    reset();
  }
  final Map<String, dynamic> script;
  final String ownerId;

  bool isOwnerSender(dynamic sender) {
    final s = '${sender ?? ''}'.trim();
    if (s.isEmpty) return false;
    if (s == 'me' || s == 'self' || s == 'owner') return true;
    return ownerId.isNotEmpty && s == ownerId;
  }

  bool _isDuplicateChoiceEcho(Map<String, dynamic> candidate) {
    if (modernFirstText([candidate['media_url']]).isNotEmpty) return false;
    if (history.isEmpty) return false;
    final prev = history.last;
    final prevId = '${prev['id'] ?? ''}';
    if (!prevId.endsWith(':choice')) return false;
    if (!isOwnerSender(candidate['sender'])) return false;
    final prevText = '${prev['text'] ?? ''}'.trim().toLowerCase();
    final nextText = '${candidate['text'] ?? ''}'.trim().toLowerCase();
    return prevText.isNotEmpty && nextText.isNotEmpty && prevText == nextText;
  }
  Map<String, dynamic> get flow {
    final f = modernMap(script['flow']);
    return {
      ...f,
      if (f['endings'] == null && script['endings'] is Map)
        'endings': script['endings'],
    };
  }

  List<Map<String, dynamic>> get scenes =>
      modernList(flow['scenes']).map(modernMap).toList();
  String sceneId = '';
  int messageIndex = 0, points = 0;
  bool finished = false;
  String? endingId, pendingTarget;
  List<Map<String, dynamic>> responses = [];
  final List<Map<String, dynamic>> history = [];
  final Map<String, int> choicesTaken = {};
  final Set<String> acceptedGates = {};
  Map<String, dynamic> get current =>
      scenes.where((s) => s['id'] == sceneId).firstOrNull ??
      <String, dynamic>{};
  String get type =>
      const {
        'linear': 'chat',
        'tweet': 'post_on_x',
        'x': 'post_on_x',
        'note': 'write_note',
        'instagram': 'open_instagram',
        'incoming_call': 'call',
        'reply_choices': 'choice',
        'blackout': 'ending',
        'image': 'photo',
      }['${current['type']}'] ??
      '${current['type'] ?? 'chat'}';
  List<Map<String, dynamic>> get messages {
    final rows = modernList(current['messages']).map(modernMap).toList();
    if (rows.any(
      (message) =>
          modernFirstText([message['text'], message['media_url']]).isNotEmpty,
    )) {
      return rows;
    }
    final text = modernFirstText([
      current['text'],
      current['dialogue'],
      current['content'],
    ]);
    return text.isNotEmpty
        ? [
            {
              ...current,
              'text': text,
              'sender': current['is_me'] == true || current['side'] == 'right'
                  ? 'me'
                  : current['sender'] ?? current['contact'] ?? 'them',
            },
          ]
        : [];
  }

  List<Map<String, dynamic>> get choices =>
      modernList(current['choices']).map(modernMap).toList();
  bool get allMessagesShown => messageIndex >= messages.length;
  bool get gateAccepted => acceptedGates.contains(sceneId);
  bool get requiresGate => const {
    'send_photo',
    'write_note',
    'post_on_x',
    'note_unlock',
    'mail',
    'call',
    'facetime',
  }.contains(type);
  bool get canChoose =>
      !finished &&
      pendingTarget == null &&
      allMessagesShown &&
      (type == 'choice' || choices.isNotEmpty) &&
      !choicesTaken.containsKey(sceneId);
  List<Map<String, dynamic>> get visibleMessages => history;
  Map<String, dynamic>? get ending =>
      endingId == null ? null : modernMap(modernMap(flow['endings'])[endingId]);
  void reset() {
    sceneId = modernFirstText([
      flow['start'],
      if (scenes.isNotEmpty) scenes.first['id'],
    ]);
    messageIndex = 0;
    points = 0;
    finished = scenes.isEmpty;
    endingId = null;
    pendingTarget = null;
    responses = [];
    history.clear();
    choicesTaken.clear();
    acceptedGates.clear();
  }

  void reveal() {
    if (finished) return;
    if (pendingTarget != null) {
      while (responses.isNotEmpty && _isDuplicateChoiceEcho(responses.first)) {
        responses.removeAt(0);
      }
      if (responses.isNotEmpty) {
        final line = responses.removeAt(0);
        history.add({
          ...line,
          'scene_id': sceneId,
          'contact': current['contact'],
          'id': '$sceneId:response:${history.length}',
        });
      } else {
        final target = pendingTarget!;
        pendingTarget = null;
        _move(target);
      }
      return;
    }
    if (!allMessagesShown) {
      if (messageIndex == 0 && _isDuplicateChoiceEcho(messages[0])) {
        messageIndex++;
        if (allMessagesShown) {
          reveal();
          return;
        }
      }
      final line = messages[messageIndex];
      history.add({
        ...line,
        'scene_id': sceneId,
        'contact': current['contact'],
        'app': line['app'] ?? current['app'],
        'id': '$sceneId:$messageIndex',
      });
      messageIndex++;
      return;
    }
    if (canChoose || requiresGate && !gateAccepted) return;
    advance();
  }

  void choose(int index, {String? replyText}) {
    if (!canChoose || index < 0 || index >= choices.length) return;
    final choice = choices[index];
    points += (choice['point'] as num?)?.toInt() ?? 0;
    choicesTaken[sceneId] = index;
    history.add({
      'sender': 'me',
      'text': replyText?.trim().isNotEmpty == true
          ? replyText!.trim()
          : choice['text'],
      'scene_id': sceneId,
      'contact': current['contact'],
      'app': current['app'],
      'id': '$sceneId:choice',
    });
    responses = modernList(choice['responses']).map(modernCopy).toList();
    while (responses.isNotEmpty && _isDuplicateChoiceEcho(responses.first)) {
      responses.removeAt(0);
    }
    if (responses.isNotEmpty && choice['delay_ms'] != null) {
      responses[0].putIfAbsent('delay_ms', () => choice['delay_ms']);
    }
    pendingTarget = '${choice['to'] ?? choice['next_scene'] ?? ''}';
  }

  bool acceptGate([String value = 'accepted']) {
    if (finished || gateAccepted || !allMessagesShown) return false;
    if (type == 'send_photo') {
      final expected = modernScenePhoto(current);
      if (expected.isEmpty || value.trim() != expected) return false;
    }
    if (type == 'note_unlock' &&
        value.trim().toLowerCase() !=
            '${current['passcode'] ?? current['unlock_code'] ?? current['target'] ?? ''}'
                .trim()
                .toLowerCase()) {
      return false;
    }
    if (['write_note', 'post_on_x', 'mail'].contains(type) &&
        value.trim().isEmpty) {
      return false;
    }
    acceptedGates.add(sceneId);
    return true;
  }

  void advance() {
    if (finished || canChoose || requiresGate && !gateAccepted) return;
    if (type == 'ending') {
      endingId =
          '${current['ending_id'] ?? current['target'] ?? current['id']}';
      _finish();
      return;
    }
    _move('${current['next'] ?? ''}');
  }

  void _move(String target) {
    final next = scenes.where((s) => s['id'] == target).firstOrNull;
    if (next == null) {
      if (modernMap(flow['endings']).containsKey(target)) endingId = target;
      _finish();
      return;
    }
    sceneId = target;
    messageIndex = 0;
    pendingTarget = null;
    responses = [];
    if (type == 'ending') {
      final explicit =
          '${current['ending_id'] ?? current['target'] ?? current['id']}';
      if (modernMap(flow['endings']).containsKey(explicit)) endingId = explicit;
      _finish();
    }
  }

  void _finish() {
    finished = true;
    final endings = modernMap(flow['endings']);
    if (endingId != null || endings.isEmpty) return;
    final ids = endings.keys.toList()..sort();
    final ranged = endings.entries.where((e) {
      final m = modernMap(e.value);
      return m.containsKey('min_points') || m.containsKey('max_points');
    }).toList();
    if (ranged.isNotEmpty) {
      final eligible =
          ranged.where((e) {
            final m = modernMap(e.value);
            final min = (m['min_points'] as num?)?.toInt();
            final max = (m['max_points'] as num?)?.toInt();
            return (min == null || points >= min) &&
                (max == null || points <= max);
          }).toList()..sort((a, b) {
            final delta =
                ((modernMap(b.value)['min_points'] as num?)?.toInt() ?? 0)
                    .compareTo(
                      (modernMap(a.value)['min_points'] as num?)?.toInt() ?? 0,
                    );
            return delta == 0 ? a.key.compareTo(b.key) : delta;
          });
      endingId = eligible.firstOrNull?.key;
      return;
    }
    if (flow['single_ending'] == true) {
      endingId = ids.first;
      return;
    }
    final threshold = (flow['ending_threshold'] as num?)?.toInt() ?? 0;
    endingId = threshold > 0 && points < threshold ? ids.last : ids.first;
  }

  Map<String, dynamic> snapshot() => {
    'scene_id': sceneId,
    'message_index': messageIndex,
    'points': points,
    'finished': finished,
    'ending_id': endingId ?? '',
    'pending_target': pendingTarget,
    'responses': responses,
    'history': history,
    'choices': choicesTaken,
    'gate_accepted': acceptedGates.toList(),
  };
  bool restore(dynamic raw) {
    final m = modernMap(raw);
    final id = '${m['scene_id'] ?? ''}';
    if (!scenes.any((s) => s['id'] == id)) return false;
    sceneId = id;
    messageIndex = ((m['message_index'] as num?)?.toInt() ?? 0).clamp(
      0,
      messages.length,
    );
    points = (m['points'] as num?)?.toInt() ?? 0;
    finished = m['finished'] == true;
    endingId = m['ending_id'] is String && m['ending_id'] != ''
        ? m['ending_id'] as String
        : null;
    pendingTarget = m['pending_target'] as String?;
    responses = modernList(m['responses']).map(modernCopy).toList();
    history
      ..clear()
      ..addAll(modernList(m['history']).map(modernCopy));
    choicesTaken.clear();
    if (m['choices'] is Map) {
      modernMap(m['choices']).forEach((k, v) {
        if (v is num) choicesTaken[k] = v.toInt();
      });
    } else {
      for (final old in modernList(m['choices'])) {
        final c = modernMap(old);
        choicesTaken['${c['scene_id']}'] =
            (c['choice_index'] as num?)?.toInt() ?? 0;
      }
    }
    acceptedGates
      ..clear()
      ..addAll(modernList(m['gate_accepted']).map((v) => '$v'));
    if (m['gate_accepted'] == true) acceptedGates.add(sceneId);
    return true;
  }
}

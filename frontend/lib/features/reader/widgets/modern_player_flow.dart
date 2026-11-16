import 'dart:convert';

/// Runtime alur (flow) untuk player AU Modern.
///
/// Logika alur sengaja dipisah dari widget supaya bisa diuji tanpa merender
/// UI. Perilakunya harus IDENTIK dengan `createFlowRuntime` di
/// `web_app/lib/au-schema.ts`. Kalau keduanya berbeda, pembaca web dan
/// pembaca aplikasi akan melihat cerita yang berbeda, dan itu bug yang sangat
/// sulit dilacak.
///
/// Dokumen lama yang hanya punya `checkpoints` tetap jalan: runtime mendeteksi
/// itu dan memberi tahu pemanggil lewat [usesLegacyCheckpoints], sehingga
/// player memakai jalur lama apa adanya.
class FlowRuntime {
  FlowRuntime._({
    required this.usesLegacyCheckpoints,
    required this.checkpoints,
    required Map<String, Map<String, dynamic>> scenesById,
    required Map<String, Map<String, dynamic>> endings,
    required int endingThreshold,
    required String startId,
  })  : _scenesById = scenesById,
        _endings = endings,
        _endingThreshold = endingThreshold,
        _startId = startId {
    if (!usesLegacyCheckpoints) {
      _current = scenesById[startId] ??
          (scenesById.isEmpty ? <String, dynamic>{} : scenesById.values.first);
    } else {
      _current = <String, dynamic>{};
    }
  }

  /// Membuat runtime dari dokumen naskah mentah.
  ///
  /// Menerima peta yang sudah di-decode maupun string JSON. Dokumen yang tidak
  /// bisa dibaca diperlakukan seperti dokumen kosong, bukan error, supaya
  /// player tidak pernah gagal tampil hanya karena naskah rusak.
  factory FlowRuntime.fromJson(dynamic raw) {
    final root = _asMap(raw);
    final flow = _asMap(root['flow']);
    final rawScenes = _asList(flow['scenes']);
    final checkpoints = _asList(root['checkpoints'])
        .map(_asMap)
        .where((m) => m.isNotEmpty)
        .toList(growable: false);

    final scenesById = <String, Map<String, dynamic>>{};
    for (final rawScene in rawScenes) {
      final scene = _asMap(rawScene);
      final id = _str(scene['id']).trim();
      if (id.isEmpty) continue;
      scenesById[id] = scene;
    }

    final endings = <String, Map<String, dynamic>>{};
    final rawEndings = _asMap(flow['endings']);
    for (final entry in rawEndings.entries) {
      final ending = _asMap(entry.value);
      if (ending.isNotEmpty) endings[entry.key.toString()] = ending;
    }

    final startId = _str(flow['start']).trim();

    return FlowRuntime._(
      usesLegacyCheckpoints: scenesById.isEmpty,
      checkpoints: checkpoints,
      scenesById: scenesById,
      endings: endings,
      endingThreshold: _int(flow['ending_threshold']),
      startId: startId.isEmpty ? (scenesById.keys.isEmpty ? '' : scenesById.keys.first) : startId,
    );
  }

  final Map<String, Map<String, dynamic>> _scenesById;
  final Map<String, Map<String, dynamic>> _endings;
  final int _endingThreshold;
  final String _startId;

  /// True bila dokumen tidak punya `flow`, sehingga player harus memakai jalur
  /// checkpoint lama.
  final bool usesLegacyCheckpoints;

  /// Daftar checkpoint mentah untuk jalur lama.
  final List<Map<String, dynamic>> checkpoints;

  Map<String, dynamic> _current = <String, dynamic>{};
  int _points = 0;
  Map<String, dynamic>? _resolvedEnding;
  bool _finished = false;

  /// Adegan yang sedang aktif. Kosong pada mode checkpoint lama.
  Map<String, dynamic> get current => _current;

  /// Id adegan yang sedang aktif.
  String get currentId => _str(_current['id']);

  /// Akumulasi poin dari pilihan yang sudah diambil.
  int get points => _points;

  /// Ending yang sudah terbuka, atau null bila ambang belum tercapai.
  Map<String, dynamic>? get resolvedEnding => _resolvedEnding;

  /// True bila cerita sudah selesai (adegan ending atau tidak ada tujuan lagi).
  bool get isFinished => _finished;

  /// Id adegan pembuka. Berguna untuk menyimpan dan memulihkan posisi.
  String get startId => _startId;

  /// Jumlah adegan yang bisa dicapai, untuk indikator progres.
  int get sceneCount => _scenesById.length;

  /// Berpindah ke adegan tujuan. Id kosong atau tidak dikenal menutup cerita,
  /// bukan melempar galat, supaya naskah yang belum lengkap tetap bisa dibaca.
  void _moveTo(String? id) {
    final target = (id ?? '').trim();
    if (target.isEmpty) {
      _finished = true;
      return;
    }
    final next = _scenesById[target];
    if (next == null) {
      _finished = true;
      return;
    }
    _current = next;
    if (_str(next['type']).toLowerCase() == 'ending') {
      _finished = true;
    }
  }

  /// Memilih cabang pada adegan aktif.
  ///
  /// Indeks di luar jangkauan diabaikan diam-diam: UI bisa saja menampilkan
  /// jumlah pilihan yang berbeda dari data setelah penyuntingan.
  void choose(int index) {
    if (usesLegacyCheckpoints) return;
    final choices = _asList(_current['choices']);
    if (index < 0 || index >= choices.length) return;
    final picked = _asMap(choices[index]);
    _points += _int(picked['point']);
    _resolveEnding();
    _moveTo(_str(picked['to']));
  }

  /// Maju mengikuti field `next`. Pada adegan ending, cerita ditutup.
  void advance() {
    if (usesLegacyCheckpoints) return;
    if (_str(_current['type']).toLowerCase() == 'ending') {
      _finished = true;
      return;
    }
    _moveTo(_str(_current['next']));
  }

  /// Membuka ending bila ambang poin sudah tercapai.
  ///
  /// Ending pertama yang terdaftar dipilih secara deterministik (urut kunci)
  /// supaya web dan aplikasi tidak pernah memilih ending yang berbeda.
  void _resolveEnding() {
    if (_resolvedEnding != null) return;
    if (_endingThreshold <= 0 || _points < _endingThreshold) return;
    final keys = _endings.keys.toList()..sort();
    if (keys.isEmpty) return;
    _resolvedEnding = _endings[keys.first];
  }

  /// Pilihan pada adegan aktif, siap dipakai UI.
  List<Map<String, dynamic>> get currentChoices => usesLegacyCheckpoints
      ? const <Map<String, dynamic>>[]
      : _asList(_current['choices']).map(_asMap).toList(growable: false);

  /// Membaca balasan yang ditulis penulis untuk sebuah pilihan.
  List<Map<String, dynamic>> responsesFor(int index) {
    final choices = currentChoices;
    if (index < 0 || index >= choices.length) return const [];
    return _asList(choices[index]['responses']).map(_asMap).toList(growable: false);
  }

  // ─── Helper pembacaan JSON yang tidak pernah melempar ───

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map((k, v) => MapEntry(k.toString(), v));
    }
    if (value is String && value.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map) {
          return decoded.map((k, v) => MapEntry(k.toString(), v));
        }
      } catch (_) {}
    }
    return <String, dynamic>{};
  }

  static List<dynamic> _asList(dynamic value) {
    if (value is List) return value;
    return const <dynamic>[];
  }

  static String _str(dynamic value) => value?.toString() ?? '';

  static int _int(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? 0;
    return 0;
  }
}
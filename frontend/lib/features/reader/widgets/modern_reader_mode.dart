bool shouldOpenModernReader({
  required String auType,
  required Map<String, dynamic> phoneConfig,
  required dynamic auScript,
  required int pageCount,
}) {
  if (auType.trim().toLowerCase() != 'modern') return false;
  if (pageCount == 0) return true;

  final script = auScript is Map ? auScript : const <String, dynamic>{};
  final flow = script['flow'];
  final flowScenes = flow is Map ? flow['scenes'] : null;
  final hasScript =
      (script['checkpoints'] is List && (script['checkpoints'] as List).isNotEmpty) ||
      (script['scenes'] is List && (script['scenes'] as List).isNotEmpty) ||
      (script['nodes'] is List && (script['nodes'] as List).isNotEmpty) ||
      (flowScenes is List && flowScenes.isNotEmpty);
  if (hasScript) return true;

  // Device styling and lock metadata alone should not hide previously
  // published image pages from readers of legacy Modern episodes.
  const contentKeys = {
    'apps',
    'app_status',
    'characters',
    'home_screen',
    'unread',
    'wallpapers',
  };
  return phoneConfig.entries.any((entry) {
    if (!contentKeys.contains(entry.key)) return false;
    final value = entry.value;
    if (value == null || value == false || value == '') return false;
    if (value is List || value is Map) return value.isNotEmpty;
    return true;
  });
}

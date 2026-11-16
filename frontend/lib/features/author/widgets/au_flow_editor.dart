import 'package:flutter/material.dart';
import '../models/au_modern_schema.dart';

/// Editor alur adegan dan percabangan untuk Studio AU Modern (skema v2).
class AuFlowEditor extends StatefulWidget {
  final AuFlow flow;
  final ValueChanged<AuFlow> onChanged;

  const AuFlowEditor({
    super.key,
    required this.flow,
    required this.onChanged,
  });

  @override
  State<AuFlowEditor> createState() => _AuFlowEditorState();
}

class _AuFlowEditorState extends State<AuFlowEditor> {
  late AuFlow _flow;

  @override
  void initState() {
    super.initState();
    _flow = widget.flow.copy();
  }

  @override
  void didUpdateWidget(covariant AuFlowEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.flow != widget.flow) {
      _flow = widget.flow.copy();
    }
  }

  void _emit() {
    widget.onChanged(_flow.copy());
  }

  void _addScene() {
    setState(() {
      final idx = _flow.scenes.length + 1;
      final id = 'scene_$idx';
      _flow.scenes.add(
        AuScene(
          id: id,
          type: 'chat',
          title: 'Adegan $idx',
        ),
      );
      if (_flow.start.isEmpty) {
        _flow.start = id;
      }
    });
    _emit();
  }

  List<String> _collectWarnings(AuScene scene, Set<String> knownIds) {
    final warnings = <String>[];
    final nextTarget = scene.next.trim();
    if (nextTarget.isNotEmpty && !knownIds.contains(nextTarget)) {
      warnings.add(
        'Adegan "${scene.id}" mengarah ke adegan yang tidak ada ($nextTarget).',
      );
    }
    if (scene.type == 'choice') {
      if (scene.choices.isEmpty) {
        warnings.add(
          'Adegan pilihan "${scene.id}" harus punya minimal satu pilihan.',
        );
      }
      for (final ch in scene.choices) {
        final target = ch.to.trim();
        if (target.isEmpty || !knownIds.contains(target)) {
          warnings.add(
            'Pilihan "${ch.text}" mengarah ke adegan yang tidak ada ($target).',
          );
        }
      }
    }
    return warnings;
  }

  @override
  Widget build(BuildContext context) {
    final knownIds = _flow.sceneIds.toSet();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Alur Adegan',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              ElevatedButton.icon(
                key: const Key('au_flow_add_scene'),
                onPressed: _addScene,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Tambah adegan'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (int i = 0; i < _flow.scenes.length; i++)
            _buildSceneCard(_flow.scenes[i], knownIds),
        ],
      ),
    );
  }

  Widget _buildSceneCard(AuScene scene, Set<String> knownIds) {
    final warnings = _collectWarnings(scene, knownIds);
    final displayTitle = scene.title.isNotEmpty ? scene.title : scene.id;
    final dropdownIds = <String>{
      ...knownIds,
      for (final ch in scene.choices)
        if (ch.to.isNotEmpty) ch.to,
    }.toList();

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    displayTitle,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Chip(label: Text(scene.type)),
              ],
            ),
            if (scene.type == 'choice' && scene.choices.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (int c = 0; c < scene.choices.length; c++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Expanded(child: Text(scene.choices[c].text)),
                      const SizedBox(width: 8),
                      if (dropdownIds.isNotEmpty)
                        DropdownButton<String>(
                          key: Key('au_choice_to_${scene.id}_$c'),
                          value: dropdownIds.contains(scene.choices[c].to)
                              ? scene.choices[c].to
                              : dropdownIds.first,
                          items: [
                            for (final targetId in dropdownIds)
                              DropdownMenuItem(
                                value: targetId,
                                child: Text('-> $targetId'),
                              ),
                          ],
                          onChanged: (nextId) {
                            if (nextId == null) return;
                            setState(() => scene.choices[c].to = nextId);
                            _emit();
                          },
                        )
                      else
                        Text('-> ${scene.choices[c].to}'),
                    ],
                  ),
                ),
            ],
            for (final warning in warnings)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  warning,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

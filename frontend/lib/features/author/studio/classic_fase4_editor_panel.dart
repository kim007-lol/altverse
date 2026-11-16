import 'package:flutter/material.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/image_service.dart';
import '../../../core/utils/user_message.dart';
import 'classic_studio_logic.dart';

class ClassicFase4EditorPanel extends StatefulWidget {
  const ClassicFase4EditorPanel({
    super.key,
    required this.seriesId,
    required this.episodeId,
    required this.panelUid,
    required this.panel,
    required this.onPatchDoc,
    required this.onPanelsAdded,
  });

  final int seriesId;
  final int episodeId;
  final String panelUid;
  final Map<String, dynamic> panel;
  final void Function(Map<String, dynamic> patch) onPatchDoc;
  final void Function(List<Map<String, dynamic>> createdPanels) onPanelsAdded;

  @override
  State<ClassicFase4EditorPanel> createState() =>
      _ClassicFase4EditorPanelState();
}

class _ClassicFase4EditorPanelState extends State<ClassicFase4EditorPanel> {
  late final TextEditingController _partLabelCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _subtitleCtrl;
  late final TextEditingController _captionCtrl;
  late final TextEditingController _assetLabelCtrl;

  List<Map<String, dynamic>> _assets = const [];
  String _assetFilter = '';
  String _uploadAssetType = 'scene';
  bool _loadingAssets = false;
  bool _uploading = false;

  Map<String, dynamic> get _doc =>
      (widget.panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {};

  String get _skin =>
      ClassicStudioLogic.normalizeImageSkin(widget.panel['skin']?.toString());

  @override
  void initState() {
    super.initState();
    _partLabelCtrl = TextEditingController();
    _titleCtrl = TextEditingController();
    _subtitleCtrl = TextEditingController();
    _captionCtrl = TextEditingController();
    _assetLabelCtrl = TextEditingController();
    _syncControllers();
    _loadAssets();
  }

  @override
  void didUpdateWidget(covariant ClassicFase4EditorPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.panelUid != widget.panelUid) {
      _syncControllers();
    }
  }

  void _syncControllers() {
    final doc = ClassicStudioLogic.extractImageSlideDoc(_doc);
    _partLabelCtrl.text = (doc['partLabel'] ?? '').toString();
    _titleCtrl.text = (doc['title'] ?? '').toString();
    _subtitleCtrl.text = (doc['subtitle'] ?? '').toString();
    _captionCtrl.text = (doc['caption'] ?? '').toString();
  }

  @override
  void dispose() {
    _partLabelCtrl.dispose();
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _captionCtrl.dispose();
    _assetLabelCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAssets() async {
    if (widget.seriesId <= 0) return;
    setState(() => _loadingAssets = true);
    try {
      final qs = _assetFilter.isNotEmpty
          ? '?asset_type=${Uri.encodeComponent(_assetFilter)}'
          : '';
      final res = await ApiService.get(
        '${ApiEndpoints.authorSeriesClassicAssets(widget.seriesId)}$qs',
      );
      if (res.success && res.payload is Map) {
        final list = (res.payload['assets'] as List?) ?? const [];
        if (mounted) {
          setState(() {
            _assets = list
                .whereType<Map>()
                .map((m) => Map<String, dynamic>.from(m.cast<String, dynamic>()))
                .toList();
          });
        }
      }
    } finally {
      if (mounted) setState(() => _loadingAssets = false);
    }
  }

  Future<void> _pickAndUploadSingle({int? collageSlot}) async {
    final file = await ImageService.pickForUpload();
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      final up = await ApiService.uploadMedia(file);
      final path = up.payload is Map ? up.payload['path']?.toString() : null;
      if (!up.success || path == null || path.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(userMessage(up))),
          );
        }
        return;
      }
      _applyAssetKeyToPanel(path, collageSlot: collageSlot);
    } finally {
      ImageService.cleanupTemp([file]);
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _applyAssetKeyToPanel(String r2Key, {int? collageSlot}) {
    final doc = ClassicStudioLogic.extractImageSlideDoc(_doc);
    if (_skin == 'photo_collage') {
      final photos = List<String>.from((doc['photos'] as List?) ?? const []);
      if (collageSlot != null && collageSlot >= 0 && collageSlot < 4) {
        while (photos.length <= collageSlot) {
          photos.add('');
        }
        photos[collageSlot] = r2Key;
        widget.onPatchDoc({
          'photos': photos.where((p) => p.isNotEmpty).take(4).toList(),
        });
      } else {
        widget.onPatchDoc({
          'photos': [...photos, r2Key].take(4).toList(),
        });
      }
      return;
    }
    widget.onPatchDoc({'imageUrl': r2Key});
  }

  Future<void> _quickUploadMultiSlides() async {
    if (widget.episodeId <= 0) return;
    final files = await ImageService.pickMultipleForUpload(maxImages: 20);
    if (files.isEmpty) return;
    setState(() => _uploading = true);
    try {
      final doc = ClassicStudioLogic.extractImageSlideDoc(_doc);
      final items = <Map<String, dynamic>>[];
      for (final f in files.take(20)) {
        final up = await ApiService.uploadMedia(f);
        final path = up.payload is Map ? up.payload['path']?.toString() : null;
        if (up.success && path != null && path.isNotEmpty) {
          items.add({
            'r2_key': path,
            'mime_type': up.payload['mime']?.toString() ?? 'image/webp',
            'effect': doc['effect'],
          });
        }
      }
      if (items.isEmpty) return;
      final sync = await ApiService.post(
        ApiEndpoints.authorEpisodeClassicUploadSlides(widget.episodeId),
        body: {'items': items},
      );
      if (sync.success && sync.payload is Map) {
        final rawPanels = (sync.payload['panels'] as List?) ?? const [];
        final added = rawPanels
            .whereType<Map>()
            .map((p) => Map<String, dynamic>.from(p.cast<String, dynamic>()))
            .toList();
        widget.onPanelsAdded(added);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${added.length} foto ditambahkan ke Studio & Carousel!',
              ),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(userMessage(sync))),
        );
      }
    } finally {
      ImageService.cleanupTemp(files);
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _uploadAssetToBank() async {
    if (widget.seriesId <= 0) return;
    final file = await ImageService.pickForUpload();
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      final res = await ApiService.multipart(
        ApiEndpoints.authorSeriesClassicAssets(widget.seriesId),
        files: {'file': file},
        fields: {
          'asset_type': _uploadAssetType,
          if (_assetLabelCtrl.text.trim().isNotEmpty)
            'label': _assetLabelCtrl.text.trim(),
        },
      );
      if (res.success) {
        _assetLabelCtrl.clear();
        await _loadAssets();
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(userMessage(res))),
        );
      }
    } finally {
      ImageService.cleanupTemp([file]);
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _deleteAsset(int assetId) async {
    if (widget.seriesId <= 0) return;
    final res = await ApiService.delete(
      ApiEndpoints.authorSeriesClassicAssetDelete(widget.seriesId, assetId),
    );
    if (res.success && mounted) {
      setState(() {
        _assets = _assets.where((a) => a['id'] != assetId).toList();
      });
    }
  }

  InputDecoration _darkInput(String label) => InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70, fontSize: 12),
        border: const OutlineInputBorder(),
        isDense: true,
      );

  @override
  Widget build(BuildContext context) {
    final doc = ClassicStudioLogic.extractImageSlideDoc(_doc);
    final effect = (doc['effect'] ?? 'none').toString();
    final crop = (doc['crop'] as Map<String, double>?) ??
        const {'x': 0.0, 'y': 0.0, 'zoom': 1.0};
    final photos = (doc['photos'] as List?)?.cast<String>() ?? const <String>[];
    final layout = (doc['collageLayout'] ?? '2_h').toString();
    final slotCount = layout == '4_grid'
        ? 4
        : layout == '3_grid'
            ? 3
            : 2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: _uploading ? null : _quickUploadMultiSlides,
              icon: const Icon(Icons.upload_file, size: 16),
              label: Text(
                _uploading ? 'Mengunggah...' : 'Quick Upload Banyak Foto',
              ),
            ),
            if (_skin != 'photo_collage')
              OutlinedButton.icon(
                onPressed: _uploading ? null : () => _pickAndUploadSingle(),
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
                label: Text(
                  (doc['imageUrl'] ?? '').toString().isNotEmpty
                      ? 'Ganti Foto Slide'
                      : 'Pilih Foto Slide',
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (_skin == 'cover_title') ...[
          TextField(
            controller: _partLabelCtrl,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: _darkInput('Label Part (mis. PART 01)'),
            onChanged: (v) => widget.onPatchDoc({'partLabel': v}),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _titleCtrl,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: _darkInput('Judul Episode / Part'),
            onChanged: (v) => widget.onPatchDoc({'title': v}),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _subtitleCtrl,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: _darkInput('Subjudul singkat'),
            onChanged: (v) => widget.onPatchDoc({'subtitle': v}),
          ),
        ] else ...[
          if (_skin == 'photo_collage') ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: const [
                ('2_h', '2 Horisontal'),
                ('2_v', '2 Vertikal'),
                ('3_grid', '3 Grid'),
                ('4_grid', '4 Grid'),
              ]
                  .map(
                    (lay) => ChoiceChip(
                      label: Text(lay.$2),
                      selected: layout == lay.$1,
                      onSelected: (_) =>
                          widget.onPatchDoc({'collageLayout': lay.$1}),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(
                slotCount,
                (idx) => OutlinedButton.icon(
                  onPressed: _uploading
                      ? null
                      : () => _pickAndUploadSingle(collageSlot: idx),
                  icon: const Icon(Icons.image_outlined, size: 15),
                  label: Text(
                    idx < photos.length
                        ? 'Ganti Foto #${idx + 1}'
                        : 'Foto #${idx + 1}',
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          TextField(
            controller: _captionCtrl,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: _darkInput('Keterangan / Caption foto'),
            onChanged: (v) => widget.onPatchDoc({'caption': v}),
          ),
        ],
        const SizedBox(height: 12),
        const Text(
          'Efek Visual Non-Destruktif',
          style: TextStyle(color: Colors.white70, fontSize: 12),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: ClassicStudioLogic.photoEffects
              .map(
                (fx) => ChoiceChip(
                  label: Text(fx['label']!),
                  selected: effect == fx['id'],
                  onSelected: (_) => widget.onPatchDoc({'effect': fx['id']}),
                ),
              )
              .toList(),
        ),
        if (_skin != 'photo_collage') ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                'Crop & Pan (${(crop['zoom'] ?? 1.0).toStringAsFixed(1)}x)',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => widget.onPatchDoc({
                  'crop': {'x': 0.0, 'y': 0.0, 'zoom': 1.0},
                }),
                icon: const Icon(Icons.refresh, size: 15),
                label: const Text('Reset'),
              ),
            ],
          ),
          Slider(
            min: 1.0,
            max: 3.0,
            divisions: 20,
            value: (crop['zoom'] ?? 1.0).clamp(1.0, 3.0),
            label: '${(crop['zoom'] ?? 1.0).toStringAsFixed(1)}x',
            onChanged: (v) => widget.onPatchDoc({
              'crop': ClassicStudioLogic.clampCropTransform({...crop, 'zoom': v}),
            }),
          ),
          Slider(
            min: -0.5,
            max: 0.5,
            divisions: 20,
            value: (crop['x'] ?? 0.0).clamp(-0.5, 0.5),
            label: 'X ${(crop['x'] ?? 0.0).toStringAsFixed(2)}',
            onChanged: (v) => widget.onPatchDoc({
              'crop': ClassicStudioLogic.clampCropTransform({...crop, 'x': v}),
            }),
          ),
          Slider(
            min: -0.5,
            max: 0.5,
            divisions: 20,
            value: (crop['y'] ?? 0.0).clamp(-0.5, 0.5),
            label: 'Y ${(crop['y'] ?? 0.0).toStringAsFixed(2)}',
            onChanged: (v) => widget.onPatchDoc({
              'crop': ClassicStudioLogic.clampCropTransform({...crop, 'y': v}),
            }),
          ),
        ],
        if (widget.seriesId > 0) ...[
          const Divider(color: Colors.white12, height: 24),
          Row(
            children: [
              Text(
                'Bank Aset Seri (${_assets.length})',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              DropdownButton<String>(
                value: _assetFilter,
                dropdownColor: const Color(0xFF1C202B),
                style: const TextStyle(color: Colors.white, fontSize: 12),
                items: const [
                  DropdownMenuItem(value: '', child: Text('Semua')),
                  DropdownMenuItem(value: 'scene', child: Text('Scene')),
                  DropdownMenuItem(value: 'backdrop', child: Text('Backdrop')),
                  DropdownMenuItem(value: 'prop', child: Text('Properti')),
                  DropdownMenuItem(value: 'character', child: Text('Karakter')),
                ],
                onChanged: (v) {
                  setState(() => _assetFilter = v ?? '');
                  _loadAssets();
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              DropdownButton<String>(
                value: _uploadAssetType,
                dropdownColor: const Color(0xFF1C202B),
                style: const TextStyle(color: Colors.white, fontSize: 12),
                items: const [
                  DropdownMenuItem(value: 'scene', child: Text('Scene')),
                  DropdownMenuItem(value: 'backdrop', child: Text('Backdrop')),
                  DropdownMenuItem(value: 'prop', child: Text('Properti')),
                  DropdownMenuItem(value: 'character', child: Text('Karakter')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _uploadAssetType = v);
                },
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _assetLabelCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                  decoration: _darkInput('Label aset...'),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _uploading ? null : _uploadAssetToBank,
                child: const Text('Simpan'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_loadingAssets)
            const Padding(
              padding: EdgeInsets.all(8),
              child: LinearProgressIndicator(),
            )
          else if (_assets.isEmpty)
            const Text(
              'Belum ada aset di Bank Seri.',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            )
          else
            SizedBox(
              height: 82,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _assets.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, idx) {
                  final asset = _assets[idx];
                  final key = (asset['r2_key'] ?? '').toString();
                  final url = ApiService.getImageUrl(key);
                  final id = (asset['id'] as num?)?.toInt() ?? 0;
                  return Stack(
                    children: [
                      InkWell(
                        onTap: () => _applyAssetKeyToPanel(key),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 76,
                            height: 76,
                            color: const Color(0xFF161A23),
                            child: Image.network(
                              url,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.image_outlined,
                                color: Colors.white38,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 2,
                        right: 2,
                        child: InkWell(
                          onTap: id > 0 ? () => _deleteAsset(id) : null,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                              color: Colors.black54,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close,
                              size: 13,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
        ],
      ],
    );
  }
}


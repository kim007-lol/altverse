import 'package:flutter/material.dart';
import '../models/au_modern_schema.dart';

/// Editor konfigurasi perangkat ponsel untuk Studio AU Modern (skema v2).
class AuDeviceEditor extends StatefulWidget {
  final AuDevice device;
  final List<String> wallpapers;
  final ValueChanged<AuDevice> onChanged;

  const AuDeviceEditor({
    super.key,
    required this.device,
    this.wallpapers = const <String>[],
    required this.onChanged,
  });

  @override
  State<AuDeviceEditor> createState() => _AuDeviceEditorState();
}

class _AuDeviceEditorState extends State<AuDeviceEditor> {
  late AuDevice _device;
  late TextEditingController _nameCtrl;
  late TextEditingController _pageTitleCtrl;
  late TextEditingController _startDateCtrl;
  late TextEditingController _startClockCtrl;
  late TextEditingController _passcodeCtrl;
  late TextEditingController _passcodeClueCtrl;
  String? _passcodeError;

  @override
  void initState() {
    super.initState();
    _device = widget.device.copy();
    _nameCtrl = TextEditingController(text: _device.name);
    _pageTitleCtrl = TextEditingController(text: _device.pageTitle);
    _startDateCtrl = TextEditingController(text: _device.startDate);
    _startClockCtrl = TextEditingController(text: _device.startClock);
    _passcodeCtrl = TextEditingController(text: _device.passcode);
    _passcodeClueCtrl = TextEditingController(text: _device.passcodeClue);
    _passcodeError = _validatePasscode(_device.passcode);
  }

  @override
  void didUpdateWidget(covariant AuDeviceEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.device != widget.device) {
      _device = widget.device.copy();
      if (_nameCtrl.text != _device.name) _nameCtrl.text = _device.name;
      if (_pageTitleCtrl.text != _device.pageTitle) {
        _pageTitleCtrl.text = _device.pageTitle;
      }
      if (_startDateCtrl.text != _device.startDate) {
        _startDateCtrl.text = _device.startDate;
      }
      if (_startClockCtrl.text != _device.startClock) {
        _startClockCtrl.text = _device.startClock;
      }
      if (_passcodeCtrl.text != _device.passcode) {
        _passcodeCtrl.text = _device.passcode;
        _passcodeError = _validatePasscode(_device.passcode);
      }
      if (_passcodeClueCtrl.text != _device.passcodeClue) {
        _passcodeClueCtrl.text = _device.passcodeClue;
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _pageTitleCtrl.dispose();
    _startDateCtrl.dispose();
    _startClockCtrl.dispose();
    _passcodeCtrl.dispose();
    _passcodeClueCtrl.dispose();
    super.dispose();
  }

  String? _validatePasscode(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    for (final code in value.codeUnits) {
      if (code < 0x30 || code > 0x39) {
        return 'Kode buka hanya boleh berisi angka.';
      }
    }
    if (value.length < auPasscodeMinLength ||
        value.length > auPasscodeMaxLength) {
      return 'Kode buka harus $auPasscodeMinLength sampai $auPasscodeMaxLength digit.';
    }
    return null;
  }

  void _emitChange() {
    widget.onChanged(_device.copy());
  }

  @override
  Widget build(BuildContext context) {
    final frameValue =
        (_device.frame == 'android') ? 'android' : 'iphone';
    final appearanceValue =
        (_device.appearance == 'dark') ? 'dark' : 'light';
    final fontValue = const {'default', 'inter', 'lora'}
            .contains(_device.fontFamily)
        ? _device.fontFamily
        : 'default';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Nama perangkat'),
          const SizedBox(height: 6),
          TextField(
            key: const Key('au_device_name'),
            controller: _nameCtrl,
            maxLength: 100,
            decoration: const InputDecoration(
              hintText: 'Contoh: HP Minji',
            ),
            onChanged: (val) {
              _device.name = val;
              _emitChange();
            },
          ),
          const SizedBox(height: 12),
          const Text('Judul halaman browser'),
          const SizedBox(height: 6),
          TextField(
            key: const Key('au_device_page_title'),
            controller: _pageTitleCtrl,
            maxLength: 200,
            decoration: const InputDecoration(
              hintText: 'Judul tab browser pembaca',
            ),
            onChanged: (val) {
              _device.pageTitle = val;
              _emitChange();
            },
          ),
          const SizedBox(height: 12),
          const Text('Tanggal cerita'),
          const SizedBox(height: 6),
          TextField(
            key: const Key('au_device_start_date'),
            controller: _startDateCtrl,
            decoration: const InputDecoration(
              hintText: 'Contoh: Sabtu, 4 November',
            ),
            onChanged: (val) {
              _device.startDate = val;
              _emitChange();
            },
          ),
          const SizedBox(height: 12),
          const Text('Jam mulai cerita'),
          const SizedBox(height: 6),
          TextField(
            key: const Key('au_device_start_minute'),
            controller: _startClockCtrl,
            decoration: const InputDecoration(
              hintText: 'HH:MM (contoh 23:15)',
            ),
            onChanged: (val) {
              _device.startMinute = auClockToMinute(val);
              _emitChange();
            },
          ),
          const SizedBox(height: 12),
          const Text('Kode buka'),
          const SizedBox(height: 6),
          TextField(
            key: const Key('au_device_passcode'),
            controller: _passcodeCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              hintText: '4 sampai 8 digit angka',
              errorText: _passcodeError,
            ),
            onChanged: (val) {
              setState(() {
                _device.passcode = val;
                _passcodeError = _validatePasscode(val);
              });
              _emitChange();
            },
          ),
          const SizedBox(height: 12),
          const Text('Petunjuk kode buka'),
          const SizedBox(height: 6),
          TextField(
            key: const Key('au_device_passcode_clue'),
            controller: _passcodeClueCtrl,
            decoration: const InputDecoration(
              hintText: 'Petunjuk untuk pembaca di lock screen',
            ),
            onChanged: (val) {
              _device.passcodeClue = val;
              _emitChange();
            },
          ),
          const SizedBox(height: 12),
          const Text('Jenis bingkai'),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            key: const Key('au_device_frame'),
            initialValue: frameValue,
            items: const [
              DropdownMenuItem(value: 'iphone', child: Text('iPhone')),
              DropdownMenuItem(value: 'android', child: Text('Android')),
            ],
            onChanged: (val) {
              if (val == null) return;
              setState(() => _device.frame = val);
              _emitChange();
            },
          ),
          const SizedBox(height: 12),
          const Text('Tema ponsel'),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            key: const Key('au_device_appearance'),
            initialValue: appearanceValue,
            items: const [
              DropdownMenuItem(value: 'light', child: Text('Terang')),
              DropdownMenuItem(value: 'dark', child: Text('Gelap')),
            ],
            onChanged: (val) {
              if (val == null) return;
              setState(() => _device.appearance = val);
              _emitChange();
            },
          ),
          const SizedBox(height: 12),
          const Text('Font perangkat'),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            key: const Key('au_device_font'),
            initialValue: fontValue,
            items: const [
              DropdownMenuItem(value: 'default', child: Text('Default')),
              DropdownMenuItem(value: 'inter', child: Text('Inter')),
              DropdownMenuItem(value: 'lora', child: Text('Lora')),
            ],
            onChanged: (val) {
              if (val == null) return;
              setState(() => _device.fontFamily = val);
              _emitChange();
            },
          ),
          if (widget.wallpapers.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Pilihan wallpaper'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final wp in widget.wallpapers)
                  ChoiceChip(
                    label: Text(wp),
                    selected: _device.wallpapers.contains(wp),
                    onSelected: (_) {
                      setState(() => _device.wallpapers = <String>[wp]);
                      _emitChange();
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

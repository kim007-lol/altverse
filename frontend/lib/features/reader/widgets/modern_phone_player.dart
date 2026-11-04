import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';

// ═══════════════════════════════════════════════════════════════════════════
// SEALED FINITE STATE MACHINE (FSM) UNTUK SIMULASI HP AU MODERN
// ═══════════════════════════════════════════════════════════════════════════

sealed class ModernPhoneState {
  const ModernPhoneState();
}

class LockscreenPhoneState extends ModernPhoneState {
  const LockscreenPhoneState();
}

class PasscodePhoneState extends ModernPhoneState {
  const PasscodePhoneState();
}

class HomescreenPhoneState extends ModernPhoneState {
  const HomescreenPhoneState();
}

class MessagesAppPhoneState extends ModernPhoneState {
  const MessagesAppPhoneState();
}

class InstagramAppPhoneState extends ModernPhoneState {
  const InstagramAppPhoneState();
}

class NotesAppPhoneState extends ModernPhoneState {
  const NotesAppPhoneState();
}

class PhotosAppPhoneState extends ModernPhoneState {
  const PhotosAppPhoneState();
}

class SafariCheckpointPhoneState extends ModernPhoneState {
  const SafariCheckpointPhoneState();
}

class IncomingCallPhoneState extends ModernPhoneState {
  final Map<String, dynamic> callScene;
  final bool accepted;
  const IncomingCallPhoneState({required this.callScene, this.accepted = false});
}

class EndingBlackoutPhoneState extends ModernPhoneState {
  final String text;
  const EndingBlackoutPhoneState({required this.text});
}

// ═══════════════════════════════════════════════════════════════════════════
// AU KLASIK BLOCK RENDERER (CHAT WA/IMESSAGE, TWEET X, NARASI, IMAGE)
// ═══════════════════════════════════════════════════════════════════════════

class ClassicAuBlockList extends StatelessWidget {
  final List<dynamic> blocks;
  final List<dynamic> characters;
  final AppThemeTokens tokens;
  final Widget? footer;

  const ClassicAuBlockList({
    super.key,
    required this.blocks,
    required this.characters,
    required this.tokens,
    this.footer,
  });

  Map<String, dynamic>? _findCharacter(String? nameOrHandle) {
    if (nameOrHandle == null || nameOrHandle.isEmpty) return null;
    final key = nameOrHandle.toLowerCase();
    for (final raw in characters) {
      if (raw is Map) {
        final n = (raw['name'] ?? '').toString().toLowerCase();
        final h = (raw['handle'] ?? '').toString().toLowerCase();
        if (n == key || h == key) return Map<String, dynamic>.from(raw);
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 76, 16, 110),
      itemCount: blocks.length + (footer != null ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == blocks.length) {
          return Padding(padding: const EdgeInsets.only(top: 20), child: footer);
        }
        final raw = blocks[index];
        if (raw is! Map) return const SizedBox.shrink();
        final block = Map<String, dynamic>.from(raw);
        final type = (block['type'] ?? 'chat').toString().toLowerCase();

        switch (type) {
          case 'tweet':
            return _buildTweetBlock(block);
          case 'narasi':
          case 'narrative':
            return _buildNarasiBlock(block);
          case 'image':
            return _buildImageBlock(block);
          case 'chat':
          default:
            return _buildChatBlock(block);
        }
      },
    );
  }

  Widget _buildChatBlock(Map<String, dynamic> block) {
    final sender = (block['sender'] ?? 'Karakter').toString();
    final charData = _findCharacter(sender);
    final isMe = block['side'] == 'right' || block['is_me'] == true;
    final text = (block['text'] ?? '').toString();
    final time = (block['time'] ?? '21:04').toString();
    final isDeleted = block['deleted'] == true;
    final isVoice = block['voice_note'] == true;

    final bubbleColor = isMe ? tokens.accent : tokens.surface;
    final textColor = isMe ? AppTheme.onColor(tokens.accent) : tokens.textPrimary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 4, bottom: 3),
            child: Text(
              charData != null && (charData['handle'] ?? '').toString().isNotEmpty
                  ? '$sender (@${charData['handle']})'
                  : sender,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: tokens.textSecondary),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(14),
                  topRight: const Radius.circular(14),
                  bottomLeft: Radius.circular(isMe ? 14 : 3),
                  bottomRight: Radius.circular(isMe ? 3 : 14),
                ),
                border: Border.all(color: tokens.border, width: 1.5),
                boxShadow: [BoxShadow(color: tokens.border.withValues(alpha: 0.25), offset: const Offset(2, 2))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (isDeleted)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.block_rounded, size: 14, color: textColor.withValues(alpha: 0.7)),
                        const SizedBox(width: 6),
                        Text(
                          'Pesan ini telah dihapus',
                          style: TextStyle(
                            fontSize: 13,
                            fontStyle: FontStyle.italic,
                            color: textColor.withValues(alpha: 0.75),
                          ),
                        ),
                      ],
                    )
                  else if (isVoice)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.play_circle_fill_rounded, size: 24, color: textColor),
                        const SizedBox(width: 8),
                        Container(
                          width: 110,
                          height: 4,
                          decoration: BoxDecoration(
                            color: textColor.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          text.isEmpty ? '0:14' : text,
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: textColor),
                        ),
                      ],
                    )
                  else
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(text, style: TextStyle(fontSize: 13.5, height: 1.4, color: textColor)),
                    ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(time, style: TextStyle(fontSize: 9.5, color: textColor.withValues(alpha: 0.7))),
                      if (isMe) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.done_all_rounded, size: 13, color: textColor.withValues(alpha: 0.9)),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTweetBlock(Map<String, dynamic> block) {
    final sender = (block['sender'] ?? 'Anonim').toString();
    final charData = _findCharacter(sender);
    final handle = (block['handle'] ?? charData?['handle'] ?? sender.toLowerCase().replaceAll(' ', '_')).toString();
    final text = (block['text'] ?? '').toString();
    final qrtText = (block['qrt_text'] ?? '').toString();
    final likes = (block['likes'] ?? '1.2K').toString();
    final retweets = (block['retweets'] ?? '340').toString();

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: PopPanel(
        padding: const EdgeInsets.all(14),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(3, 3),
        backgroundColor: tokens.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: tokens.accent.withValues(alpha: 0.2),
                  child: Text(
                    sender.isNotEmpty ? sender[0].toUpperCase() : 'A',
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w800,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              sender,
                              style: TextStyle(
                                fontFamily: tokens.displayFamily,
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                                color: tokens.textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(Icons.verified_rounded, size: 14, color: tokens.accent),
                        ],
                      ),
                      Text('@$handle', style: TextStyle(fontSize: 11.5, color: tokens.textSecondary)),
                    ],
                  ),
                ),
                PopTag(label: 'POST', isAccent: false, fontSize: 8.5),
              ],
            ),
            const SizedBox(height: 10),
            Text(text, style: TextStyle(fontSize: 14, height: 1.45, color: tokens.textPrimary)),
            if (qrtText.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: tokens.surfaceSecondary,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: tokens.border, width: 1.2),
                ),
                child: Text(qrtText, style: TextStyle(fontSize: 12, color: tokens.textSecondary, height: 1.35)),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.repeat_rounded, size: 15, color: tokens.textSecondary),
                const SizedBox(width: 4),
                Text(retweets, style: TextStyle(fontSize: 11, color: tokens.textSecondary)),
                const SizedBox(width: 16),
                Icon(Icons.favorite_border_rounded, size: 15, color: tokens.textSecondary),
                const SizedBox(width: 4),
                Text(likes, style: TextStyle(fontSize: 11, color: tokens.textSecondary)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNarasiBlock(Map<String, dynamic> block) {
    final banner = (block['banner'] ?? '').toString();
    final text = (block['text'] ?? '').toString();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: PopPanel(
        padding: const EdgeInsets.all(16),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(2, 2),
        backgroundColor: tokens.surfaceSecondary,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (banner.isNotEmpty) ...[
              PopTag(label: banner.toUpperCase(), icon: Icons.place_outlined, isAccent: true, fontSize: 9.5),
              const SizedBox(height: 8),
            ],
            Text(text, style: TextStyle(fontSize: 14, height: 1.65, color: tokens.textPrimary)),
          ],
        ),
      ),
    );
  }

  Widget _buildImageBlock(Map<String, dynamic> block) {
    final rawUrl = (block['image_url'] ?? block['url'] ?? '').toString();
    final url = ApiService.getImageUrl(rawUrl);
    final caption = (block['caption'] ?? block['text'] ?? '').toString();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: PopPanel(
        padding: const EdgeInsets.all(8),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(3, 3),
        backgroundColor: tokens.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (url.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(tokens.cardRadius - 2),
                child: CachedNetworkImage(
                  imageUrl: url,
                  memCacheWidth: 800,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  errorWidget: (_, _, _) => Container(
                    height: 160,
                    color: tokens.surfaceSecondary,
                    child: const Center(child: Icon(Icons.broken_image_outlined, size: 36)),
                  ),
                ),
              ),
            if (caption.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(caption, style: TextStyle(fontSize: 12, color: tokens.textSecondary)),
            ],
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// AU MODERN INTERACTIVE PHONE PLAYER (READER RUNTIME & AUTHOR TEST RIG)
// ═══════════════════════════════════════════════════════════════════════════

class ModernPhonePlayer extends StatefulWidget {
  final int seriesId;
  final Map<String, dynamic> phoneConfig;
  final Map<String, dynamic> auScript;
  final List<dynamic> characters;
  final bool isTestRig;
  final String? localPasscodeForTestRig;
  final ValueChanged<int>? onCheckpointChanged;
  final VoidCallback? onEpisodeFinished;

  const ModernPhonePlayer({
    super.key,
    required this.seriesId,
    required this.phoneConfig,
    required this.auScript,
    this.characters = const [],
    this.isTestRig = false,
    this.localPasscodeForTestRig,
    this.onCheckpointChanged,
    this.onEpisodeFinished,
  });

  @override
  State<ModernPhonePlayer> createState() => _ModernPhonePlayerState();
}

class _ModernPhonePlayerState extends State<ModernPhonePlayer> {
  ModernPhoneState _state = const LockscreenPhoneState();
  String _enteredPin = '';
  String? _pinError;
  bool _verifyingPin = false;
  bool _fastForward = false;

  int _activeCheckpointIdx = 0;
  int _revealedMessagesCount = 1;
  final Set<int> _likedInstaPosts = {};
  final Set<String> _unlockedNoteIds = {};
  final Map<String, String> _selectedChoices = {};

  bool _isAppVisible(String key) {
    final raw = widget.phoneConfig['app_status'];
    if (raw is Map && raw[key] != null) {
      return raw[key].toString().toLowerCase() != 'hidden';
    }
    return true;
  }

  BoxDecoration _phoneWallpaperDecoration(List<Color> fallbackColors) {
    final rawUrl = (widget.phoneConfig['wallpaper_url'] ?? '').toString().trim();
    final url = ApiService.getImageUrl(rawUrl);
    if (url.isNotEmpty) {
      return BoxDecoration(
        color: fallbackColors.first,
        image: DecorationImage(
          image: CachedNetworkImageProvider(url),
          fit: BoxFit.cover,
          colorFilter: const ColorFilter.mode(
            Colors.black54,
            BlendMode.darken,
          ),
        ),
      );
    }
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: fallbackColors,
      ),
    );
  }

  List<Map<String, dynamic>> get _checkpoints {
    final raw = widget.auScript['checkpoints'];
    if (raw is List && raw.isNotEmpty) {
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    final flatScenes = widget.auScript['scenes'];
    if (flatScenes is List) {
      return [
        {'id': 1, 'title': 'Checkpoint 1', 'scenes': flatScenes},
      ];
    }
    return [
      {'id': 1, 'title': 'Checkpoint 1', 'scenes': <dynamic>[]},
    ];
  }

  List<Map<String, dynamic>> get _activeScenes {
    final cps = _checkpoints;
    final idx = _activeCheckpointIdx.clamp(0, cps.length - 1);
    final raw = cps[idx]['scenes'];
    if (raw is List) {
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return [];
  }

  bool get _hasPasscode {
    if (widget.isTestRig && (widget.localPasscodeForTestRig ?? '').isNotEmpty) {
      return true;
    }
    if (widget.phoneConfig['has_passcode'] == true) return true;
    final rawPin = (widget.phoneConfig['passcode'] ?? '').toString().trim();
    return rawPin.isNotEmpty;
  }

  int get _passcodeLength {
    if (widget.isTestRig && (widget.localPasscodeForTestRig ?? '').isNotEmpty) {
      return widget.localPasscodeForTestRig!.trim().length;
    }
    final len = widget.phoneConfig['passcode_length'];
    if (len is int && len > 0) return len;
    final rawPin = (widget.phoneConfig['passcode'] ?? '').toString().trim();
    return rawPin.isNotEmpty ? rawPin.length : 4;
  }

  String get _storyClock => (widget.phoneConfig['story_clock'] ?? '23:15').toString();

  String get _storyDate => (widget.phoneConfig['story_date'] ?? 'Sabtu, 4 November').toString();

  String get _passcodeClue => (widget.phoneConfig['passcode_clue'] ?? 'Cek petunjuk tanggal di cerita').toString();

  Future<void> _onDigitTap(String digit) async {
    if (_verifyingPin) return;
    final targetLen = _passcodeLength.clamp(4, 6);
    if (_enteredPin.length >= targetLen) return;

    setState(() {
      _enteredPin += digit;
      _pinError = null;
    });

    if (_enteredPin.length == targetLen) {
      await _verifyPin(_enteredPin);
    }
  }

  Future<void> _verifyPin(String pin) async {
    if (widget.isTestRig) {
      final expected = (widget.localPasscodeForTestRig ?? widget.phoneConfig['passcode'] ?? '').toString().trim();
      if (expected.isEmpty || pin == expected) {
        setState(() {
          _enteredPin = '';
          _state = const HomescreenPhoneState();
        });
      } else {
        setState(() {
          _enteredPin = '';
          _pinError = 'Kode PIN salah. Petunjuk: $_passcodeClue';
        });
      }
      return;
    }

    setState(() => _verifyingPin = true);
    try {
      final res = await ApiService.post(ApiEndpoints.verifyPasscode(widget.seriesId), body: {'passcode': pin});
      final valid = res.success && res.payload is Map && res.payload['valid'] == true;
      if (valid) {
        setState(() {
          _enteredPin = '';
          _state = const HomescreenPhoneState();
        });
      } else {
        setState(() {
          _enteredPin = '';
          _pinError = 'PIN tidak cocok. Petunjuk: $_passcodeClue';
        });
      }
    } catch (_) {
      setState(() {
        _enteredPin = '';
        _pinError = 'Gagal memverifikasi PIN. Coba lagi.';
      });
    } finally {
      if (mounted) setState(() => _verifyingPin = false);
    }
  }

  void _advanceSceneInMessages() {
    final scenes = _activeScenes;
    if (_revealedMessagesCount < scenes.length) {
      final nextScene = scenes[_revealedMessagesCount];
      final type = (nextScene['type'] ?? 'chat').toString().toLowerCase();
      setState(() {
        _revealedMessagesCount++;
        if (type == 'note_unlock') {
          final noteId = (nextScene['note_id'] ?? '1').toString();
          _unlockedNoteIds.add(noteId);
        } else if (type == 'call') {
          _state = IncomingCallPhoneState(callScene: nextScene);
        } else if (type == 'ending') {
          _state = EndingBlackoutPhoneState(text: (nextScene['text'] ?? 'Episode Selesai.').toString());
        }
      });
    } else if (_activeCheckpointIdx + 1 < _checkpoints.length) {
      final nextCp = _activeCheckpointIdx + 1;
      setState(() {
        _activeCheckpointIdx = nextCp;
        _revealedMessagesCount = _fastForward ? _activeScenes.length : 1;
      });
      widget.onCheckpointChanged?.call(nextCp);
    } else {
      setState(() {
        _state = const EndingBlackoutPhoneState(text: 'Layar ponsel meredup. Episode selesai.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    return Column(
      children: [
        if (widget.isTestRig) _buildTestRigBar(tokens),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 390, maxHeight: 760),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E1015),
                  borderRadius: BorderRadius.circular(38),
                  border: Border.all(color: const Color(0xFF2C303A), width: 4),
                  boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 18, offset: Offset(0, 8))],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(34),
                  child: Column(
                    children: [
                      _buildPhoneStatusBar(),
                      Expanded(child: _buildActiveStateScreen(tokens)),
                      _buildHomeIndicatorBar(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTestRigBar(AppThemeTokens tokens) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: tokens.surface,
        border: Border(bottom: BorderSide(color: tokens.border, width: 1.5)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          PopTag(label: 'EMULATOR UJI COBA', icon: Icons.bug_report_outlined, isAccent: true, fontSize: 9.5),
          GestureDetector(
            onTap: () => setState(() => _state = const HomescreenPhoneState()),
            child: PopTag(label: 'Bypass PIN', icon: Icons.lock_open_rounded, isAccent: false, fontSize: 9.5),
          ),
          GestureDetector(
            onTap: () {
              setState(() {
                _fastForward = !_fastForward;
                if (_fastForward) {
                  _revealedMessagesCount = _activeScenes.length;
                }
              });
            },
            child: PopTag(
              label: _fastForward ? 'Auto-Ketik: Cepat' : 'Percepat Ketik',
              icon: Icons.fast_forward_rounded,
              isAccent: _fastForward,
              fontSize: 9.5,
            ),
          ),
          if (_checkpoints.length > 1)
            GestureDetector(
              onTap: () {
                setState(() {
                  _activeCheckpointIdx = (_activeCheckpointIdx + 1) % _checkpoints.length;
                  _revealedMessagesCount = 1;
                });
              },
              child: PopTag(
                label: 'CP ${_activeCheckpointIdx + 1}/${_checkpoints.length}',
                icon: Icons.flag_outlined,
                isAccent: false,
                fontSize: 9.5,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPhoneStatusBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
      color: Colors.black,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            _storyClock,
            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
          ),
          Container(
            width: 76,
            height: 18,
            decoration: BoxDecoration(color: const Color(0xFF1A1D24), borderRadius: BorderRadius.circular(20)),
          ),
          const Row(
            children: [
              Icon(Icons.signal_cellular_alt_rounded, color: Colors.white, size: 14),
              SizedBox(width: 4),
              Icon(Icons.wifi_rounded, color: Colors.white, size: 14),
              SizedBox(width: 4),
              Icon(Icons.battery_full_rounded, color: Colors.white, size: 15),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHomeIndicatorBar() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (_state is! LockscreenPhoneState && _state is! PasscodePhoneState) {
          setState(() => _state = const HomescreenPhoneState());
        }
      },
      child: Container(
        width: double.infinity,
        color: Colors.black,
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Center(
          child: Container(
            width: 110,
            height: 4.5,
            decoration: BoxDecoration(color: Colors.white70, borderRadius: BorderRadius.circular(99)),
          ),
        ),
      ),
    );
  }

  Widget _buildActiveStateScreen(AppThemeTokens tokens) {
    return switch (_state) {
      LockscreenPhoneState() => _buildLockscreen(),
      PasscodePhoneState() => _buildPasscodeScreen(),
      HomescreenPhoneState() => _buildHomescreen(tokens),
      MessagesAppPhoneState() => _buildMessagesApp(tokens),
      InstagramAppPhoneState() => _buildInstagramApp(tokens),
      NotesAppPhoneState() => _buildNotesApp(tokens),
      PhotosAppPhoneState() => _buildPhotosApp(tokens),
      SafariCheckpointPhoneState() => _buildSafariApp(tokens),
      IncomingCallPhoneState(callScene: final sc, accepted: final acc) => _buildIncomingCallOverlay(sc, acc),
      EndingBlackoutPhoneState(text: final txt) => _buildEndingBlackout(txt),
    };
  }

  // ─── 1. LOCKSCREEN ───
  Widget _buildLockscreen() {
    final scenes = _activeScenes;
    final firstPreview = scenes.isNotEmpty
        ? (scenes.first['text'] ?? 'Pesan baru masuk...').toString()
        : 'Ketuk layar untuk membuka ponsel karakter';

    return GestureDetector(
      onTap: () {
        setState(() {
          _state = _hasPasscode ? const PasscodePhoneState() : const HomescreenPhoneState();
        });
      },
      child: Container(
        width: double.infinity,
        decoration: _phoneWallpaperDecoration(
          const [Color(0xFF141E30), Color(0xFF243B55)],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          children: [
            const Icon(Icons.lock_outline_rounded, color: Colors.white70, size: 22),
            const SizedBox(height: 12),
            Text(
              _storyClock,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 54,
                fontWeight: FontWeight.w800,
                letterSpacing: -1.5,
              ),
            ),
            Text(
              _storyDate,
              style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 32),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white24),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.greenAccent.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.chat_bubble_rounded, color: Colors.greenAccent, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'MESSAGES • BARU SAJA',
                          style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          firstPreview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.touch_app_rounded, color: Colors.white, size: 16),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _hasPasscode ? 'Ketuk untuk Memasukkan Passcode' : 'Ketuk untuk Membuka Ponsel',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── 2. PASSCODE KEYPAD ───
  Widget _buildPasscodeScreen() {
    final len = _passcodeLength.clamp(4, 6);
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: const Color(0xFF10141D),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.shield_outlined, color: Colors.white70, size: 20),
            const SizedBox(height: 4),
            const Text(
              'Masukkan Passcode',
              style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 3),
            Text(
              'Petunjuk: $_passcodeClue',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.amberAccent, fontSize: 10.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(len, (i) {
                final filled = i < _enteredPin.length;
                return Container(
                  width: 12,
                  height: 12,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: filled ? Colors.white : Colors.transparent,
                    border: Border.all(color: Colors.white70, width: 1.5),
                  ),
                );
              }),
            ),
            if (_pinError != null) ...[
              const SizedBox(height: 6),
              Text(
                _pinError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.redAccent, fontSize: 10.5, fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final d in ['1', '2', '3', '4', '5', '6', '7', '8', '9']) _buildPinKey(d),
                _buildPinKey(
                  'Batal',
                  isAction: true,
                  onTap: () => setState(() {
                    _enteredPin = '';
                    _state = const LockscreenPhoneState();
                  }),
                ),
                _buildPinKey('0'),
                _buildPinKey(
                  'Hapus',
                  isAction: true,
                  onTap: () {
                    if (_enteredPin.isNotEmpty) {
                      setState(() => _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1));
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPinKey(String label, {bool isAction = false, VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap ?? () => _onDigitTap(label),
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isAction ? Colors.transparent : Colors.white.withValues(alpha: 0.12),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(color: Colors.white, fontSize: isAction ? 11 : 19, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }

  // ─── 3. HOMESCREEN APP MATRIX ───
  Widget _buildHomescreen(AppThemeTokens tokens) {
    final allApps = [
      (
        key: 'messages',
        label: 'Messages',
        icon: Icons.chat_bubble_rounded,
        color: const Color(0xFF22C55E),
        badge: '${_activeScenes.length}',
        onTap: () => setState(() => _state = const MessagesAppPhoneState()),
      ),
      (
        key: 'instagram',
        label: 'Instagram',
        icon: Icons.camera_alt_rounded,
        color: const Color(0xFFEC4899),
        badge: null,
        onTap: () => setState(() => _state = const InstagramAppPhoneState()),
      ),
      (
        key: 'notes',
        label: 'Notes',
        icon: Icons.sticky_note_2_rounded,
        color: const Color(0xFFF59E0B),
        badge: null,
        onTap: () => setState(() => _state = const NotesAppPhoneState()),
      ),
      (
        key: 'photos',
        label: 'Photos',
        icon: Icons.photo_library_rounded,
        color: const Color(0xFF3B82F6),
        badge: null,
        onTap: () => setState(() => _state = const PhotosAppPhoneState()),
      ),
      (
        key: 'safari',
        label: 'Checkpoints',
        icon: Icons.explore_rounded,
        color: const Color(0xFF06B6D4),
        badge: '${_checkpoints.length}',
        onTap: () => setState(() => _state = const SafariCheckpointPhoneState()),
      ),
      (
        key: 'lock',
        label: 'Kunci Layar',
        icon: Icons.lock_rounded,
        color: const Color(0xFF64748B),
        badge: null,
        onTap: () => setState(() => _state = const LockscreenPhoneState()),
      ),
    ];
    final apps = allApps.where((a) => _isAppVisible(a.key)).toList();

    return Container(
      width: double.infinity,
      decoration: _phoneWallpaperDecoration(
        const [Color(0xFF1E293B), Color(0xFF0F172A)],
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _storyDate.toUpperCase(),
                  style: const TextStyle(
                    color: Colors.amberAccent,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  (_checkpoints[_activeCheckpointIdx]['title'] ?? 'Checkpoint ${_activeCheckpointIdx + 1}').toString(),
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Pilih aplikasi untuk menyelidiki isi ponsel karakter.',
                  style: TextStyle(color: Colors.white70, fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: GridView.builder(
              itemCount: apps.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 18,
                crossAxisSpacing: 16,
                childAspectRatio: 0.85,
              ),
              itemBuilder: (context, i) {
                final app = apps[i];
                return GestureDetector(
                  onTap: app.onTap,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              color: app.color,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.white24, width: 1.5),
                            ),
                            child: Icon(app.icon, color: Colors.white, size: 28),
                          ),
                          if (app.badge != null)
                            Positioned(
                              top: -5,
                              right: -5,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.redAccent,
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(color: Colors.black, width: 1.5),
                                ),
                                child: Text(
                                  app.badge!,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        app.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ─── 4. MESSAGES APP (GUIDED AUTO-TYPING) ───
  Widget _buildMessagesApp(AppThemeTokens tokens) {
    final scenes = _activeScenes;
    final visibleCount = _fastForward ? scenes.length : _revealedMessagesCount.clamp(0, scenes.length);
    final visibleScenes = scenes.take(visibleCount).toList();

    return Container(
      color: const Color(0xFF0F172A),
      child: Column(
        children: [
          _buildSubAppHeader('Messages', Icons.chat_bubble_rounded),
          Expanded(
            child: visibleScenes.isEmpty
                ? const Center(
                    child: Text(
                      'Belum ada adegan pesan di checkpoint ini.',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: visibleScenes.length,
                    itemBuilder: (context, i) {
                      final sc = visibleScenes[i];
                      final sender = (sc['sender'] ?? 'Karakter').toString();
                      final isMe = sc['side'] == 'right' || sc['is_me'] == true;
                      final text = (sc['text'] ?? '').toString();
                      final type = (sc['type'] ?? 'chat').toString().toLowerCase();
                      final choiceKey = '$_activeCheckpointIdx:$i';
                      final chosenReply = _selectedChoices[choiceKey];
                      final rawOpts = sc['options'];
                      final options = rawOpts is List
                          ? rawOpts.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
                          : const <String>[];

                      if (type == 'note_unlock') {
                        final noteId = (sc['note_id'] ?? '1').toString();
                        _unlockedNoteIds.add(noteId);
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: GestureDetector(
                            onTap: () => setState(
                                () => _state = const NotesAppPhoneState()),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.amber.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.amberAccent),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.lock_open_rounded,
                                      color: Colors.amberAccent, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      text.isNotEmpty
                                          ? '$text (Ketuk untuk buka Notes)'
                                          : 'Catatan Rahasia #$noteId terbuka: Ketuk untuk buka Notes',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }

                      if (type == 'call') {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: GestureDetector(
                            onTap: () => setState(() => _state = IncomingCallPhoneState(callScene: sc)),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.green.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.greenAccent),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.phone_in_talk_rounded, color: Colors.greenAccent, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Panggilan Masuk dari $sender: Ketuk untuk mengangkat',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Align(
                            alignment: isMe
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 13, vertical: 9),
                              constraints: const BoxConstraints(maxWidth: 250),
                              decoration: BoxDecoration(
                                color: isMe
                                    ? const Color(0xFF2563EB)
                                    : const Color(0xFF1E293B),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (!isMe)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 3),
                                      child: Text(
                                        sender,
                                        style: const TextStyle(
                                          color: Colors.amberAccent,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  Text(
                                    text,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (options.isNotEmpty && chosenReply == null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                alignment: WrapAlignment.end,
                                children: options.map((opt) {
                                  return ActionChip(
                                    backgroundColor: const Color(0xFF1E3A8A),
                                    side: const BorderSide(
                                        color: Colors.lightBlueAccent),
                                    label: Text(
                                      opt,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        _selectedChoices[choiceKey] = opt;
                                      });
                                      _advanceSceneInMessages();
                                    },
                                  );
                                }).toList(),
                              ),
                            ),
                          if (chosenReply != null)
                            Align(
                              alignment: Alignment.centerRight,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 13, vertical: 9),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2563EB),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  chosenReply,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
          ),
          GestureDetector(
            onTap: _advanceSceneInMessages,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: const BoxDecoration(
                color: Color(0xFF1E293B),
                border: Border(top: BorderSide(color: Colors.white12)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: Colors.black38,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Text(
                        visibleCount < scenes.length
                            ? 'Ketuk untuk lanjut membaca (${visibleCount + 1}/${scenes.length})...'
                            : (_activeCheckpointIdx + 1 < _checkpoints.length
                                  ? 'Lanjut ke Checkpoint ${_activeCheckpointIdx + 2}'
                                  : 'Selesaikan Episode'),
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(color: Color(0xFF2563EB), shape: BoxShape.circle),
                    child: const Icon(Icons.send_rounded, color: Colors.white, size: 16),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── 5. INSTAGRAM APP ───
  Widget _buildInstagramApp(AppThemeTokens tokens) {
    final rawPosts = widget.phoneConfig['instagram_posts'] ?? widget.auScript['instagram_posts'];
    final posts = rawPosts is List ? rawPosts : const [];

    return Container(
      color: const Color(0xFF0F172A),
      child: Column(
        children: [
          _buildSubAppHeader('Instagram', Icons.camera_alt_rounded),
          Expanded(
            child: posts.isEmpty
                ? const Center(
                    child: Text(
                      'Belum ada postingan Instagram karakter.',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: posts.length,
                    itemBuilder: (context, i) {
                      final p = posts[i] is Map ? Map<String, dynamic>.from(posts[i]) : <String, dynamic>{};
                      final handle = (p['handle'] ?? 'karakter_au').toString();
                      final caption = (p['caption'] ?? '').toString();
                      final imgUrl = ApiService.getImageUrl(p['image_url']?.toString());
                      final liked = _likedInstaPosts.contains(i);

                      return Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const CircleAvatar(
                                  radius: 14,
                                  backgroundColor: Colors.pinkAccent,
                                  child: Icon(Icons.person, size: 16, color: Colors.white),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '@$handle',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                            if (imgUrl.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: CachedNetworkImage(
                                  imageUrl: imgUrl,
                                  memCacheWidth: 800,
                                  height: 180,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, _, _) => Container(
                                    height: 140,
                                    color: Colors.black26,
                                    child: const Center(child: Icon(Icons.image_outlined, color: Colors.white54)),
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      if (liked) {
                                        _likedInstaPosts.remove(i);
                                      } else {
                                        _likedInstaPosts.add(i);
                                      }
                                    });
                                  },
                                  child: Icon(
                                    liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                    color: liked ? Colors.pinkAccent : Colors.white,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  liked ? 'Disukai oleh kamu' : 'Ketuk Like',
                                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                                ),
                              ],
                            ),
                            if (caption.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(caption, style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.35)),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ─── 6. NOTES APP (SECRET DIARY) ───
  Widget _buildNotesApp(AppThemeTokens tokens) {
    final rawNotes = widget.phoneConfig['notes'] ?? widget.auScript['notes'];
    final notes = rawNotes is List ? rawNotes : const [];

    return Container(
      color: const Color(0xFF0F172A),
      child: Column(
        children: [
          _buildSubAppHeader('Notes', Icons.sticky_note_2_rounded),
          Expanded(
            child: notes.isEmpty
                ? const Center(
                    child: Text(
                      'Belum ada catatan rahasia di aplikasi Notes.',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: notes.length,
                    itemBuilder: (context, i) {
                      final n = notes[i] is Map ? Map<String, dynamic>.from(notes[i]) : <String, dynamic>{};
                      final id = (n['id'] ?? '${i + 1}').toString();
                      final locked = n['locked'] == true && !_unlockedNoteIds.contains(id) && !widget.isTestRig;
                      final title = (n['title'] ?? 'Catatan #${i + 1}').toString();
                      final body = (n['body'] ?? '').toString();

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  locked ? Icons.lock_rounded : Icons.description_outlined,
                                  color: Colors.amberAccent,
                                  size: 16,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    title,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              locked
                                  ? 'Catatan ini terkunci. Baca percakapan di Messages untuk membuka kuncinya.'
                                  : body,
                              style: TextStyle(
                                color: locked ? Colors.white54 : Colors.white,
                                fontSize: 12.5,
                                fontStyle: locked ? FontStyle.italic : FontStyle.normal,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ─── 7. PHOTOS APP ───
  Widget _buildPhotosApp(AppThemeTokens tokens) {
    final rawPhotos = widget.phoneConfig['photos'] ?? widget.auScript['photos'];
    final photos = rawPhotos is List ? rawPhotos : const [];

    return Container(
      color: const Color(0xFF0F172A),
      child: Column(
        children: [
          _buildSubAppHeader('Photos', Icons.photo_library_rounded),
          Expanded(
            child: photos.isEmpty
                ? const Center(
                    child: Text('Galeri foto masih kosong.', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: photos.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                    ),
                    itemBuilder: (context, i) {
                      final item = photos[i] is Map
                          ? Map<String, dynamic>.from(photos[i])
                          : <String, dynamic>{'caption': photos[i].toString()};
                      final url = ApiService.getImageUrl(item['image_url']?.toString());
                      final cap = (item['caption'] ?? '').toString();
                      return Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white12),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: url.isNotEmpty
                                  ? CachedNetworkImage(
                                      imageUrl: url,
                                      memCacheWidth: 600,
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                    )
                                  : const Center(child: Icon(Icons.photo_outlined, color: Colors.white54, size: 32)),
                            ),
                            if (cap.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.all(8),
                                child: Text(
                                  cap,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontSize: 11),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ─── 8. SAFARI / CHECKPOINT SWITCHER ───
  Widget _buildSafariApp(AppThemeTokens tokens) {
    final cps = _checkpoints;
    return Container(
      color: const Color(0xFF0F172A),
      child: Column(
        children: [
          _buildSubAppHeader('Time Checkpoints', Icons.explore_rounded),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(14),
              itemCount: cps.length,
              itemBuilder: (context, i) {
                final cp = cps[i];
                final active = i == _activeCheckpointIdx;
                final title = (cp['title'] ?? 'Checkpoint ${i + 1}').toString();
                final scenesCount = (cp['scenes'] is List) ? (cp['scenes'] as List).length : 0;

                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _activeCheckpointIdx = i;
                      _revealedMessagesCount = 1;
                      _state = const HomescreenPhoneState();
                    });
                    widget.onCheckpointChanged?.call(i);
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: active ? const Color(0xFF2563EB).withValues(alpha: 0.25) : const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: active ? Colors.lightBlueAccent : Colors.white12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          active ? Icons.radio_button_checked_rounded : Icons.schedule_rounded,
                          color: active ? Colors.lightBlueAccent : Colors.white70,
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                '$scenesCount adegan cerita',
                                style: const TextStyle(color: Colors.white60, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ─── 9. INCOMING CALL OVERLAY ───
  Widget _buildIncomingCallOverlay(Map<String, dynamic> callScene, bool accepted) {
    final caller = (callScene['caller'] ?? callScene['sender'] ?? 'Unknown Caller').toString();
    final transcript = (callScene['transcript'] ?? callScene['text'] ?? '...').toString();

    return Container(
      width: double.infinity,
      color: const Color(0xFF090D16),
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 20),
          const CircleAvatar(
            radius: 38,
            backgroundColor: Color(0xFF1E293B),
            child: Icon(Icons.person_rounded, size: 42, color: Colors.white),
          ),
          const SizedBox(height: 14),
          Text(
            caller,
            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            accepted ? '00:18 • Panggilan Terhubung' : 'Panggilan Masuk...',
            style: const TextStyle(color: Colors.greenAccent, fontSize: 12.5),
          ),
          const SizedBox(height: 28),
          if (accepted)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'TRANSKRIP SUARA',
                    style: TextStyle(color: Colors.amberAccent, fontSize: 10, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Text(transcript, style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.5)),
                ],
              ),
            ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              GestureDetector(
                onTap: () => setState(() => _state = const MessagesAppPhoneState()),
                child: Column(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: const BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle),
                      child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 28),
                    ),
                    const SizedBox(height: 6),
                    Text(accepted ? 'Tutup' : 'Tolak', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ],
                ),
              ),
              if (!accepted)
                GestureDetector(
                  onTap: () => setState(() => _state = IncomingCallPhoneState(callScene: callScene, accepted: true)),
                  child: Column(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: const BoxDecoration(color: Colors.green, shape: BoxShape.circle),
                        child: const Icon(Icons.call_rounded, color: Colors.white, size: 28),
                      ),
                      const SizedBox(height: 6),
                      const Text('Angkat', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
        ],
      ),
    );
  }

  // ─── 10. BLACK-SCREEN ENDING ───
  Widget _buildEndingBlackout(String text) {
    return Container(
      width: double.infinity,
      color: Colors.black,
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.power_settings_new_rounded, color: Colors.white54, size: 36),
          const SizedBox(height: 18),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.6, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 28),
          OutlinedButton.icon(
            onPressed: () {
              if (widget.onEpisodeFinished != null) {
                widget.onEpisodeFinished!();
              } else {
                setState(() => _state = const HomescreenPhoneState());
              }
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white38),
            ),
            icon: const Icon(Icons.replay_rounded, size: 16),
            label: const Text('Kembali ke Homescreen'),
          ),
        ],
      ),
    );
  }

  Widget _buildSubAppHeader(String title, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: const BoxDecoration(
        color: Color(0xFF1E293B),
        border: Border(bottom: BorderSide(color: Colors.white12)),
      ),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Kembali ke Homescreen',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _state = const HomescreenPhoneState()),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40, minWidth: 64),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.chevron_left_rounded,
                        color: Colors.lightBlueAccent, size: 22),
                    Text(
                      'Home',
                      style: TextStyle(
                        color: Colors.lightBlueAccent,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Spacer(),
          Icon(icon, color: Colors.white70, size: 15),
          const SizedBox(width: 6),
          Text(
            title,
            style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          const Spacer(),
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}

/// Helper untuk mem-parse field JSON dari API baik berupa String maupun Map/List.
Map<String, dynamic> parseJsonMap(dynamic raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) return Map<String, dynamic>.from(raw);
  if (raw is String && raw.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
  }
  return {};
}

List<dynamic> parseJsonList(dynamic raw) {
  if (raw is List) return raw;
  if (raw is String && raw.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded;
    } catch (_) {}
  }
  return [];
}

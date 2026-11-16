/// Model Dart untuk dokumen AU Modern skema v2.
///
/// Sumber kebenaran bentuk dokumen tetap `backend_golang/pkg/modernau` dan
/// `web_app/lib/au-schema.ts`. Modul ini memberi studio kemampuan membuka,
/// mengedit, dan menyimpan dokumen tanpa menunggu perjalanan ke server.
///
/// Dua hal penting yang dijaga di sini:
/// - Dokumen lama (v1, datar) tetap bisa dibuka. [PhoneDoc.fromJson] mendeteksi
///   ketiadaan `format_version` lalu menaikkan key datar lama ke struktur v2.
/// - Setiap `toJson` selalu menulis `format_version: 2`, sehingga dokumen yang
///   disimpan studio selalu seragam bentuknya.
///
/// Server tetap menormalisasi dan memvalidasi ulang saat menyimpan. Ini hanya
/// jaring pertama supaya penulis tahu lebih awal.
library;

/// Versi skema yang ditulis untuk dokumen baru.
const int auFormatVersion = 2;

/// Batas jumlah ikon di layar utama dan bottom bar.
const int auHomeScreenMaxApps = 12;
const int auDockMaxApps = 4;

/// Kode buka ponsel: hanya angka, 4 sampai 8 digit.
const int auPasscodeMinLength = 4;
const int auPasscodeMaxLength = 8;

/// "HH:MM" menjadi menit sejak tengah malam. 0 bila tidak dikenali.
int auClockToMinute(String clock) {
  final parts = clock.trim().split(':');
  if (parts.length != 2) return 0;
  final hour = int.tryParse(parts[0].trim());
  final minute = int.tryParse(parts[1].trim());
  if (hour == null || minute == null) return 0;
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return 0;
  return hour * 60 + minute;
}

/// Menit sejak tengah malam menjadi "HH:MM". Nilai di luar satu hari menjadi
/// tengah malam, sama seperti `MinuteToClock` di Go.
String auMinuteToClock(int minute) {
  final safe = (minute < 0 || minute > 1439) ? 0 : minute;
  final hour = safe ~/ 60;
  final rest = safe % 60;
  return '${hour.toString().padLeft(2, '0')}:${rest.toString().padLeft(2, '0')}';
}

/// Memeriksa kode buka dan mengembalikan pesan ramah pengguna, atau null bila
/// sah. Kode buka kosong berarti ponsel terbuka, jadi sah.
///
/// Urutan pemeriksaan sengaja sama dengan Go dan web: panjang dulu, baru isi.
String? auValidatePasscode(String passcode) {
  if (passcode.isEmpty) return null;
  if (passcode.length < auPasscodeMinLength || passcode.length > auPasscodeMaxLength) {
    return 'Kode buka harus $auPasscodeMinLength sampai $auPasscodeMaxLength digit.';
  }
  for (final code in passcode.codeUnits) {
    if (code < 0x30 || code > 0x39) {
      return 'Kode buka hanya boleh berisi angka.';
    }
  }
  return null;
}

// --- Helper pembaca JSON ---
//
// Diberi awalan au supaya tidak bentrok dengan helper library lain bila file
// ini diimpor bersama modul lain di layar yang sama.

Map<String, dynamic> _auMap(dynamic value) {
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
  return <String, dynamic>{};
}

String _auStr(dynamic value) => value is String ? value : '';

int _auInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.truncate();
  if (value is String) return int.tryParse(value.trim()) ?? 0;
  if (value is bool) return value ? 1 : 0;
  return 0;
}

List<String> _auStrList(dynamic value) {
  if (value is! List) return <String>[];
  final out = <String>[];
  for (final item in value) {
    if (item is String && item.isNotEmpty) out.add(item);
  }
  return out;
}

List<dynamic> _auList(dynamic value) => value is List ? value : <dynamic>[];

/// Efek transisi dan suara adegan (Jeanverseis feature parity).
class AuAtmosphere {
  String transitionText;
  String soundEffect;

  AuAtmosphere({this.transitionText = '', this.soundEffect = ''});

  factory AuAtmosphere.fromJson(Map<String, dynamic> json) => AuAtmosphere(
        transitionText: _auStr(json['transition_text']).isNotEmpty
            ? _auStr(json['transition_text'])
            : _auStr(json['transitionText']),
        soundEffect: _auStr(json['sound_effect']).isNotEmpty
            ? _auStr(json['sound_effect'])
            : _auStr(json['soundEffect']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (transitionText.isNotEmpty) 'transition_text': transitionText,
        if (soundEffect.isNotEmpty) 'sound_effect': soundEffect,
      };

  AuAtmosphere copy() => AuAtmosphere(
        transitionText: transitionText,
        soundEffect: soundEffect,
      );
}

/// Satu baris pesan dalam adegan.
class AuLine {
  String text;
  String sender;
  List<String> drafts;

  AuLine({this.text = '', this.sender = '', List<String>? drafts})
      : drafts = drafts ?? <String>[];

  factory AuLine.fromJson(Map<String, dynamic> json) => AuLine(
        text: _auStr(json['text']),
        sender: _auStr(json['sender']),
        drafts: _auStrList(json['drafts']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'text': text,
        'sender': sender,
        if (drafts.isNotEmpty) 'drafts': drafts,
      };

  AuLine copy() => AuLine(
        text: text,
        sender: sender,
        drafts: List<String>.of(drafts),
      );
}

/// Satu cabang pilihan pembaca.
class AuChoice {
  String text;
  String to;
  int point;
  List<AuLine> responses;

  AuChoice({
    required this.text,
    required this.to,
    this.point = 0,
    List<AuLine>? responses,
  }) : responses = responses ?? <AuLine>[];

  factory AuChoice.fromJson(Map<String, dynamic> json) => AuChoice(
        text: _auStr(json['text']),
        to: _auStr(json['to']),
        point: _auInt(json['point']),
        responses: _auList(json['responses'])
            .map((item) => AuLine.fromJson(_auMap(item)))
            .toList(),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'text': text,
        'to': to,
        if (point != 0) 'point': point,
        if (responses.isNotEmpty)
          'responses': responses.map((line) => line.toJson()).toList(),
      };

  AuChoice copy() => AuChoice(
        text: text,
        to: to,
        point: point,
        responses: responses.map((line) => line.copy()).toList(),
      );
}

/// Satu adegan. [type] menentukan field mana yang bermakna.
class AuScene {
  String id;
  String type;
  String title;
  String contact;
  String next;
  String photo;
  String text;
  String app;
  String noteText;
  String postText;
  AuAtmosphere? atmosphere;
  List<String> drafts;
  List<AuLine> messages;
  List<AuChoice> choices;

  AuScene({
    required this.id,
    required this.type,
    this.title = '',
    this.contact = '',
    this.next = '',
    this.photo = '',
    this.text = '',
    this.app = '',
    this.noteText = '',
    this.postText = '',
    this.atmosphere,
    List<String>? drafts,
    List<AuLine>? messages,
    List<AuChoice>? choices,
  })  : drafts = drafts ?? <String>[],
        messages = messages ?? <AuLine>[],
        choices = choices ?? <AuChoice>[];

  factory AuScene.fromJson(Map<String, dynamic> json) => AuScene(
        id: _auStr(json['id']),
        type: _auStr(json['type']).isEmpty ? 'chat' : _auStr(json['type']),
        title: _auStr(json['title']),
        contact: _auStr(json['contact']),
        next: _auStr(json['next']),
        photo: _auStr(json['photo']),
        text: _auStr(json['text']),
        app: _auStr(json['app']),
        noteText: _auStr(json['note_text']).isNotEmpty
            ? _auStr(json['note_text'])
            : _auStr(json['noteText']),
        postText: _auStr(json['post_text']).isNotEmpty
            ? _auStr(json['post_text'])
            : _auStr(json['postText']),
        atmosphere: json['atmosphere'] is Map
            ? AuAtmosphere.fromJson(_auMap(json['atmosphere']))
            : null,
        drafts: _auStrList(json['drafts']),
        messages: _auList(json['messages'])
            .map((item) => AuLine.fromJson(_auMap(item)))
            .toList(),
        choices: _auList(json['choices'])
            .map((item) => AuChoice.fromJson(_auMap(item)))
            .toList(),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'type': type,
        if (title.isNotEmpty) 'title': title,
        if (contact.isNotEmpty) 'contact': contact,
        if (next.isNotEmpty) 'next': next,
        if (photo.isNotEmpty) 'photo': photo,
        if (text.isNotEmpty) 'text': text,
        if (app.isNotEmpty) 'app': app,
        if (noteText.isNotEmpty) 'note_text': noteText,
        if (postText.isNotEmpty) 'post_text': postText,
        if (atmosphere != null) 'atmosphere': atmosphere!.toJson(),
        if (drafts.isNotEmpty) 'drafts': drafts,
        if (messages.isNotEmpty)
          'messages': messages.map((line) => line.toJson()).toList(),
        if (choices.isNotEmpty)
          'choices': choices.map((choice) => choice.toJson()).toList(),
      };

  AuScene copy() => AuScene(
        id: id,
        type: type,
        title: title,
        contact: contact,
        next: next,
        photo: photo,
        text: text,
        app: app,
        noteText: noteText,
        postText: postText,
        atmosphere: atmosphere?.copy(),
        drafts: List<String>.of(drafts),
        messages: messages.map((line) => line.copy()).toList(),
        choices: choices.map((choice) => choice.copy()).toList(),
      );
}

/// Satu akhir cerita.
class AuEnding {
  String title;
  String summary;
  List<List<String>> lines;

  AuEnding({this.title = '', this.summary = '', List<List<String>>? lines})
      : lines = lines ?? <List<String>>[];

  factory AuEnding.fromJson(Map<String, dynamic> json) => AuEnding(
        title: _auStr(json['title']),
        summary: _auStr(json['summary']),
        lines: _auList(json['lines'])
            .map((item) => _auStrList(item))
            .where((pair) => pair.length == 2)
            .toList(),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (title.isNotEmpty) 'title': title,
        if (summary.isNotEmpty) 'summary': summary,
        if (lines.isNotEmpty) 'lines': lines,
      };

  AuEnding copy() => AuEnding(
        title: title,
        summary: summary,
        lines: lines.map((pair) => List<String>.of(pair)).toList(),
      );
}

/// Mesin alur cerita. [start] menunjuk id adegan pertama.
class AuFlow {
  String start;
  List<AuScene> scenes;
  Map<String, AuEnding> endings;
  String playback;
  bool singleEnding;
  int endingThreshold;
  String endingPresentation;

  AuFlow({
    this.start = '',
    List<AuScene>? scenes,
    Map<String, AuEnding>? endings,
    this.playback = 'guided',
    this.singleEnding = false,
    this.endingThreshold = 0,
    this.endingPresentation = '',
  })  : scenes = scenes ?? <AuScene>[],
        endings = endings ?? <String, AuEnding>{};

  factory AuFlow.fromJson(Map<String, dynamic> json) {
    final endings = <String, AuEnding>{};
    _auMap(json['endings']).forEach((key, value) {
      endings[key] = AuEnding.fromJson(_auMap(value));
    });
    return AuFlow(
      start: _auStr(json['start']),
      scenes: _auList(json['scenes'])
          .map((item) => AuScene.fromJson(_auMap(item)))
          .toList(),
      endings: endings,
      playback: _auStr(json['playback']).isEmpty ? 'guided' : _auStr(json['playback']),
      singleEnding: json['single_ending'] == true,
      endingThreshold: _auInt(json['ending_threshold']),
      endingPresentation: _auStr(json['ending_presentation']),
    );
  }

  /// Daftar id adegan yang ada, dipakai editor untuk memeriksa target panah.
  List<String> get sceneIds =>
      scenes.map((scene) => scene.id).where((id) => id.isNotEmpty).toList();

  Map<String, dynamic> toJson() => <String, dynamic>{
        'start': start,
        'scenes': scenes.map((scene) => scene.toJson()).toList(),
        'endings': endings.map((key, value) => MapEntry(key, value.toJson())),
        if (playback.isNotEmpty) 'playback': playback,
        if (singleEnding) 'single_ending': singleEnding,
        if (endingThreshold != 0) 'ending_threshold': endingThreshold,
        if (endingPresentation.isNotEmpty)
          'ending_presentation': endingPresentation,
      };

  AuFlow copy() => AuFlow(
        start: start,
        scenes: scenes.map((scene) => scene.copy()).toList(),
        endings: endings.map((key, value) => MapEntry(key, value.copy())),
        playback: playback,
        singleEnding: singleEnding,
        endingThreshold: endingThreshold,
        endingPresentation: endingPresentation,
      );
}

/// Unit pemotongan progresif untuk player lama.
class AuCheckpoint {
  int id;
  String title;
  List<AuScene> scenes;

  AuCheckpoint({this.id = 0, this.title = '', List<AuScene>? scenes})
      : scenes = scenes ?? <AuScene>[];

  factory AuCheckpoint.fromJson(Map<String, dynamic> json) => AuCheckpoint(
        id: _auInt(json['id']),
        title: _auStr(json['title']),
        scenes: _auList(json['scenes'])
            .map((item) => AuScene.fromJson(_auMap(item)))
            .toList(),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        if (title.isNotEmpty) 'title': title,
        if (scenes.isNotEmpty)
          'scenes': scenes.map((scene) => scene.toJson()).toList(),
      };
}

/// Identitas cerita.
class AuMeta {
  String id;
  String title;
  String city;
  String district;
  String description;

  AuMeta({
    this.id = '',
    this.title = '',
    this.city = '',
    this.district = '',
    this.description = '',
  });

  factory AuMeta.fromJson(Map<String, dynamic> json) => AuMeta(
        id: _auStr(json['id']),
        title: _auStr(json['title']),
        city: _auStr(json['city']),
        district: _auStr(json['district']),
        description: _auStr(json['description']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (id.isNotEmpty) 'id': id,
        if (title.isNotEmpty) 'title': title,
        if (city.isNotEmpty) 'city': city,
        if (district.isNotEmpty) 'district': district,
        if (description.isNotEmpty) 'description': description,
      };

  AuMeta copy() => AuMeta(
        id: id,
        title: title,
        city: city,
        district: district,
        description: description,
      );
}

/// Susunan ikon di layar utama, bottom bar, dan widget.
///
/// Menyembunyikan ikon memindahkannya ke [hidden]; isinya tidak dihapus.
class AuHomeScreen {
  List<String> apps;
  List<String> dock;
  List<String> widgets;
  List<String> hidden;

  AuHomeScreen({
    List<String>? apps,
    List<String>? dock,
    List<String>? widgets,
    List<String>? hidden,
  })  : apps = List<String>.of(apps ?? <String>[]),
        dock = List<String>.of(dock ?? <String>[]),
        widgets = List<String>.of(widgets ?? <String>[]),
        hidden = List<String>.of(hidden ?? <String>[]);

  factory AuHomeScreen.fromJson(Map<String, dynamic> json) => AuHomeScreen(
        apps: _auStrList(json['apps']),
        dock: _auStrList(json['dock']),
        widgets: _auStrList(json['widgets']),
        hidden: _auStrList(json['hidden']),
      );

  bool get isEmpty =>
      apps.isEmpty && dock.isEmpty && widgets.isEmpty && hidden.isEmpty;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (apps.isNotEmpty) 'apps': apps,
        if (dock.isNotEmpty) 'dock': dock,
        if (widgets.isNotEmpty) 'widgets': widgets,
        if (hidden.isNotEmpty) 'hidden': hidden,
      };

  AuHomeScreen copy() => AuHomeScreen(
        apps: apps,
        dock: dock,
        widgets: widgets,
        hidden: hidden,
      );
}

/// Konfigurasi ponsel yang dibaca pembaca.
class AuDevice {
  String name;
  String owner;
  String city;
  String pageTitle;
  String frame; // iphone | android
  String appearance; // light | dark
  String fontFamily;
  String chatApp;
  String secondaryChatApp;
  bool allowReaderName;
  String startDate;
  int startMinute; // 0-1439
  String passcode;
  String passcodeClue;
  String weatherTemp;
  String weatherCond;
  List<String> wallpapers;
  Map<String, int> unread;
  AuHomeScreen homeScreen;

  AuDevice({
    this.name = '',
    this.owner = '',
    this.city = '',
    this.pageTitle = '',
    this.frame = 'iphone',
    this.appearance = 'light',
    this.fontFamily = 'default',
    this.chatApp = '',
    this.secondaryChatApp = '',
    this.allowReaderName = false,
    this.startDate = '',
    this.startMinute = 0,
    this.passcode = '',
    this.passcodeClue = '',
    this.weatherTemp = '',
    this.weatherCond = '',
    List<String>? wallpapers,
    Map<String, int>? unread,
    AuHomeScreen? homeScreen,
  })  : wallpapers = List<String>.of(wallpapers ?? <String>[]),
        unread = Map<String, int>.of(unread ?? <String, int>{}),
        homeScreen = homeScreen ?? AuHomeScreen();

  /// Ponsel kosong dengan nilai awal yang sama seperti web dan studio lama.
  factory AuDevice.empty() => AuDevice(startMinute: 1395);

  factory AuDevice.fromJson(Map<String, dynamic> json) {
    final unread = <String, int>{};
    _auMap(json['unread']).forEach((key, value) {
      unread[key] = _auInt(value);
    });
    return AuDevice(
      name: _auStr(json['name']),
      owner: _auStr(json['owner']),
      city: _auStr(json['city']),
      pageTitle: _auStr(json['page_title']),
      frame: _auStr(json['frame']).isEmpty ? 'iphone' : _auStr(json['frame']),
      appearance: _auStr(json['appearance']).isEmpty ? 'light' : _auStr(json['appearance']),
      fontFamily: _auStr(json['font_family']).isEmpty ? 'default' : _auStr(json['font_family']),
      chatApp: _auStr(json['chat_app']),
      secondaryChatApp: _auStr(json['secondary_chat_app']),
      allowReaderName: json['allow_reader_name'] == true,
      startDate: _auStr(json['start_date']),
      startMinute: _auInt(json['start_minute']),
      passcode: _auStr(json['passcode']),
      passcodeClue: _auStr(json['passcode_clue']),
      weatherTemp: _auStr(json['weather_temp']),
      weatherCond: _auStr(json['weather_cond']),
      wallpapers: _auStrList(json['wallpapers']),
      unread: unread,
      homeScreen: AuHomeScreen.fromJson(_auMap(json['home_screen'])),
    );
  }

  /// Jam mulai cerita sebagai "HH:MM", dipakai editor dan pratinjau.
  String get startClock => auMinuteToClock(startMinute);

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (name.isNotEmpty) 'name': name,
        if (owner.isNotEmpty) 'owner': owner,
        if (city.isNotEmpty) 'city': city,
        if (pageTitle.isNotEmpty) 'page_title': pageTitle,
        if (frame.isNotEmpty) 'frame': frame,
        if (appearance.isNotEmpty) 'appearance': appearance,
        if (fontFamily.isNotEmpty) 'font_family': fontFamily,
        if (chatApp.isNotEmpty) 'chat_app': chatApp,
        if (secondaryChatApp.isNotEmpty)
          'secondary_chat_app': secondaryChatApp,
        if (allowReaderName) 'allow_reader_name': allowReaderName,
        if (startDate.isNotEmpty) 'start_date': startDate,
        if (startMinute != 0) 'start_minute': startMinute,
        if (passcode.isNotEmpty) 'passcode': passcode,
        if (passcodeClue.isNotEmpty) 'passcode_clue': passcodeClue,
        if (weatherTemp.isNotEmpty) 'weather_temp': weatherTemp,
        if (weatherCond.isNotEmpty) 'weather_cond': weatherCond,
        if (wallpapers.isNotEmpty) 'wallpapers': wallpapers,
        if (unread.isNotEmpty) 'unread': unread,
        if (!homeScreen.isEmpty) 'home_screen': homeScreen.toJson(),
      };

  AuDevice copy() => AuDevice(
        name: name,
        owner: owner,
        city: city,
        pageTitle: pageTitle,
        frame: frame,
        appearance: appearance,
        fontFamily: fontFamily,
        chatApp: chatApp,
        startDate: startDate,
        startMinute: startMinute,
        passcode: passcode,
        passcodeClue: passcodeClue,
        weatherTemp: weatherTemp,
        weatherCond: weatherCond,
        wallpapers: wallpapers,
        unread: unread,
        homeScreen: homeScreen.copy(),
      );
}

/// Satu tokoh dalam cerita.
class AuCharacter {
  String id;
  String name;
  String avatar;
  String bio;
  String role; // owner | companion | person | group

  AuCharacter({
    this.id = '',
    this.name = '',
    this.avatar = '',
    this.bio = '',
    this.role = '',
  });

  factory AuCharacter.fromJson(Map<String, dynamic> json) {
    final id = _auStr(json['id']).isEmpty ? _auStr(json['name']) : _auStr(json['id']);
    final name = _auStr(json['name']).isEmpty ? id : _auStr(json['name']);
    return AuCharacter(
      id: id,
      name: name,
      avatar: _auStr(json['avatar']).isEmpty
          ? _auStr(json['avatar_url'])
          : _auStr(json['avatar']),
      bio: _auStr(json['bio']),
      role: _auStr(json['role']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        if (avatar.isNotEmpty) 'avatar': avatar,
        if (bio.isNotEmpty) 'bio': bio,
        if (role.isNotEmpty) 'role': role,
      };

  AuCharacter copy() =>
      AuCharacter(id: id, name: name, avatar: avatar, bio: bio, role: role);
}

/// Seluruh pemain. [display] memisahkan id internal dari nama tampil.
class AuCharacters {
  AuCharacter? owner;
  AuCharacter? companion;
  List<AuCharacter> people;
  Map<String, String> display;
  Map<String, int> groups;

  AuCharacters({
    this.owner,
    this.companion,
    List<AuCharacter>? people,
    Map<String, String>? display,
    Map<String, int>? groups,
  })  : people = people ?? <AuCharacter>[],
        display = Map<String, String>.of(display ?? <String, String>{}),
        groups = Map<String, int>.of(groups ?? <String, int>{});

  factory AuCharacters.empty() => AuCharacters();

  /// Menerima bentuk v2 (objek) maupun array v1 yang dikirim studio lama.
  factory AuCharacters.fromJson(dynamic raw) {
    if (raw is List) {
      final out = AuCharacters();
      for (final item in raw) {
        final character = AuCharacter.fromJson(_auMap(item));
        final role = character.role.toLowerCase().trim();
        if (role == 'owner' && out.owner == null) {
          out.owner = character;
        } else if (role == 'companion' && out.companion == null) {
          out.companion = character;
        } else {
          out.people.add(character);
        }
        final key = character.id.isNotEmpty ? character.id : character.name;
        if (key.isNotEmpty) {
          out.display.putIfAbsent(
            key,
            () => character.name.isNotEmpty ? character.name : key,
          );
        }
      }
      return out;
    }

    final json = _auMap(raw);
    final out = AuCharacters(
      owner: json['owner'] == null ? null : AuCharacter.fromJson(_auMap(json['owner'])),
      companion:
          json['companion'] == null ? null : AuCharacter.fromJson(_auMap(json['companion'])),
      people: _auList(json['people'])
          .map((item) => AuCharacter.fromJson(_auMap(item)))
          .toList(),
    );
    _auMap(json['display']).forEach((key, value) {
      out.display[key] = _auStr(value);
    });
    _auMap(json['groups']).forEach((key, value) {
      out.groups[key] = _auInt(value);
    });
    return out;
  }

  bool get isEmpty =>
      owner == null && companion == null && people.isEmpty && display.isEmpty;

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (owner != null) 'owner': owner!.toJson(),
        if (companion != null) 'companion': companion!.toJson(),
        if (people.isNotEmpty)
          'people': people.map((person) => person.toJson()).toList(),
        if (display.isNotEmpty) 'display': display,
        if (groups.isNotEmpty) 'groups': groups,
      };

  AuCharacters copy() => AuCharacters(
        owner: owner?.copy(),
        companion: companion?.copy(),
        people: people.map((person) => person.copy()).toList(),
        display: display,
        groups: groups,
      );
}

/// Dokumen konfigurasi ponsel per serial.
class PhoneDoc {
  int formatVersion;
  int revision;
  AuMeta meta;
  AuDevice device;
  AuCharacters characters;
  Map<String, dynamic> apps;

  PhoneDoc({
    this.formatVersion = auFormatVersion,
    this.revision = 0,
    AuMeta? meta,
    AuDevice? device,
    AuCharacters? characters,
    Map<String, dynamic>? apps,
  })  : meta = meta ?? AuMeta(),
        device = device ?? AuDevice.empty(),
        characters = characters ?? AuCharacters.empty(),
        apps = Map<String, dynamic>.of(apps ?? <String, dynamic>{});

  /// Dokumen ponsel v2 minimal, dipakai saat serial belum punya konfigurasi.
  factory PhoneDoc.empty() => PhoneDoc(formatVersion: auFormatVersion);

  /// Membaca dokumen v2 maupun v1 datar.
  ///
  /// Bila `format_version` tidak ada, dokumen dianggap v1 dan key datar lama
  /// dinaikkan ke struktur v2. Ini yang membuat studio bisa membuka cerita lama
  /// tanpa migrasi manual.
  factory PhoneDoc.fromJson(Map<String, dynamic> json) {
    if (_auInt(json['format_version']) < auFormatVersion) {
      return PhoneDoc._fromLegacy(json);
    }

    final apps = <String, dynamic>{};
    _auMap(json['apps']).forEach((key, value) {
      apps[key] = value;
    });

    return PhoneDoc(
      formatVersion: auFormatVersion,
      revision: _auInt(json['revision']),
      meta: AuMeta.fromJson(_auMap(json['meta'])),
      device: AuDevice.fromJson(_auMap(json['device'])),
      characters: AuCharacters.fromJson(json['characters']),
      apps: apps,
    );
  }

  /// Menaikkan dokumen v1 datar yang ditulis studio lama.
  factory PhoneDoc._fromLegacy(Map<String, dynamic> json) {
    final device = AuDevice.empty();

    device.frame = 'iphone';
    device.appearance = _auStr(json['appearance']).isEmpty
        ? 'light'
        : _auStr(json['appearance']);
    device.fontFamily = _auStr(json['font_family']).isEmpty
        ? 'default'
        : _auStr(json['font_family']);
    device.chatApp = _auStr(json['chat_app']);
    device.owner = _auStr(json['phone_owner']);
    device.city = _auStr(json['city']);
    device.name = _auStr(json['device_name']);
    device.pageTitle = _auStr(json['page_title']);
    device.startDate = _auStr(json['story_date']);
    device.passcode = _auStr(json['passcode']);
    device.passcodeClue = _auStr(json['passcode_clue']);
    device.weatherTemp = _auStr(json['weather_temp']);
    device.weatherCond = _auStr(json['weather_cond']);
    device.startMinute = auClockToMinute(_auStr(json['story_clock']));

    final wallpaper = _auStr(json['wallpaper_url']).trim();
    if (wallpaper.isNotEmpty) device.wallpapers = <String>[wallpaper];

    final homeScreen = _auMap(json['home_screen']);
    if (homeScreen.isNotEmpty) {
      device.homeScreen = AuHomeScreen.fromJson(homeScreen);
    }

    final unread = _auMap(json['unread']);
    unread.forEach((key, value) {
      device.unread[key] = _auInt(value);
    });

    // Aplikasi v1 disimpan sebagai key datar; dipetakan ke bentuk bersarang v2
    // yang sama dengan normalizer Go dan web.
    final apps = <String, dynamic>{};
    final chatApp = _auStr(json['chat_app']);
    final status = _auMap(json['app_status']);
    if (status.isNotEmpty) {
      apps['chat'] = <String, dynamic>{
        'app': chatApp.isNotEmpty ? chatApp : 'whatsapp',
      };
    }
    final notes = _auList(json['notes']);
    if (notes.isNotEmpty) apps['notes'] = notes;
    final photos = _auList(json['photos']);
    if (photos.isNotEmpty) {
      apps['photos'] = <String, dynamic>{'sections': photos};
    }
    final instagram = _auList(json['instagram_posts']);
    if (instagram.isNotEmpty) {
      apps['instagram'] = <String, dynamic>{'posts': instagram};
    }
    final xPosts = _auList(json['x_posts']);
    if (xPosts.isNotEmpty) {
      apps['social'] = <String, dynamic>{'posts': xPosts};
    }

    return PhoneDoc(
      formatVersion: auFormatVersion,
      revision: _auInt(json['revision']),
      meta: AuMeta.fromJson(_auMap(json['meta'])),
      device: device,
      characters: AuCharacters.fromJson(json['characters']),
      apps: apps,
    );
  }

  /// Selalu menulis `format_version: 2`, apa pun bentuk dokumen asalnya.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'format_version': auFormatVersion,
        if (revision != 0) 'revision': revision,
        if (meta.toJson().isNotEmpty) 'meta': meta.toJson(),
        'device': device.toJson(),
        if (!characters.isEmpty) 'characters': characters.toJson(),
        if (apps.isNotEmpty) 'apps': apps,
      };

  PhoneDoc copy() => PhoneDoc(
        formatVersion: formatVersion,
        revision: revision,
        meta: meta.copy(),
        device: device.copy(),
        characters: characters.copy(),
        apps: apps,
      );
}

/// Dokumen naskah per episode.
class ScriptDoc {
  int formatVersion;
  int revision;
  AuFlow flow;

  /// Dipertahankan untuk dokumen lama dan player yang sudah berjalan.
  List<AuCheckpoint> checkpoints;

  List<dynamic> instagramPosts;
  List<dynamic> xPosts;
  List<dynamic> notes;
  List<dynamic> photos;

  ScriptDoc({
    this.formatVersion = auFormatVersion,
    this.revision = 0,
    AuFlow? flow,
    List<AuCheckpoint>? checkpoints,
    List<dynamic>? instagramPosts,
    List<dynamic>? xPosts,
    List<dynamic>? notes,
    List<dynamic>? photos,
  })  : flow = flow ?? AuFlow(),
        checkpoints = checkpoints ?? <AuCheckpoint>[],
        instagramPosts = instagramPosts ?? <dynamic>[],
        xPosts = xPosts ?? <dynamic>[],
        notes = notes ?? <dynamic>[],
        photos = photos ?? <dynamic>[];

  /// Dokumen naskah v2 minimal, dipakai saat episode belum punya naskah.
  factory ScriptDoc.empty() => ScriptDoc(formatVersion: auFormatVersion);

  /// Membaca dokumen v2 maupun v1.
  ///
  /// Bila ada `checkpoints` tanpa `flow`, checkpoint tetap di-parse supaya
  /// cerita lama bisa diedit. Flow hanya diisi bila key-nya benar-benar ada.
  factory ScriptDoc.fromJson(Map<String, dynamic> json) {
    final rawFlow = _auMap(json['flow']);
    return ScriptDoc(
      formatVersion: auFormatVersion,
      revision: _auInt(json['revision']),
      flow: rawFlow.isEmpty ? null : AuFlow.fromJson(rawFlow),
      checkpoints: _auList(json['checkpoints'])
          .map((item) => AuCheckpoint.fromJson(_auMap(item)))
          .toList(),
      instagramPosts: _auList(json['instagram_posts']),
      xPosts: _auList(json['x_posts']),
      notes: _auList(json['notes']),
      photos: _auList(json['photos']),
    );
  }

  /// Selalu menulis `format_version: 2`, apa pun bentuk dokumen asalnya.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'format_version': auFormatVersion,
        if (revision != 0) 'revision': revision,
        'flow': flow.toJson(),
        if (checkpoints.isNotEmpty)
          'checkpoints': checkpoints.map((cp) => cp.toJson()).toList(),
        if (instagramPosts.isNotEmpty) 'instagram_posts': instagramPosts,
        if (xPosts.isNotEmpty) 'x_posts': xPosts,
        if (notes.isNotEmpty) 'notes': notes,
        if (photos.isNotEmpty) 'photos': photos,
      };

  ScriptDoc copy() => ScriptDoc(
        formatVersion: formatVersion,
        revision: revision,
        flow: flow.copy(),
        checkpoints: checkpoints.map((cp) => cp).toList(),
        instagramPosts: List<dynamic>.of(instagramPosts),
        xPosts: List<dynamic>.of(xPosts),
        notes: List<dynamic>.of(notes),
        photos: List<dynamic>.of(photos),
      );
}

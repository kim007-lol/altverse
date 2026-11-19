import 'dart:convert';
import 'dart:io';

import 'package:au_reader/core/constants/api_endpoints.dart';
import 'package:au_reader/features/author/models/au_modern_schema.dart';
import 'package:au_reader/features/author/modern/modern_editors.dart';
import 'package:au_reader/features/reader/widgets/modern_phone_player.dart';
import 'package:flutter_test/flutter_test.dart';

/// Uji paritas lintas-runtime untuk kontrak AU Modern.
///
/// Berkas `contracts/au-modern-contract.json` adalah sumber kebenaran bersama.
/// Sisi Go (pkg/modernau/contract_parity_test.go) dan sisi TS
/// (web_app/lib/au-contract.test.ts) membaca berkas yang sama. Sebelumnya uji
/// di sini hanya membandingkan daftar Dart dengan daftar Dart lain, sehingga
/// penyimpangan nyata (mis. id 'social' yang tidak dikenali resolver ikon)
/// lolos tanpa terdeteksi.
///
/// Test dijalankan dari direktori `frontend/`, jadi kontrak berada di `../contracts`.
Map<String, dynamic> _loadContract() {
  final file = File('../contracts/au-modern-contract.json');
  if (!file.existsSync()) {
    fail('Kontrak bersama tidak ditemukan di ${file.absolute.path}');
  }
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}

void main() {
  late Map<String, dynamic> contract;
  late List<String> sceneTypes;
  late List<String> authorSceneTypes;
  late Map<String, dynamic> apps;

  setUpAll(() {
    contract = _loadContract();
    sceneTypes = (contract['scene_types'] as List).cast<String>();
    authorSceneTypes = (contract['author_scene_types'] as List).cast<String>();
    apps = Map<String, dynamic>.from(contract['apps'] as Map);
  });

  test('format_version kontrak sama dengan yang ditulis model Dart', () {
    expect(contract['format_version'], auFormatVersion);
  });

  test('kontrak memuat tipe adegan yang dipakai player', () {
    // Tipe yang benar-benar dirender player Flutter. Kalau kontrak berhenti
    // memuat salah satunya, Studio bisa menawarkan sesuatu yang tidak tampil.
    const renderedByPlayer = {'chat', 'call', 'ending', 'tweet', 'narasi', 'image', 'photo'};
    for (final t in renderedByPlayer) {
      expect(sceneTypes, contains(t), reason: 'player merender $t tapi kontrak tidak memuatnya');
    }
  });

  test('palet author Flutter sama persis dengan tipe author canonical kontrak', () {
    expect(modernSceneNames.keys.toSet(), authorSceneTypes.toSet());
    expect(modernSceneNames.length, authorSceneTypes.length);
  });

  test('setiap id aplikasi kontrak dikenali resolver ikon Flutter', () {
    // Ikon yang tidak dikenali jatuh ke default messages.png, sehingga ikon X
    // tampil sebagai ikon pesan. Uji ini menangkap id baru yang belum dipetakan.
    for (final id in apps.keys) {
      expect(
        IosRealAppIcon.isKnownIconKey(id),
        isTrue,
        reason: "id aplikasi '$id' dari kontrak belum dipetakan di pemetaan ikon Flutter",
      );
    }
  });

  test('aset ikon yang dipakai id kontrak benar-benar ada di disk', () {
    for (final id in apps.keys) {
      final rel = IosRealAppIcon.assetPathFor(id);
      expect(
        File(rel).existsSync(),
        isTrue,
        reason: 'aset ikon hilang untuk id $id: $rel',
      );
    }
  });

  test('endpoint skema AU Modern menunjuk jalur yang disajikan server', () {
    expect(ApiEndpoints.authorAuSchema, 'author/au/schema');
  });
}

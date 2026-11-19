/**
 * Uji paritas lintas-runtime untuk kontrak AU Modern.
 *
 * Berkas `contracts/au-modern-contract.json` adalah sumber kebenaran bersama.
 * Sisi Go (backend_golang/pkg/modernau/contract_parity_test.go) dan sisi Dart
 * (frontend/test/au_scene_type_parity_test.dart) membaca berkas yang sama.
 *
 * Jalankan dengan test runner bawaan Node, tanpa dependency tambahan:
 *   node --test lib/au-contract.test.ts
 */
import { test, describe } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

import { AU_APPS, AU_FORMAT_VERSION, AU_LIMITS, AU_SCENE_TYPES } from "./au-schema.ts";
import { modernAuthorSceneTypes } from "./modern-scene-types.ts";

const CONTRACT = JSON.parse(
  readFileSync(new URL("../../contracts/au-modern-contract.json", import.meta.url), "utf8")
) as {
  format_version: number;
  scene_types: string[];
  author_scene_types: string[];
  apps: Record<string, string>;
  document_limits: Record<string, number>;
};

describe("kontrak AU Modern", () => {
  test("format_version sama dengan AU_FORMAT_VERSION", () => {
    assert.equal(CONTRACT.format_version, AU_FORMAT_VERSION);
  });

  test("scene_types kontrak sama persis dengan AU_SCENE_TYPES", () => {
    assert.deepEqual(CONTRACT.scene_types, [...AU_SCENE_TYPES]);
  });

  test("palet author modern sama persis dengan katalog scene editor", () => {
    assert.deepEqual(
      CONTRACT.author_scene_types,
      modernAuthorSceneTypes.map((scene) => scene.value),
    );
  });

  test("setiap id aplikasi kontrak punya nama tampilan di AU_APPS", () => {
    for (const id of Object.keys(CONTRACT.apps)) {
      assert.ok(
        id in AU_APPS,
        `id aplikasi '${id}' dari kontrak tidak ada di AU_APPS`
      );
    }
  });

  test("batas dokumen kontrak cocok dengan AU_LIMITS", () => {
    const map: Record<string, number> = {
      max_title: AU_LIMITS.maxTitle,
      max_city: AU_LIMITS.maxCity,
      max_desc: AU_LIMITS.maxDescription,
      max_slug: AU_LIMITS.maxSlug,
      max_device: AU_LIMITS.maxDeviceName,
      max_page_title: AU_LIMITS.maxPageTitle,
      passcode_min: AU_LIMITS.passcodeMin,
      passcode_max: AU_LIMITS.passcodeMax,
      homescreen_max: AU_LIMITS.homescreenMax,
      dock_max: AU_LIMITS.dockMax,
    };
    for (const [key, want] of Object.entries(map)) {
      assert.equal(
        CONTRACT.document_limits[key],
        want,
        `document_limits.${key} kontrak != AU_LIMITS`
      );
    }
  });
});

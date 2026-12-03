"use client";

import { apiDelete, apiGet, apiPost, apiPut, invalidateApiCache } from "./api-client";
import {
  fromServerClassicCharacter,
  type ClassicCastMember,
} from "./classic-studio-logic";

export interface UniverseSummary {
  id: number;
  author_id: number;
  name: string;
  premise: string;
  cover_url?: string | null;
  series_count: number;
  character_count: number;
  created_at?: string;
  updated_at?: string;
}

export interface UniverseDetail extends UniverseSummary {
  series?: any[];
}

export interface UniverseInputPayload {
  name: string;
  premise?: string;
  cover_url?: string | null;
}

export interface CastSourceSeriesSummary {
  id: number;
  title: string;
  au_type: string;
  universe_id?: number | null;
  character_count: number;
}

export interface CastSourcesResponse {
  universes: UniverseSummary[];
  series: CastSourceSeriesSummary[];
}

export interface ImportClassicCastPayload {
  source_type: "universe" | "series";
  source_id: number;
  char_keys?: string[];
}

export interface ImportClassicCastResponse {
  imported_count: number;
  skipped_count: number;
  characters: ClassicCastMember[];
}

export interface ImportModernCastPayload {
  source_type: "universe" | "series";
  source_id: number;
  existing_characters?: Record<string, any>[];
  char_keys?: string[];
}

export interface ImportModernCastResponse {
  imported_count: number;
  skipped_count: number;
  characters: Record<string, any>[];
}

function extractAvatarKeyForServer(raw?: string | null): string | null {
  if (!raw || !raw.trim()) return null;
  let val = raw.trim();
  if (val.startsWith("http://") || val.startsWith("https://")) {
    try {
      val = new URL(val).pathname;
    } catch {
      return null;
    }
  }
  val = val.replace(/^\/+/, "").replace(/^(?:api\/(?:v1\/)?images\/+|images\/+)/i, "");
  return val || null;
}

export async function listUniverses(force = true) {
  return apiGet<{ universes: UniverseSummary[] }>("author/universes", undefined, {
    forceRefresh: force,
    allowStaleFallback: false,
  });
}

export async function createUniverse(payload: UniverseInputPayload) {
  const res = await apiPost<{ universe: UniverseSummary }>("author/universes", {
    name: payload.name.trim(),
    premise: (payload.premise || "").trim(),
    cover_url: payload.cover_url?.trim() || undefined,
  });
  if (res.success) {
    invalidateApiCache("author/universes");
    invalidateApiCache("author/cast-sources");
  }
  return res;
}

export async function getUniverse(id: number, force = true) {
  return apiGet<{ universe: UniverseDetail }>(`author/universes/${id}`, undefined, {
    forceRefresh: force,
    allowStaleFallback: false,
  });
}

export async function updateUniverse(id: number, payload: UniverseInputPayload) {
  const res = await apiPut<{ universe: UniverseSummary }>(`author/universes/${id}`, {
    name: payload.name.trim(),
    premise: (payload.premise || "").trim(),
    cover_url: payload.cover_url?.trim() || undefined,
  });
  if (res.success) {
    invalidateApiCache("author/universes");
    invalidateApiCache("author/cast-sources");
  }
  return res;
}

export async function deleteUniverse(id: number) {
  const res = await apiDelete(`author/universes/${id}`);
  if (res.success) {
    invalidateApiCache("author/universes");
    invalidateApiCache("author/series");
    invalidateApiCache("author/cast-sources");
  }
  return res;
}

export async function listUniverseCharacters(universeId: number) {
  const res = await apiGet<{ characters: any[] }>(
    `author/universes/${universeId}/characters`,
    undefined,
    { forceRefresh: true, allowStaleFallback: false },
  );
  if (!res.success) {
    return { ...res, characters: [] as ClassicCastMember[] };
  }
  const rawList = Array.isArray(res.data?.characters) ? res.data.characters : [];
  return {
    ...res,
    characters: rawList.map(fromServerClassicCharacter),
  };
}

export async function upsertUniverseCharacter(
  universeId: number,
  char: Partial<ClassicCastMember> & { char_key: string; display_name: string },
  sortOrder = 0,
) {
  const res = await apiPost<{ character: any }>(
    `author/universes/${universeId}/characters`,
    {
      char_key: char.char_key,
      display_name: char.display_name,
      full_name: char.full_name || "",
      handle: char.handle || "",
      avatar_r2_key: extractAvatarKeyForServer(char.avatar_url),
      avatar_color: char.avatar_color || "#D97706",
      role_color: char.role_color || char.avatar_color || "#D97706",
      role_tag: char.role_tag || null,
      verified_tier: char.verified_tier || "none",
      is_protagonist: Boolean(char.is_protagonist),
      gender: char.gender || "unspecified",
      default_theme: char.default_theme || "auto",
      contact_aliases: char.contact_aliases || {},
      sort_order: sortOrder,
    },
  );
  if (res.success) {
    invalidateApiCache("author/universes");
    invalidateApiCache("author/cast-sources");
  }
  return res;
}

export async function deleteUniverseCharacter(universeId: number, charKey: string) {
  const res = await apiDelete(
    `author/universes/${universeId}/characters/${encodeURIComponent(charKey)}`,
  );
  if (res.success) {
    invalidateApiCache("author/universes");
    invalidateApiCache("author/cast-sources");
  }
  return res;
}

export async function listCastSources() {
  return apiGet<CastSourcesResponse>("author/cast-sources", undefined, {
    forceRefresh: true,
    allowStaleFallback: false,
  });
}

export async function importClassicCharacters(
  seriesId: number,
  payload: ImportClassicCastPayload,
) {
  const res = await apiPost<{
    imported_count: number;
    skipped_count: number;
    characters: any[];
  }>(`author/series/${seriesId}/classic-characters/import`, payload);

  if (!res.success || !res.data) {
    return {
      ...res,
      data: null as ImportClassicCastResponse | null,
    };
  }

  invalidateApiCache("author/episodes");
  invalidateApiCache("author/cast-sources");

  const mapped = Array.isArray(res.data.characters)
    ? res.data.characters.map(fromServerClassicCharacter)
    : [];

  return {
    ...res,
    data: {
      imported_count: Number(res.data.imported_count || 0),
      skipped_count: Number(res.data.skipped_count || 0),
      characters: mapped,
    } as ImportClassicCastResponse,
  };
}

export async function importModernCharacters(
  seriesId: number,
  payload: ImportModernCastPayload,
) {
  const res = await apiPost<ImportModernCastResponse>(
    `author/series/${seriesId}/modern-characters/import`,
    payload,
  );
  if (res.success) {
    invalidateApiCache("author/cast-sources");
  }
  return res;
}

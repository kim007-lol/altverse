import { friendlyModernError } from "./modern-feedback.ts";
import {
  findDirtyPanels,
  type ClassicPanelRecord,
} from "./classic-studio-logic.ts";
import type { ClassicAspectRatio } from "./classic-render-engine.ts";
export function lockClassicRatio(
  panels: ClassicPanelRecord[],
  ratio: ClassicAspectRatio,
): ClassicPanelRecord[] {
  return panels.map((p) => ({
    ...p,
    aspect_ratio: ratio,
    needs_rerender: p.needs_rerender || p.aspect_ratio !== ratio,
    doc_json: { ...p.doc_json, aspectRatio: ratio },
  }));
}
export function classicDraftContent(panels: ClassicPanelRecord[]) {
  return JSON.stringify(
    panels.map((p) => ({
      uid: p.panel_uid || p.client_uid,
      mode: p.mode,
      skin: p.skin,
      theme: p.theme,
      ratio: p.aspect_ratio,
      doc: p.doc_json,
    })),
  );
}
export interface ClassicSaveDependencies {
  settings(): Promise<{ success: boolean; message?: string }>;
  save(panel: ClassicPanelRecord): Promise<ClassicPanelRecord | null>;
  remove(uid: string): Promise<{ success: boolean; message?: string }>;
  reorder(uids: string[]): Promise<{ success: boolean; message?: string }>;
  render(
    panel: ClassicPanelRecord,
    index: number,
    total: number,
  ): Promise<ClassicPanelRecord | null>;
  read(): Promise<ClassicPanelRecord[] | null>;
  checkpoint(panels: ClassicPanelRecord[]): void;
}
function confirmedDraftContent(panels: ClassicPanelRecord[]): string {
  const stable = (value: unknown): unknown => Array.isArray(value)
    ? value.map(stable)
    : value !== null && typeof value === "object"
      ? Object.fromEntries(Object.entries(value).sort(([a],[b]) => a.localeCompare(b)).map(([key,item]) => [key,stable(item)]))
      : value;
  // The API writes these two fields into doc_json as well as panel metadata.
  // Drop only matching duplicates; authored values and inconsistent metadata
  // must still fail confirmation.
  const normalized=panels.map(panel=>({...panel,doc_json:Object.fromEntries(Object.entries(panel.doc_json).filter(([key,value])=>!(key==="theme"&&value===panel.theme||key==="aspectRatio"&&value===panel.aspect_ratio)))}));
  return JSON.stringify(stable(JSON.parse(classicDraftContent(normalized))));
}
export async function saveClassicEpisode(
  panels: ClassicPanelRecord[],
  known: Set<string>,
  ratio: ClassicAspectRatio,
  deps: ClassicSaveDependencies,
  options: { render?: boolean } = {},
): Promise<ClassicPanelRecord[]> {
  const settings = await deps.settings();
  if (!settings.success)
    throw new Error(friendlyModernError(settings,"Pengaturan episode belum tersimpan. Draf tetap aman; coba simpan lagi."));
  const working = lockClassicRatio(panels, ratio);
  const previous = new Set(known);
  for (let i = 0; i < working.length; i++) {
    const source = working[i];
    const input =
      source.panel_uid && !known.has(source.panel_uid)
        ? { ...source, panel_uid: undefined }
        : source;
    const saved = await deps.save(input);
    if (!saved?.panel_uid)
      throw new Error(
        "Metadata slide " + (i + 1) + " belum tersimpan. Coba lagi.",
      );
    known.add(saved.panel_uid);
    working[i] = {
      ...source,
      ...saved,
      client_uid: source.client_uid || saved.client_uid,
      doc_json: source.doc_json,
      aspect_ratio: ratio,
      needs_rerender:
        source.needs_rerender ||
        saved.render_status !== "rendered" ||
        saved.doc_hash !== saved.rendered_doc_hash,
    };
    deps.checkpoint([...working]);
  }
  const alive = new Set(working.map((p) => p.panel_uid!));
  for (const uid of previous) {
    if (!alive.has(uid)) {
      const result = await deps.remove(uid);
      if (!result.success)
        throw new Error(
          friendlyModernError(result,"Slide yang dihapus belum tersinkron. Coba simpan lagi."),
        );
      known.delete(uid);
    }
  }
  const order = working.map((p) => p.panel_uid!);
  const reordered = await deps.reorder(order);
  if (!reordered.success)
    throw new Error(friendlyModernError(reordered,"Urutan slide belum tersimpan. Coba simpan lagi."));
  const dirty = options.render === false ? [] : findDirtyPanels(working);
  for (let i = 0; i < dirty.length; i++) {
    const panel = dirty[i];
    const uploaded = await deps.render(panel, i, dirty.length);
    if (!uploaded?.panel_uid)
      throw new Error("Render slide belum terkonfirmasi.");
    const index = working.findIndex((p) => p.panel_uid === uploaded.panel_uid);
    working[index] = { ...working[index], ...uploaded, needs_rerender: false };
    deps.checkpoint([...working]);
  }
  const confirmed = await deps.read();
  if (
    !confirmed ||
    confirmed.length !== working.length ||
    confirmed.some((p, i) => p.panel_uid !== order[i]) ||
    confirmedDraftContent(confirmed) !== confirmedDraftContent(working) ||
    (options.render !== false && findDirtyPanels(confirmed).length)
  )
    throw new Error(
      "Hasil simpan belum cocok saat dibuka kembali. Draf perangkat tetap tersedia.",
    );
  known.clear();
  confirmed.forEach((p) => p.panel_uid && known.add(p.panel_uid));
  deps.checkpoint(confirmed);
  return confirmed;
}

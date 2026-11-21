import { buildCloudSyncPlan, saveLocalClassicDraft, type LocalClassicDraft, type StorageLike } from "./classic-local-draft.ts";

export interface ClassicDraftCloud {
  series(payload: Record<string, unknown>): Promise<number>;
  episode(seriesId: number, payload: Record<string, unknown>): Promise<number>;
  character(seriesId: number, payload: Record<string, unknown>): Promise<void>;
  validateDestination?(destination: ClassicPlaygroundDestination): Promise<void>;
  findEmptyEpisode?(seriesId: number, title: string, episodeNumber: number): Promise<number | null>;
}

export interface ClassicPlaygroundDestination {
  seriesId: number;
  /** Omit to create a new episode. Existing episodes must be empty drafts. */
  episodeId?: number;
  episodeNumber: number;
}

/** Keep a Playground cast from overwriting live-linked characters in an existing series. */
function namespaceDraftCast(draft: LocalClassicDraft): LocalClassicDraft {
  const prefix = `pg_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 7)}_`;
  const keys = new Map(draft.characters.map((character, index) => [character.char_key, `${prefix}${index.toString(36)}_${character.char_key.slice(0, 40)}`.slice(0, 64)]));
  const remap = (value: unknown, field = ""): unknown => {
    if (Array.isArray(value)) return value.map(item => remap(item, field));
    if (value && typeof value === "object") return Object.fromEntries(Object.entries(value).map(([key, item]) => [key, key === "participantNameOverrides" && item && typeof item === "object" ? Object.fromEntries(Object.entries(item).map(([id, name]) => [keys.get(id) ?? id, name])) : remap(item, key)]));
    return typeof value === "string" && ["contactId", "senderId", "authorId", "participantKeys"].includes(field) ? keys.get(value) ?? value : value;
  };
  return { ...draft, characters: draft.characters.map(character => ({ ...character, char_key: keys.get(character.char_key)! })), panels: draft.panels.map(panel => ({ ...panel, doc_json: remap(panel.doc_json) as Record<string, unknown> })) };
}

export async function prepareClassicPlaygroundSync(
  draft: LocalClassicDraft,
  accountId: string | number,
  cloud: ClassicDraftCloud,
  storage?: StorageLike,
  destination?: ClassicPlaygroundDestination,
): Promise<{ seriesId: number; episodeId: number }> {
  const owner = String(accountId);
  const stored = draft.cloudTarget;
  if (stored?.accountId && stored.accountId !== owner) {
    throw new Error("Draf ini sedang dipindahkan ke akun lain. Masuk ke akun tersebut untuk melanjutkan.");
  }
  if (!stored?.seriesId && destination) {
    if (!Number.isSafeInteger(destination.seriesId) || destination.seriesId <= 0 || !Number.isSafeInteger(destination.episodeNumber) || destination.episodeNumber <= 0 || (destination.episodeId !== undefined && (!Number.isSafeInteger(destination.episodeId) || destination.episodeId <= 0))) throw new Error("Pilih tujuan draf yang valid.");
    if (!cloud.validateDestination) throw new Error("Tujuan draf belum diperiksa. Coba pilih kembali.");
    await cloud.validateDestination(destination);
    draft = namespaceDraftCast(draft);
  }
  const plan = buildCloudSyncPlan(draft);
  const target = {
    accountId: owner,
    seriesId: stored?.accountId === owner ? stored.seriesId : destination?.seriesId ?? 0,
    episodeId: stored?.accountId === owner ? stored.episodeId : destination?.episodeId ?? 0,
    ready: stored?.accountId === owner && stored.ready === true,
    episodeNumber: stored?.episodeNumber ?? destination?.episodeNumber ?? 1,
  };
  if (target.ready && target.seriesId > 0 && target.episodeId > 0) return target;
  const checkpoint = () => {
    if (!saveLocalClassicDraft({ ...draft, cloudTarget: target }, storage)) {
      throw new Error("Browser tidak bisa menyimpan progres draf. Aktifkan penyimpanan situs, lalu coba lagi.");
    }
  };
  checkpoint();
  if (target.seriesId <= 0) {
    const seriesId = await cloud.series({
      title: plan.seriesPayload.title,
      au_type: plan.seriesPayload.au_type,
      age_rating: "13+",
      description: "Draf dari Playground Classic",
      aspect_ratio: plan.seriesPayload.aspect_ratio,
      watermark_text: plan.seriesPayload.watermark_text,
    });
    if (!Number.isSafeInteger(seriesId) || seriesId <= 0) throw new Error("Serial belum dibuat. Coba lagi.");
    target.seriesId = seriesId;
    checkpoint();
  }
  if (target.episodeId <= 0) {
    const title = draft.title + " - Episode " + target.episodeNumber;
    const recovered = await cloud.findEmptyEpisode?.(target.seriesId, title, target.episodeNumber);
    const episodeId = recovered ?? await cloud.episode(target.seriesId, {
      title,
      episode_number: target.episodeNumber,
      coin_price: 0,
    });
    if (!Number.isSafeInteger(episodeId) || episodeId <= 0) throw new Error("Episode belum dibuat. Coba lagi.");
    target.episodeId = episodeId;
    checkpoint();
  }
  // The API upserts by character key, so repeating a partial attempt is safe.
  for (const character of plan.charactersPayloads) {
    await cloud.character(target.seriesId, character);
  }
  target.ready = true;
  checkpoint();
  return target;
}

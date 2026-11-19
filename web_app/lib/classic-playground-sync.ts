import { buildCloudSyncPlan, saveLocalClassicDraft, type LocalClassicDraft, type StorageLike } from "./classic-local-draft.ts";

export interface ClassicDraftCloud {
  series(payload: Record<string, unknown>): Promise<number>;
  episode(seriesId: number, payload: Record<string, unknown>): Promise<number>;
  character(seriesId: number, payload: Record<string, unknown>): Promise<void>;
}

export async function prepareClassicPlaygroundSync(
  draft: LocalClassicDraft,
  accountId: string | number,
  cloud: ClassicDraftCloud,
  storage?: StorageLike,
): Promise<{ seriesId: number; episodeId: number }> {
  const owner = String(accountId);
  const stored = draft.cloudTarget;
  if (stored?.accountId && stored.accountId !== owner) {
    throw new Error("Draf ini sedang dipindahkan ke akun lain. Masuk ke akun tersebut untuk melanjutkan.");
  }
  const plan = buildCloudSyncPlan(draft);
  const target = {
    accountId: owner,
    seriesId: stored?.accountId === owner ? stored.seriesId : 0,
    episodeId: stored?.accountId === owner ? stored.episodeId : 0,
    ready: stored?.accountId === owner && stored.ready === true,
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
    const episodeId = await cloud.episode(target.seriesId, {
      title: draft.title + " - Episode 1",
      episode_number: 1,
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

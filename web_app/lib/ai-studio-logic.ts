export const AI_STAGES = ["brainstorm", "blueprint_ready", "proposal_ready", "applied"] as const;
export const AI_JOB_STATUSES = ["queued", "running", "succeeded", "failed", "cancelled"] as const;
export const AI_BIBLE_FIELDS = ["premise", "tone", "world_rules", "pinned_notes", "character_notes", "open_threads"] as const;
export type AIBible = Record<typeof AI_BIBLE_FIELDS[number], string>;
export interface AIBeat { id: string; title: string; description: string; type: string; character_keys: string[] }
export interface AIBlueprint { revision?: number; title: string; summary: string; approved: boolean; beats: AIBeat[] }
export interface AIEpisodeMemory { episode_id: number; episode_number: number; title: string; source_kind: string; source_hash: string; summary: string; tail_text: string; quality: string; confirmed: boolean; stale: boolean }
export interface AIMemory { revision: number; story_bible: AIBible; episodes: AIEpisodeMemory[] }
export interface AIJob { id: string; action: string; status: typeof AI_JOB_STATUSES[number]; error_code?: string; message?: string; result?: Record<string, unknown> | null }
export interface AIState {
  series: { id: number; title: string; au_type: string };
  episode: { id: number; episode_number: number; title: string; modern_source_type?: string };
  capabilities: { enabled: boolean; configured: boolean; can_generate: boolean; can_apply: boolean; reason?: string; max_prompt_chars?: number };
  canvas: { fingerprint: string; revision: number; is_empty: boolean; anchors: { id: string; title: string; choices?: { index: number; label: string }[] }[] };
  memory: AIMemory;
  session: { revision: number; stage: string; messages: { role: string; content: string }[]; blueprint: AIBlueprint | null; proposal: { id: string; summary: string; kind: string; content: unknown; target?: {insert_mode:string;anchor_scene_id?:string;anchor_choice_index?:number} } | null; last_apply: { id: string; can_undo: boolean } | null; active_job?: AIJob | null };
  context: { greeting: string; previous_episode_id?: number; previous_summary?: string; previous_tail?: string; needs_recap: boolean; missing_episodes: (AIEpisodeMemory | number)[]; warnings: string[]; branches?: unknown[] };
  quota: { reset_at: string; chat: AIQuota; apply: AIQuota; digest: AIQuota };
}
export interface AIQuota { limit: number; used: number; remaining: number }
export function aiRequestId(): string { return globalThis.crypto?.randomUUID?.() || `ai_${Date.now().toString(36)}_${Math.random().toString(36).slice(2)}`; }
export function aiGuards(state: AIState) {
  return { expected_session_revision: state.session.revision, expected_memory_revision: state.memory.revision, expected_canvas_fingerprint: state.canvas.fingerprint };
}
export function emptyAIBible(value: Partial<AIBible> = {}): AIBible {
  return Object.fromEntries(AI_BIBLE_FIELDS.map(key => [key, typeof value[key] === "string" ? value[key] : ""])) as AIBible;
}
export function aiStateMatches(state: AIState, episodeId: number, seriesId?: number): boolean {
  return state?.episode?.id === episodeId && (!seriesId || state.series?.id === seriesId) && typeof state.canvas?.fingerprint === "string";
}
export function editAIBeat(blueprint: AIBlueprint, id: string, patch: Partial<AIBeat>): AIBlueprint {
  return { ...blueprint, approved: false, beats: blueprint.beats.map(beat => beat.id === id ? { ...beat, ...patch, id: beat.id } : beat) };
}
export function moveAIBeat(blueprint: AIBlueprint, id: string, direction: -1 | 1): AIBlueprint {
  const index = blueprint.beats.findIndex(beat => beat.id === id), target = index + direction;
  if (index < 0 || target < 0 || target >= blueprint.beats.length) return blueprint;
  const beats = [...blueprint.beats]; [beats[index], beats[target]] = [beats[target], beats[index]];
  return { ...blueprint, approved: false, beats };
}
export function aiBlueprintError(blueprint: AIBlueprint): string {
  if (!blueprint.title.trim()) return "Beri judul blueprint terlebih dahulu.";
  if (!blueprint.beats.length || blueprint.beats.length > 12) return "Blueprint memerlukan 1 sampai 12 bagian.";
  if (blueprint.beats.some(beat => !beat.title.trim() || !beat.description.trim())) return "Lengkapi judul dan isi setiap bagian sebelum menyetujui blueprint.";
  return "";
}
const AI_ERRORS: Record<string, string> = {
  needs_recap: "Lengkapi dan setujui ringkasan episode sebelumnya agar kelanjutannya tetap sesuai cerita.",
  source_changed: "Isi episode sumber berubah. Periksa ulang ringkasannya sebelum melanjutkan.",
  revision_conflict: "Draf atau ingatan seri berubah di perangkat lain. Muat ulang AI, lalu periksa usulannya lagi.",
  quota_exhausted: "Kuota AI hari ini sudah habis. Kamu tetap dapat menulis dan mengedit ingatan sendiri.",
  provider_unconfigured: "Layanan AI belum diaktifkan pengelola. Ingatan dan ringkasan manual tetap dapat digunakan.",
  provider_timeout: "AI belum selesai merespons. Tulisanmu tetap aman; periksa status atau coba lagi nanti.",
  provider_refused: "AI belum dapat membantu permintaan ini. Ubah penjelasanmu lalu coba lagi.",
  invalid_output: "Usulan AI belum memenuhi format studio. Drafmu belum diubah; coba susun ulang permintaan.",
  job_active: "Masih ada permintaan AI yang diproses. Tunggu atau batalkan permintaan itu terlebih dahulu.",
  attachment_expired: "Screenshot sudah kedaluwarsa. Pilih ulang file sebelum melanjutkan.",
  attachment_limit: "Batas unggahan screenshot untuk episode atau akunmu sudah tercapai. Gunakan gambar yang sudah diunggah atau coba lagi nanti.",
  context_too_large: "Konteks cerita terlalu panjang. Ringkas catatan atau pilih lebih sedikit screenshot.",
  feature_disabled: "AI sedang dinonaktifkan pengelola. Kamu tetap dapat menulis dan mengelola ingatan seri.",
};
export function aiFriendlyError(code?: string, fallback?: string): string { return AI_ERRORS[code || ""] || fallback || "Permintaan belum berhasil. Periksa koneksi lalu coba lagi; drafmu tetap aman."; }
export function aiJobFinished(job: AIJob): boolean { return ["succeeded", "failed", "cancelled"].includes(job.status); }
export function aiTargetUnchanged(before: string, current: string): boolean { return before !== "" && before === current; }
export function aiProposalCards(content: unknown): {title:string;kind:string;lines:string[];choices:string[]}[] {
  const record=(value:unknown):Record<string,unknown>=>value!==null&&typeof value==="object"&&!Array.isArray(value)?value as Record<string,unknown>:{};
  const object=record(content), scenes=record(record(object.script).flow).scenes;
  const items=Array.isArray(object.panels)?object.panels:Array.isArray(object.scenes)?object.scenes:Array.isArray(scenes)?scenes:Array.isArray(content)?content:[];
  return items.slice(0,12).map((value,index)=>{
    const item=record(value), doc=record(item.doc_json??item.doc), source=Object.keys(doc).length?doc:item;
    const lines=[source.text,source.dialogue,source.content,source.transcript,source.caption,source.note_text,source.post_text].filter((value):value is string=>typeof value==="string"&&Boolean(value.trim()));
    if(Array.isArray(source.messages))for(const value of source.messages){const message=record(value);if(typeof message.text==="string")lines.push(message.text);else if(message.media_url)lines.push("[Media dari aset cerita]");}
    const choices=Array.isArray(source.choices)?source.choices.map(value=>record(value).text).filter((value):value is string=>typeof value==="string"):[];
    return {title:typeof item.title==="string"?item.title:`Bagian ${index+1}`,kind:String(item.type||item.mode||item.skin||"Adegan"),lines:lines.slice(0,40),choices};
  });
}

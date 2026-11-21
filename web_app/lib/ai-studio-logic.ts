export const AI_STAGES = ["brainstorm", "blueprint_ready", "proposal_ready", "applied"] as const;
export const AI_JOB_STATUSES = ["queued", "running", "succeeded", "failed", "cancelled"] as const;
export const AI_BIBLE_FIELDS = ["premise", "tone", "world_rules", "pinned_notes", "character_notes", "open_threads"] as const;
export const AI_INPUT_LIMITS = { bibleField: 4000, bibleTotal: 12000, recap: 1600, tail: 2400, title: 120, blueprintSummary: 1600, beatDescription: 1600 } as const;
export const aiCharacterCount = (value: string): number => Array.from(value).length;
export type AIBible = Record<typeof AI_BIBLE_FIELDS[number], string>;
export interface AIBeat { id: string; title: string; description: string; type: string; character_keys: string[] }
export interface AIBlueprint { revision?: number; title: string; summary: string; approved: boolean; beats: AIBeat[] }
export interface AIEpisodeMemory { episode_id: number; episode_number: number; title: string; source_kind: string; source_hash: string; summary: string; tail_text: string; quality: string; confirmed: boolean; stale: boolean }
export interface AIMemory { revision: number; story_bible: AIBible; episodes: AIEpisodeMemory[] }
export interface AIJob { id: string; action: string; status: typeof AI_JOB_STATUSES[number]; error_code?: string; message?: string; result?: Record<string, unknown> | null }
export interface AIState {
  series: { id: number; title: string; au_type: string };
  episode: { id: number; episode_number: number; title: string; modern_source_type?: string };
  capabilities: { enabled: boolean; configured: boolean; available?: boolean; availability?: string; retry_at?: string | null; can_generate: boolean; can_digest?: boolean; can_apply: boolean; reason?: string; max_prompt_chars?: number };
  canvas: { fingerprint: string; revision: number; is_empty: boolean; anchors: { id: string; title: string; choices?: { index: number; label: string }[] }[] };
  memory: AIMemory;
  session: { revision: number; stage: string; messages: { role: string; content: string }[]; blueprint: AIBlueprint | null; proposal: { id: string; summary: string; kind: string; content: unknown; insert_mode?: string; target_id?: string; anchor_scene_id?: string; anchor_choice_index?: number; target?: {insert_mode:string;anchor_scene_id?:string;anchor_choice_index?:number} } | null; last_apply: { id: string; can_undo: boolean } | null; active_job?: AIJob | null };
  context: { greeting: string; previous_episode_id?: number; previous_summary?: string; previous_tail?: string; current_source?: AIEpisodeMemory & {needs_recap: boolean; has_images: boolean; reason: string}; needs_recap: boolean; missing_episodes: (AIEpisodeMemory | number)[]; warnings: string[]; branches?: unknown[] };
  quota: { reset_at: string; chat: AIQuota; apply: AIQuota; digest: AIQuota };
}
export interface AIQuota { limit: number; used: number; remaining: number }
export interface AIPendingJob { requestId: string; action: string; jobId?: string }
const pendingKey = (identity: string) => `altverse:ai-pending:${identity}`;
export function readAIPending(identity: string, storage?: Pick<Storage,"getItem">): AIPendingJob | null {
  try {
    const value = JSON.parse(storage?.getItem(pendingKey(identity)) || "null");
    return value && typeof value.requestId === "string" && typeof value.action === "string" && ["chat","prepare","inline-assist","digest"].includes(value.action) ? {requestId:value.requestId,action:value.action,...(typeof value.jobId === "string" ? {jobId:value.jobId} : {})} : null;
  } catch { return null; }
}
export function writeAIPending(identity: string, pending: AIPendingJob | null, storage?: Pick<Storage,"setItem"|"removeItem">): void {
  try {
    if (pending) storage?.setItem(pendingKey(identity), JSON.stringify({requestId:pending.requestId,action:pending.action,...(pending.jobId?{jobId:pending.jobId}:{})}));
    else storage?.removeItem(pendingKey(identity));
  } catch { /* Private browsing or storage limits must not break the editor. */ }
}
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
  if (aiCharacterCount(blueprint.title) > AI_INPUT_LIMITS.title) return "Judul blueprint maksimal 120 karakter. Ringkas judulnya sebelum menyimpan.";
  if (aiCharacterCount(blueprint.summary) > AI_INPUT_LIMITS.blueprintSummary) return "Ringkasan alur maksimal 1.600 karakter. Ringkas bagian yang berulang.";
  if (!blueprint.beats.length || blueprint.beats.length > 12) return "Blueprint memerlukan 1 sampai 12 bagian.";
  if (blueprint.beats.some(beat => !beat.title.trim() || !beat.description.trim())) return "Lengkapi judul dan isi setiap bagian sebelum menyetujui blueprint.";
  if (blueprint.beats.some(beat => aiCharacterCount(beat.title) > AI_INPUT_LIMITS.title)) return "Judul setiap bagian maksimal 120 karakter.";
  if (blueprint.beats.some(beat => aiCharacterCount(beat.description) > AI_INPUT_LIMITS.beatDescription)) return "Isi setiap bagian maksimal 1.600 karakter. Ringkas sebelum menyimpan blueprint.";
  if (blueprint.beats.some(beat => beat.character_keys.length > 40)) return "Setiap bagian dapat memakai maksimal 40 karakter cerita.";
  return "";
}
export function aiBibleError(bible: AIBible): string {
  const counts = AI_BIBLE_FIELDS.map(key => aiCharacterCount(bible[key]));
  if (counts.some(count => count > AI_INPUT_LIMITS.bibleField)) return "Setiap bagian ingatan maksimal 4.000 karakter. Ringkas catatan sebelum menyimpan.";
  if (counts.reduce((total, count) => total + count, 0) > AI_INPUT_LIMITS.bibleTotal) return "Total ingatan seri maksimal 12.000 karakter. Ringkas catatan tanpa menghapus fakta penting.";
  return "";
}
export function aiRecapError(summary: string, tail: string): string {
  if (aiCharacterCount(summary) > AI_INPUT_LIMITS.recap) return "Ringkasan maksimal 1.600 karakter. Ringkas inti cerita sebelum mengonfirmasi.";
  if (aiCharacterCount(tail) > AI_INPUT_LIMITS.tail) return "Adegan penutup maksimal 2.400 karakter. Pilih bagian akhir yang paling penting.";
  return "";
}
const AI_ERRORS: Record<string, string> = {
  needs_recap: "Lengkapi dan setujui ringkasan episode sebelumnya agar kelanjutannya tetap sesuai cerita.",
  source_changed: "Isi episode sumber berubah. Periksa ulang ringkasannya sebelum melanjutkan.",
  revision_conflict: "Draf atau ingatan seri berubah di perangkat lain. Muat ulang AI, lalu periksa usulannya lagi.",
  quota_exhausted: "Kuota AI hari ini sudah habis. Kamu tetap dapat menulis dan mengedit ingatan sendiri.",
  provider_unconfigured: "Layanan AI belum diaktifkan pengelola. Ingatan dan ringkasan manual tetap dapat digunakan.",
  provider_unavailable: "Layanan AI sedang sibuk atau menunggu batas pemakaian pulih. Coba lagi nanti; tulisanmu tetap aman.",
  not_found: "Episode atau proses AI tidak ditemukan. Kembali ke seri milikmu lalu buka ulang Studio.",
  forbidden: "Kamu tidak memiliki akses ke bantuan AI untuk episode ini.",
  unauthorized: "Sesimu sudah berakhir. Masuk lagi untuk melanjutkan.",
  provider_timeout: "AI belum selesai merespons. Tulisanmu tetap aman; periksa status atau coba lagi nanti.",
  provider_refused: "AI belum dapat membantu permintaan ini. Ubah penjelasanmu lalu coba lagi.",
  incomplete_output: "Jawaban AI terhenti sebelum selesai. Drafmu belum diubah. Coba minta perubahan yang lebih singkat.",
  invalid_output: "Usulan AI belum memenuhi format studio. Drafmu belum diubah; coba susun ulang permintaan.",
  job_active: "Masih ada permintaan AI yang diproses. Tunggu atau batalkan permintaan itu terlebih dahulu.",
  attachment_expired: "Screenshot sudah kedaluwarsa. Pilih ulang file sebelum melanjutkan.",
  attachment_limit: "Batas unggahan screenshot untuk episode atau akunmu sudah tercapai. Gunakan gambar yang sudah diunggah atau coba lagi nanti.",
  context_too_large: "Konteks cerita terlalu panjang. Ringkas catatan atau pilih lebih sedikit screenshot.",
  feature_disabled: "AI sedang dinonaktifkan pengelola. Kamu tetap dapat menulis dan mengelola ingatan seri.",
};
export function aiFriendlyError(code?: string, fallback?: string): string { return AI_ERRORS[code || ""] || fallback || "Permintaan belum berhasil. Periksa koneksi lalu coba lagi; drafmu tetap aman."; }
export function aiProviderReady(state?: AIState | null): boolean { return Boolean(state?.capabilities.enabled && state.capabilities.configured && state.capabilities.available !== false); }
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

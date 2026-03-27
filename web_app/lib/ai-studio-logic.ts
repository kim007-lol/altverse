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
  canvas: { fingerprint: string; revision: number; is_empty: boolean; character_names?: Record<string,string>; max_new_units?: number; anchors: { id: string; title: string; choices?: { index: number; label: string }[] }[] };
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
// Read only in submit/upload/poll handlers, never while rendering a component.
export function aiClockNow(): number { return Date.now(); }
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
  canvas_limit_reached: "Belum bisa menambah bagian karena batas adegan atau fitur paket akun. Periksa jumlah adegan dan fitur Author Free/Pro, atau poles bagian yang sudah ada.",
};
export function aiFriendlyError(code?: string, fallback?: string): string { return AI_ERRORS[code || ""] || fallback || "Permintaan belum berhasil. Periksa koneksi lalu coba lagi; drafmu tetap aman."; }
export function aiProviderReady(state?: AIState | null): boolean { return Boolean(state?.capabilities.enabled && state.capabilities.configured && state.capabilities.available !== false); }
export function aiJobFinished(job: AIJob): boolean { return ["succeeded", "failed", "cancelled"].includes(job.status); }
export function aiTargetUnchanged(before: string, current: string): boolean { return before !== "" && before === current; }
export type AIGoal = "ideas" | "continue" | "plan" | "polish";
export const AI_GOALS: AIGoal[] = ["ideas", "continue", "plan", "polish"];
export function aiGoalRequest(goal: AIGoal, brief: string, targetId?: string): {action:"chat"|"inline-assist";body:Record<string,unknown>} {
  const message=brief.trim();
  if(!message) throw new Error("Tulis ide atau arahanmu terlebih dahulu.");
  if(goal==="polish") {
    if(!targetId) throw new Error("Pilih satu slide atau adegan di editor terlebih dahulu.");
    return {action:"inline-assist",body:{target_id:targetId,instruction:message}};
  }
  return {action:"chat",body:{message,...(goal!=="ideas"?{intent:"blueprint"}:{})}};
}
export function aiQuotaForAction(state:AIState,action:string): AIQuota {
  return action==="digest"?state.quota.digest:["prepare","generate","inline","inline-assist"].includes(action)?state.quota.apply:state.quota.chat;
}
export function aiCanRequest(state:AIState,action:string): boolean {
  if(!aiProviderReady(state)||aiQuotaForAction(state,action).remaining<=0) return false;
  if(["prepare","generate"].includes(action)&&(!state.capabilities.can_generate||!state.capabilities.can_apply||state.canvas.max_new_units===0))return false;
  if(["inline","inline-assist"].includes(action)&&!state.capabilities.can_apply)return false;
  if(action==="digest"&&state.capabilities.can_digest===false)return false;
  return !state.session.active_job||aiJobFinished(state.session.active_job);
}
export interface AIProposalCard {title:string;kind:string;lines:string[];choices:string[];media:string[];readable:boolean}
const AI_PROPOSAL_KINDS:Readonly<Record<string,readonly [string,string]>>={
  scene:["Scene","Adegan"],chat:["Chat","Percakapan"],call:["Voice call","Panggilan suara"],incoming_call:["Incoming call","Panggilan masuk"],facetime:["Video call","Panggilan video"],
  ending:["Story ending","Akhir cerita"],blackout:["Screen blackout","Layar padam"],narasi:["Narration","Narasi"],narration:["Narration","Narasi"],photo:["Photo","Foto"],image:["Image","Gambar"],
  choice:["Branching choice","Pilihan bercabang"],reply_choices:["Reply choices","Pilihan balasan"],send_photo:["Send photo","Kirim foto"],tweet:["Social post","Posting sosial"],post:["Social post","Posting sosial"],post_on_x:["Post on X","Tulis post X"],
  write_note:["Write a note","Tulis catatan"],note_unlock:["Unlock locked note","Buka catatan terkunci"],open_instagram:["Instagram","Instagram"],bank:["Fictional bank log","Catatan transaksi fiksi"],youtube:["Video","Video"],shopee:["Fictional parcel","Paket fiktif"],mail:["Email","Email"],
  profile:["Profile","Profil"],story:["Story","Story"],story_notes:["Story note","Catatan Story"],live:["Live stream","Siaran langsung"],notification:["Notification","Notifikasi"],cover:["Cover","Sampul"],thread:["Thread","Thread"],
};
export function aiProposalKind(kind:string,locale:string="en"):string{return AI_PROPOSAL_KINDS[kind]?.[locale==="id"?1:0]||kind.replace(/_/g," ");}
export function aiResolveCharacterLabel(rawKey:string,names:Record<string,string>={},locale:string="en",fallback?:(key:string)=>string):string{
  const trimmed=rawKey.trim();
  if(!trimmed) return "";
  if(Object.prototype.hasOwnProperty.call(names,trimmed)) return names[trimmed];
  const lower=trimmed.toLowerCase();
  const entries=Object.entries(names);
  for(const [k,v] of entries){
    if(k.toLowerCase()===lower || v.trim().toLowerCase()===lower) return v;
  }
  if(["me","self","owner"].includes(lower)) return aiCopy("Kamu",locale);
  if(["them","companion"].includes(lower)) return aiCopy("Lawan bicara",locale);
  return fallback ? fallback(trimmed) : aiCopy("Tokoh tersimpan {n}",locale,{n:1});
}
export function aiProposalCards(content: unknown, names:Record<string,string> = {}, anchors:readonly {id:string;title:string}[] = [], locale:string="en"): AIProposalCard[] {
  const record=(value:unknown):Record<string,unknown>=>value!==null&&typeof value==="object"&&!Array.isArray(value)?value as Record<string,unknown>:{};
  const object=record(content), scenes=record(record(object.script).flow).scenes;
  const items=Array.isArray(object.panels)?object.panels:Array.isArray(object.scenes)?object.scenes:Array.isArray(scenes)?scenes:Array.isArray(content)?content:[];
  const targetNames=Object.fromEntries([...anchors,...items.map(value=>record(value))].flatMap(value=>typeof value.id==="string"&&typeof value.title==="string"&&value.title.trim()?[[value.id,value.title]]:[]));
  const targetLabel=(id:string):string=>targetNames[id]||aiCopy("Adegan lain",locale);
  const unknownSpeakers=new Map<string,number>();
  const unknownSpeaker=(key:string)=>{if(!unknownSpeakers.has(key))unknownSpeakers.set(key,unknownSpeakers.size+1);return aiCopy("Tokoh tersimpan {n}",locale,{n:unknownSpeakers.get(key)!});};
  return items.map((value,index)=>{
    const item=record(value), doc=record(item.doc_json??item.doc), source=Object.keys(doc).length?doc:item;
    const lines:string[]=[];
    const media:string[]=[];
    const addMedia=(row:Record<string,unknown>)=>{for(const key of ["media_url","image_url","audio_url","video_url","media_r2_key","image_r2_key","audio_r2_key","video_r2_key","asset_id","photo","image","imageUrl","mediaUrl","frontCameraUrl","mainMediaUrl","coHostMediaUrl","coverUrl","backgroundImage","audio","video","video_asset","audio_asset","url","photos","images"]){const value=row[key];if(typeof value==="string"&&value.trim())media.push(value);else if(Array.isArray(value))for(const entry of value)if(typeof entry==="string"&&entry.trim())media.push(entry);}};
    const textValues=(row:Record<string,unknown>,includeTitle=true):string[]=>["text","dialogue","content","transcript","caption","note_text","post_text","postText","body","subject","bio","description","transition_text","title","titleText","sceneHeader","paragraphs","pinnedText","stickerText","musicTitle","musicArtist","locationTag","repliedText","note","targetNote","replyText","pinnedComment","preview","attachmentName","replyToText","eventLabel"].filter(key=>includeTitle||key!=="title").flatMap(key=>{const value=row[key];return typeof value==="string"&&value.trim()?[value]:key==="paragraphs"&&Array.isArray(value)?value.filter((entry):entry is string=>typeof entry==="string"&&Boolean(entry.trim())):[];});
    const addText=(row:Record<string,unknown>,includeTitle=true)=>lines.push(...textValues(row,includeTitle));
    const addMessage=(value:unknown)=>{
      if(typeof value==="string"){if(value.trim())lines.push(value);return;}
      const message=record(value), texts=textValues(message);
      const mappedId=[message.senderId,message.sender_id,message.sender,message.authorId,message.speaker].find(value=>typeof value==="string"&&Object.prototype.hasOwnProperty.call(names,value));
      const reference=[message.senderId,message.sender_id,message.authorId,message.sender,message.speaker].find(value=>typeof value==="string"&&value.trim());
      const explicitName=[message.sender_name,message.speaker_name,message.senderName,message.authorName,message.author,message.name].find(value=>typeof value==="string"&&value.trim());
      // Classic stores a display label beside senderId. A lone Modern sender is
      // a reference; without optional names it must not become technical UI copy.
      const classicLabel=typeof message.senderId==="string"&&typeof message.sender==="string"&&message.sender.trim()&&message.sender!==message.senderId&&!['me','them','self','owner','companion'].includes(message.sender)?message.sender:undefined;
      const speaker=typeof mappedId==="string"?names[mappedId]:typeof explicitName==="string"?explicitName:classicLabel||(typeof reference==="string"?aiResolveCharacterLabel(reference,names,locale,unknownSpeaker):"");
      lines.push(...texts.map(text=>speaker?`${speaker}: ${text}`:text));
      addMedia(message);
    };
    addText(source,false);addMedia(source);
    for(const list of [source.messages,source.transcript,source.lines,source.drafts,source.replies,source.comments,source.posts,source.notifications,source.gridPhotos,source.highlights,source.viewers,source.notes,source.liveComments,source.inboxRows,source.emails])if(Array.isArray(list))for(const value of list)addMessage(value);
    for(const key of ["mail","post","note","call","atmosphere","quotePost","quote"]){const nested=record(source[key]);addText(nested);addMedia(nested);}
    const choices=Array.isArray(source.choices)?source.choices.flatMap(value=>{
      const choice=record(value);
      const responseLines:string[]=[];
      if(Array.isArray(choice.responses))for(const response of choice.responses){const before=lines.length;addMessage(response);responseLines.push(...lines.splice(before));}
      return typeof choice.text==="string"?[choice.text+(typeof choice.to==="string"?` → ${targetLabel(choice.to)}`:"")+(responseLines.length?`\n${responseLines.join("\n")}`:"")]:[];
    }):[];
    for(const key of ["next","ending","ending_id"])if(typeof source[key]==="string"&&source[key])choices.push(`→ ${targetLabel(source[key])}`);
    const kind=String(item.type||item.mode||item.skin||"scene");
    return {title:typeof item.title==="string"&&item.title.trim()?item.title:typeof source.title==="string"&&source.title.trim()?source.title:`${index+1}`,kind,lines,choices,media,readable:Boolean(lines.length||choices.length||media.length)};
  });
}

// AI-owned bilingual copy stays pure so the same validation and view helpers can
// be exercised without loading account, networking, or global dictionary state.
export const AI_COPY: Readonly<Record<string,string>> = {
  "Rencana disetujui. Buat draf untuk ditinjau.":"Plan approved. Create a draft to review next.",
  "Rencana tersimpan; belum disetujui.":"Plan saved; it is not approved yet.",
  "Naikkan bagian {n}":"Move part {n} up", "Turunkan bagian {n}":"Move part {n} down", "Hapus bagian {n}":"Remove part {n}",
  "Memeriksa permintaan sebelumnya...":"Checking the previous request...", "Mengunggah screenshot pilihanmu...":"Uploading your selected screenshots...",
  "Pilihan / sambungan":"Choice / connection", "Permintaan AI dibatalkan.":"AI request cancelled.",
  "Tokoh tersimpan {n}":"Saved character {n}", "Adegan lain":"Another scene", "Lawan bicara":"Companion",
  "AI Story Partner":"AI Story Partner",
  "Teman AI":"AI Story Partner", "Teman diskusi AI":"AI Story Partner", "Ringkasan & ingatan AI":"AI recap & memory",
  "Ingatan seri":"Series memory", "Premis cerita":"Story premise", "Nada dan gaya bahasa":"Tone and writing style",
  "Aturan dunia cerita":"Story world rules", "Catatan paten author":"Author's fixed notes",
  "Sifat dan gaya bicara karakter":"Character traits and speaking styles", "Konflik atau misteri yang belum selesai":"Unresolved conflicts or mysteries",
  "Catatan paten tetap milikmu. Usulan AI tidak mengubahnya tanpa persetujuanmu.":"Your fixed notes remain yours. AI suggestions need your approval to change them.",
  "Setiap bagian maksimal 4.000 karakter; total":"Each section allows up to 4,000 characters; total",
  "/ 12.000 karakter.":"/ 12,000 characters.", "/ 4.000 karakter":"/ 4,000 characters", "/ 1.600 karakter":"/ 1,600 characters", "/ 2.400 karakter":"/ 2,400 characters",
  "karakter":"characters", "Menyimpan...":"Saving...", "Simpan ingatan seri":"Save series memory", "Ingatan seri tersimpan.":"Series memory saved.",
  "Jejak episode":"Episode history", "Episode":"Episode", "Episode ini":"This episode", "Ringkasan belum dibuat.":"No recap yet.",
  "Sumber berubah, perlu diperiksa":"Source changed; review needed", "Dikonfirmasi author":"Confirmed by author", "Belum dikonfirmasi":"Not yet confirmed",
  "Teks dari studio":"Studio text", "Pembacaan gambar":"Image reading", "Ringkasan tautan eksternal":"External-link recap", "Ringkasan author":"Author's recap", "Ringkasan episode":"Episode recap",
  "Pembacaan sebagian gambar. Periksa bagian yang belum tercakup sebelum mengonfirmasi.":"Only some images were read. Check the missing parts before confirming.",
  "Konteks masih terbatas. Lengkapi ringkasan dan adegan penutup dengan informasi yang kamu ketahui.":"Context is limited. Add what you know to the recap and closing scene.",
  "Belum ada ringkasan episode. Catatanmu di atas sudah dapat digunakan.":"No episode recaps yet. Your notes above can already be used.",
  "Tutup":"Close", "Tutup AI":"Close AI", "Coba lagi":"Try again", "Memuat ingatan seri...":"Loading series memory...", "Memuat seri":"Loading series",
  "Bagian asisten AI":"AI assistant sections", "Diskusi":"Discussion", "Blueprint":"Episode plan", "Rencana episode":"Episode plan", "Ringkasan":"Recap",
  "Saat kamu meminta bantuan, konteks cerita dan screenshot yang dipilih dikirim ke penyedia AI yang diatur pengelola. Periksa hasilnya sebelum menerapkan. AI tidak menerbitkan episode.":"When you request help, story context and selected screenshots are sent to the configured AI provider. Review the result before applying it. AI never publishes an episode.",
  "Memuat konteks seri...":"Loading story context...", "Sisa hari ini: diskusi":"Remaining today: discussion", ", usulan kanvas":", draft proposals", ", pembacaan":", source reading", ". Reset":". Resets",
  "Cakupan konteks AI":"AI context coverage", "Periksa cakupan konteks AI":"Check AI context coverage", "Lanjutkan menunggu permintaan aktif":"Resume waiting for the active request",
  "Sambungan cerita":"Story continuity", "Ceritakan ide episode ini. Kamu yang menentukan arah ceritanya.":"Share your idea for this episode. You decide where the story goes.",
  "Ringkasan episode sumber":"Source episode recap", "Lengkapi konteks episode sebelumnya":"Complete the previous episode's context", "Pelajari atau koreksi ringkasan":"Read or correct a recap",
  "Episode sumber":"Source episode", "Pilih episode":"Choose an episode", " (episode ini)":" (this episode)", "Tempel naskah / ringkasan":"Paste script / recap", "Jawab 3 pemandu":"Answer 3 guiding questions", "Screenshot / pindai gambar":"Screenshots / scan images",
  "Pilih hingga 5 screenshot akhir (maksimal 5 MB per gambar). Untuk episode foto yang sudah diunggah, kamu dapat memindai langsung tanpa memilih file. Pembacaan sebagian gambar akan ditandai agar bisa diperiksa.":"Choose up to 5 closing screenshots (up to 5 MB each). Uploaded photo episodes can be scanned without choosing files. Partial image reading will be marked for review.",
  "Screenshot konteks AI":"AI context screenshots", "Pilih maksimal 5 gambar PNG, JPG, atau WebP, masing-masing hingga 5 MB.":"Choose up to 5 PNG, JPG, or WebP images, up to 5 MB each.", "Pelajari gambar / sumber episode":"Read images / episode source",
  "Hasil pembacaan perlu kamu konfirmasi. Screenshot tidak ditambahkan sebagai halaman publik.":"Confirm the reading result yourself. Screenshots are not added as public pages.",
  "Siapa tokoh dan hubungannya?":"Who are the characters and how are they connected?", "Apa konflik utama episode lalu?":"What was the previous episode's main conflict?", "Gabungan jawaban menjadi ringkasan maksimal 1.600 karakter.":"Your answers form a recap of up to 1,600 characters.",
  "Ringkasan / naskah episode":"Episode recap / script", "Berhenti pada adegan atau kalimat apa?":"Which scene or line did it end on?", "Cakupan pembacaan sumber":"Source reading coverage", "Periksa hasil pembacaan":"Review the reading result",
  "dari":"of", "gambar diperiksa":"images examined", " dari screenshot pilihanmu":" from your selected screenshots", " dari episode sumber":" from the source episode", "Halaman yang diperiksa:":"Pages examined:", "Nama terdeteksi:":"Names detected:",
  ". Nama ini masih usulan; periksa lalu tambahkan melalui Cast bila benar.":". These names are suggestions; check them and add them through Cast if correct.",
  "Lengkapi bagian yang belum tercakup sebelum mengonfirmasi ringkasan.":"Fill in any missing parts before confirming the recap.", "Konfirmasi ringkasan ini":"Confirm this recap",
  "Episode tautan eksternal tetap memakai sumber aslinya. Simpan ringkasannya di sini, lalu buat episode Native Modern Studio untuk melanjutkan dengan AI.":"External-link episodes keep their original source. Save a recap here, then create a Native Modern Studio episode to continue with AI.",
  "Halaman foto yang sudah diunggah tetap tersimpan. Konfirmasikan ringkasannya di sini, lalu buka Studio Classic untuk menyusun kelanjutannya.":"Your uploaded photo pages stay saved. Confirm their recap here, then open Classic Studio to write what happens next.",
  "Kelola episode lanjutan":"Manage follow-up episodes", "Lanjutkan di Studio Classic":"Continue in Classic Studio", "Percakapan AI":"AI conversation", "Kamu":"You",
  "Ide atau arahanmu":"Your idea or instructions", "Kirim ide":"Send idea", "Cari ide":"Find ideas", "Lanjutkan cerita":"Continue the story", "Rencanakan episode":"Plan an episode", "Poles slide ini":"Polish this slide", "Poles adegan ini":"Polish this scene",
  "Beri tiga ide konflik untuk cerita ini.":"Suggest three conflicts for this story.", "Bantu buat pembuka yang membuat penasaran.":"Help me write an intriguing opening.", "Lanjutkan dari akhir terakhir tanpa mengubah fakta cerita.":"Continue from the last ending without changing established facts.", "Susun kelanjutan dengan konflik yang makin kuat.":"Plan a continuation that builds the conflict.",
  "Susun episode pendek dengan pembuka, konflik, dan penutup.":"Plan a short episode with an opening, conflict, and ending.", "Bantu susun alur dari ide yang sudah dibahas.":"Help plan the story from the ideas we discussed.", "Rapikan ejaan dan buat dialog lebih alami tanpa mengubah makna.":"Fix spelling and make the dialogue sound natural without changing its meaning.", "Buat teks lebih ringkas tanpa mengubah struktur atau pembicara.":"Make the text more concise without changing its structure or speakers.",
  "Tujuan bantuan AI":"AI help goal", "Mau dibantu apa?":"What would you like help with?", "Pilih tujuan, tulis arahan, lalu kirim saat siap. Draf hanya berubah setelah kamu meninjau dan menerapkan usulan.":"Choose a goal, write your instructions, then send when ready. Your draft changes only after you review and apply a proposal.", "Konteks cerita":"Story context", "Lengkapi konteks sebelum melanjutkan":"Complete the context before continuing",
  "Pertanyaan AI":"AI questions", "Satu detail yang membantu":"One helpful detail", "Jawab pertanyaan ini":"Answer this question", "Contoh arahan":"Starter prompts", "Target: {target}. Polesan mencakup seluruh slide atau adegan terpilih, termasuk dialognya.":"Target: {target}. Polishing covers the entire selected slide or scene, including its dialogue.", "Pilih satu slide atau adegan di editor terlebih dahulu.":"Select a slide or scene in the editor first.",
  "Tulis arah cerita, suasana, atau perubahan yang kamu inginkan.":"Describe the story direction, mood, or change you want.", "Susun kelanjutan":"Plan the continuation", "Susun rencana episode":"Create episode plan", "Siapkan polesan":"Prepare polish", "Sisa permintaan ini":"Remaining for this action",
  "Judul rencana episode":"Episode plan title", "Ringkasan alur":"Story outline", "Maksimal":"Maximum", "Maksimal 1.600 karakter":"Up to 1,600 characters", "Bagian":"Part", "Judul bagian":"Part title", "Apa yang terjadi?":"What happens?", "Jenis:":"Type:", "· Karakter:":"· Characters:", "Belum dipilih":"Not selected", "Bagian baru":"New part", "Tambah bagian":"Add part", "Simpan rencana":"Save plan", "Setujui rencana":"Approve plan",
  "Rencana sudah disetujui.":"The plan is approved.", "Perubahan rencana memerlukan persetujuan ulang.":"Changes to the plan need approval again.", "Cara menerapkan":"How to apply", "Tambahkan ke draf":"Append to draft", "Isi draf kosong":"Fill empty draft", "Sambungkan setelah adegan":"Connect after scene", "Pilih sambungan":"Choose a connection", "Pilihan cabang":"Branch choice", "Pilih cabang":"Choose a branch", "Pilih adegan sambungan":"Choose a connecting scene", " dan cabang yang akan dilanjutkan":" and the branch to continue", "sebelum menyiapkan usulan.":"before preparing a proposal.",
  "Buat draf untuk ditinjau":"Create draft for review", "Mulai dari Diskusi, lalu pilih Rencanakan episode. Kamu dapat mengedit urutan dan isi sebelum menyetujuinya.":"Start in Discussion and choose Plan an episode. You can edit the order and content before approving it.", "Tinjau usulan AI":"Review AI proposal", "Tinjau sebelum menerapkan":"Review before applying", "Polesan ini mengganti seluruh slide atau adegan terpilih. Urutan bagian lainnya tetap sama.":"This polish replaces the whole selected slide or scene. The order of the other parts stays the same.", "Tampilkan {count} baris lainnya":"Show {count} more lines", "Media":"Media", "Pilihan":"Choice",
  "Pratinjau usulan belum dapat dibaca lengkap. Susun ulang usulan sebelum menerapkan.":"The full proposal preview cannot be read yet. Generate a new proposal before applying it.", "Menerapkan usulan belum mengubah slide pembaca. Pada episode yang sudah terbit, Simpan & Render akan langsung memperbarui slide tersebut.":"Applying this proposal does not update reader slides yet. For a published episode, Save & Render will update those slides immediately.", "Draf terbit tidak berubah.":"The published version does not change.", "Server akan memeriksa versi draf dan ingatan sekali lagi.":"Draft and memory versions are checked again before applying.", "Saya sudah memeriksa usulan dan sambungannya.":"I have reviewed the proposal and its connections.", "Terapkan usulan ke draf":"Apply proposal to draft", "Revisi rencana / target":"Revise plan / target", "Batalkan perubahan AI terakhir":"Undo last AI change",
  "Permintaan berada dalam antrean...":"Your request is queued...", "AI sedang menyiapkan hasil...":"AI is preparing the result...", "Menyimpan dan memeriksa versi draf...":"Saving and checking the draft version...", "Mengirim permintaan...":"Sending request...", "Batalkan permintaan":"Cancel request", "Waktu menunggu: {seconds} detik. Kamu tidak perlu mengirim ulang.":"Waiting: {seconds} seconds. You do not need to send this again.", "Waktu menunggu: {seconds} detik (biasanya 15-60 detik). Kamu tidak perlu mengirim ulang.":"Waiting: {seconds} seconds (usually 15-60s). You do not need to send this again.", "Periksa permintaan sebelumnya":"Check previous request", "Mulai permintaan baru":"Start a new request", "Muat ulang AI":"Reload AI", "Lihat paket Author Pro":"View Author Pro plans",
  "Kamu dapat menulis arahan baru. AI baru berjalan setelah kamu mengirimkannya.":"You can write new instructions. AI only runs after you send them.", "Hasil permintaan sebelumnya sudah dipulihkan. Periksa hasilnya sebelum melanjutkan.":"Your previous result has been recovered. Review it before continuing.", "Permintaan sebelumnya sudah dibatalkan.":"The previous request was cancelled.", "Permintaan sebelumnya masih diproses. Lanjutkan menunggu untuk melihat hasilnya.":"Your previous request is still processing. Resume waiting to see its result.",
  "Permintaan sebelumnya belum ditemukan. Periksa lagi terlebih dahulu. Jika kamu yakin belum terkirim, pilih Mulai permintaan baru; tindakan itu belum mengirim permintaan AI.":"The previous request has not been found. Check again first. If you are sure it was not sent, choose Start a new request; this does not send an AI request yet.", "Status permintaan sebelumnya belum dapat diperiksa. Periksa kembali agar permintaan dan kuota tidak terhitung dua kali.":"The previous request's status cannot be checked yet. Check again to avoid duplicate requests and quota use.", "Periksa permintaan sebelumnya dahulu agar kuota tidak terpakai dua kali.":"Check the previous request first to avoid using quota twice.", "Arahan terlalu panjang. Ringkas sebelum mengirim.":"Your instructions are too long. Shorten them before sending.", "Tulis ide atau arahanmu terlebih dahulu.":"Write your idea or instructions first.", "Bantuan ini belum tersedia. Periksa konteks dan permintaan aktif terlebih dahulu.":"This help is not available yet. Check the context and any active request first.", "Simpan perubahan blueprint terlebih dahulu agar arahanmu tidak hilang.":"Save your plan changes first so your instructions are not lost.",
  "Draf belum tersimpan. Selesaikan simpan atau pemulihan draf sebelum memakai AI.":"The draft is not saved yet. Finish saving or recovering it before using AI.", "Blueprint disetujui. Buat draf untuk ditinjau untuk diperiksa.":"Plan approved. Create a draft to review next.", "Blueprint tersimpan; belum disetujui.":"Plan saved; it is not approved yet.", "Usulan siap diperiksa. Draf belum diubah.":"The proposal is ready to review. Your draft has not changed.",
  "Draf di editor berubah. Simpan lalu susun ulang usulan agar tulisan terbaru tetap aman.":"The editor draft changed. Save it, then generate a new proposal to protect your latest writing.", "Draf server tersimpan, tetapi editor memiliki perubahan lokal. Pulihkan draf melalui pilihan konflik sebelum melanjutkan.":"The draft is saved, but the editor has local changes. Resolve the draft conflict before continuing.", "Usulan diterapkan ke draf. Tekan Simpan & Render sebelum menerbitkan slide baru. Pembatalan AI tersedia sebelum draf diubah atau dirender ulang.":"Proposal applied to the draft. Use Save & Render before publishing new slides. AI undo is available until the draft is edited or rendered again.", "Usulan diterapkan ke draf. Uji baca sebelum menerbitkan.":"Proposal applied to the draft. Test the reading experience before publishing.", "Draf sudah diedit. Pembatalan AI hanya tersedia selama draf hasil AI belum berubah.":"The draft has been edited. AI undo is only available while the AI draft is unchanged.", "Perubahan AI dibatalkan di akun. Periksa draf lokal sebelum memuat ulang editor.":"AI changes were undone in your account. Check your local draft before reloading the editor.", "Perubahan AI dibatalkan di draf. Episode terbit tidak berubah.":"AI changes were undone in the draft. The published episode is unchanged.",
  "Isi ringkasan, tokoh, konflik, dan adegan penutup sesuai cara yang kamu pilih agar konteksnya jelas.":"Complete the recap, characters, conflict, and closing scene for your selected method so the context is clear.", "Ringkasan dikonfirmasi dan disimpan dalam ingatan seri.":"Recap confirmed and saved in series memory.", "Periksa ringkasan hasil pembacaan, lalu konfirmasikan. Karakter yang terdeteksi adalah usulan; tambahkan melalui Cast bila sudah benar.":"Review the recap, then confirm it. Detected characters are suggestions; add them through Cast when verified.", "Permintaan dibatalkan.":"Request cancelled.", "Permintaan sudah selesai. Muat ulang AI untuk melihat hasil terbarunya.":"The request has finished. Reload AI to see the latest result.",
  "Lengkapi dan setujui ringkasan episode sebelumnya agar kelanjutannya tetap sesuai cerita.":"Complete and approve the previous episode's recap so the continuation stays consistent.", "Isi episode sumber berubah. Periksa ulang ringkasannya sebelum melanjutkan.":"The source episode changed. Review its recap before continuing.", "Draf atau ingatan seri berubah di perangkat lain. Muat ulang AI, lalu periksa usulannya lagi.":"The draft or series memory changed on another device. Reload AI, then review the proposal again.", "Kuota AI hari ini sudah habis. Kamu tetap dapat menulis dan mengedit ingatan sendiri.":"Today's AI quota is used up. You can still write and edit memory yourself.", "Layanan AI belum diaktifkan pengelola. Ingatan dan ringkasan manual tetap dapat digunakan.":"AI has not been enabled yet. Manual memory and recaps are still available.", "Layanan AI sedang sibuk atau menunggu batas pemakaian pulih. Coba lagi nanti; tulisanmu tetap aman.":"AI is busy or waiting for usage limits to reset. Try again later; your writing is safe.", "Episode atau proses AI tidak ditemukan. Kembali ke seri milikmu lalu buka ulang Studio.":"The episode or AI request was not found. Return to your series and reopen Studio.", "Kamu tidak memiliki akses ke bantuan AI untuk episode ini.":"You do not have access to AI help for this episode.", "Sesimu sudah berakhir. Masuk lagi untuk melanjutkan.":"Your session has expired. Sign in again to continue.", "AI belum selesai merespons. Tulisanmu tetap aman; periksa status atau coba lagi nanti.":"AI has not finished responding. Your writing is safe; check the status or try again later.", "AI belum dapat membantu permintaan ini. Ubah penjelasanmu lalu coba lagi.":"AI cannot help with this request yet. Rephrase your instructions and try again.", "Jawaban AI terhenti sebelum selesai. Drafmu belum diubah. Coba minta perubahan yang lebih singkat.":"The AI response stopped early. Your draft has not changed. Try asking for a smaller change.", "Usulan AI belum memenuhi format studio. Drafmu belum diubah; coba susun ulang permintaan.":"The AI proposal does not meet the Studio format yet. Your draft has not changed; try rephrasing your request.", "Masih ada permintaan AI yang diproses. Tunggu atau batalkan permintaan itu terlebih dahulu.":"An AI request is still processing. Wait for it or cancel it first.", "Screenshot sudah kedaluwarsa. Pilih ulang file sebelum melanjutkan.":"The screenshots have expired. Select the files again before continuing.", "Batas unggahan screenshot untuk episode atau akunmu sudah tercapai. Gunakan gambar yang sudah diunggah atau coba lagi nanti.":"The screenshot upload limit for this episode or account has been reached. Use previously uploaded images or try again later.", "Konteks cerita terlalu panjang. Ringkas catatan atau pilih lebih sedikit screenshot.":"The story context is too long. Shorten the notes or choose fewer screenshots.", "AI sedang dinonaktifkan pengelola. Kamu tetap dapat menulis dan mengelola ingatan seri.":"AI is currently disabled. You can still write and manage series memory.", "Belum bisa menambah bagian karena batas adegan atau fitur paket akun. Periksa jumlah adegan dan fitur Author Free/Pro, atau poles bagian yang sudah ada.":"More parts cannot be added because of scene or plan limits. Check your scene count and Author Free/Pro features, or polish an existing part.", "Permintaan belum berhasil. Periksa koneksi lalu coba lagi; drafmu tetap aman.":"The request was not successful. Check your connection and try again; your draft is safe.",
  "Beri judul blueprint terlebih dahulu.":"Give your episode plan a title first.", "Judul blueprint maksimal 120 karakter. Ringkas judulnya sebelum menyimpan.":"Episode plan titles allow up to 120 characters. Shorten the title before saving.", "Ringkasan alur maksimal 1.600 karakter. Ringkas bagian yang berulang.":"The outline allows up to 1,600 characters. Remove repeated details.", "Blueprint memerlukan 1 sampai 12 bagian.":"An episode plan needs 1 to 12 parts.", "Lengkapi judul dan isi setiap bagian sebelum menyetujui blueprint.":"Complete the title and content of each part before approving the plan.", "Judul setiap bagian maksimal 120 karakter.":"Each part title allows up to 120 characters.", "Isi setiap bagian maksimal 1.600 karakter. Ringkas sebelum menyimpan blueprint.":"Each part allows up to 1,600 characters. Shorten it before saving the plan.", "Setiap bagian dapat memakai maksimal 40 karakter cerita.":"Each part can use up to 40 story characters.", "Setiap bagian ingatan maksimal 4.000 karakter. Ringkas catatan sebelum menyimpan.":"Each memory section allows up to 4,000 characters. Shorten your notes before saving.", "Total ingatan seri maksimal 12.000 karakter. Ringkas catatan tanpa menghapus fakta penting.":"Series memory allows up to 12,000 characters in total. Shorten notes while keeping key facts.", "Ringkasan maksimal 1.600 karakter. Ringkas inti cerita sebelum mengonfirmasi.":"Recaps allow up to 1,600 characters. Summarize the key events before confirming.", "Adegan penutup maksimal 2.400 karakter. Pilih bagian akhir yang paling penting.":"Closing scenes allow up to 2,400 characters. Keep the most relevant ending details.",
};
const AI_COPY_REVERSE=Object.fromEntries(Object.entries(AI_COPY).reverse().map(([id,en])=>[en,id]));
export function aiCopy(text:string,locale:string="en",values:Record<string,string|number>={}):string {
  const key=AI_COPY_REVERSE[text]||text;
  const template=locale==="id"?key.replace(/\bblueprint\b/gi,value=>value[0]==="B"?"Rencana episode":"rencana episode"):AI_COPY[key]||text;
  return template.replace(/\{(\w+)\}/g,(match,key:string)=>Object.prototype.hasOwnProperty.call(values,key)?String(values[key]):match);
}

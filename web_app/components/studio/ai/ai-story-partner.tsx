"use client";
import React, { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { Sparkles, ArrowUp, ArrowDown, Trash2, X } from "lucide-react";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";
import { cn } from "@/lib/cn";
import { AI_INPUT_LIMITS, aiBibleError, aiBlueprintError, aiCharacterCount, aiRecapError, aiFriendlyError, aiGuards, aiJobFinished, aiProposalCards, aiProviderReady, aiRequestId, aiStateMatches, editAIBeat, emptyAIBible, moveAIBeat, readAIPending, writeAIPending, type AIBible, type AIBlueprint, type AIJob, type AIMemory, type AIPendingJob, type AIState } from "@/lib/ai-studio-logic";
import { AIStudioError, applyAIProposal, cancelAIJob, getAIJob, getAIJobByRequest, getAIMemory, getAIState, saveAIBlueprint, saveAIMemory, saveAIRecap, startAIJob, undoAIProposal, uploadAIAttachment, waitForAIJob } from "@/lib/ai-studio-client";

const bibleLabels: Record<keyof AIBible, string> = { premise: "Premis cerita", tone: "Nada dan gaya bahasa", world_rules: "Aturan dunia cerita", pinned_notes: "Catatan paten author", character_notes: "Sifat dan gaya bicara karakter", open_threads: "Konflik atau misteri yang belum selesai" };
const messageOf = (error: unknown) => error instanceof AIStudioError ? error.message : aiFriendlyError();
const sourceLabels:Record<string,string>={studio_native:"Teks dari studio",classic_image_vision:"Pembacaan gambar",external_link_digest:"Ringkasan tautan eksternal",author_manual_recap:"Ringkasan author"};
const qualityLabels:Record<string,string>={partial:"Pembacaan sebagian gambar. Periksa bagian yang belum tercakup sebelum mengonfirmasi.",sparse:"Konteks masih terbatas. Lengkapi ringkasan dan adegan penutup dengan informasi yang kamu ketahui."};
const pendingStorage=()=>{try{return typeof window!=="undefined"?window.localStorage:undefined;}catch{return undefined;}};

function MemoryEditor({ seriesId, initial, disabled = false, onSaved }: {seriesId: number; initial: AIMemory; disabled?: boolean; onSaved?: () => void | Promise<void>}) {
  const [bible, setBible] = useState(() => emptyAIBible(initial.story_bible));
  const [busy, setBusy] = useState(false), [message, setMessage] = useState("");
  const action = useRef(false), alive = useRef(true);
  useEffect(() => { alive.current = true; return () => { alive.current = false; }; }, []);
  const save = async () => {
    if (action.current || disabled) return;
    const validation = aiBibleError(bible); if (validation) { setMessage(validation); return; }
    action.current = true; setBusy(true); setMessage("");
    try { await saveAIMemory(seriesId, initial.revision, bible); if (alive.current) { if (!onSaved) setMessage("Ingatan seri tersimpan."); await onSaved?.(); } }
    catch (error) { if (alive.current) setMessage(messageOf(error)); }
    finally { action.current = false; if (alive.current) setBusy(false); }
  };
  return <section className="space-y-4" aria-label="Ingatan seri">
    <p className="text-pretty text-xs">Catatan paten tetap milikmu. Usulan AI tidak mengubahnya tanpa persetujuanmu.</p>
    <p className="text-xs tabular-nums">Setiap bagian maksimal 4.000 karakter; total {Object.values(bible).reduce((total,value)=>total+aiCharacterCount(value),0).toLocaleString("id-ID")} / 12.000 karakter.</p>
    {Object.entries(bibleLabels).map(([key, label]) => <label key={key} className="block space-y-1 text-xs font-semibold">{label}<textarea aria-label={label} className="pop-input w-full" rows={key === "pinned_notes" ? 4 : 2} disabled={busy || disabled} value={bible[key as keyof AIBible]} onChange={event => setBible(value => ({...value, [key]: event.target.value}))} /><span className="font-normal tabular-nums">{aiCharacterCount(bible[key as keyof AIBible]).toLocaleString("id-ID")} / 4.000 karakter</span></label>)}
    <button type="button" disabled={busy || disabled} className="pop-btn-primary min-h-10 px-4 py-2 text-sm" onClick={() => void save()}>{busy ? "Menyimpan..." : "Simpan ingatan seri"}</button>
    {message && <p role="status" className="text-pretty text-xs">{message}</p>}
    <h3 className="text-balance text-sm font-bold">Jejak episode</h3>
    {initial.episodes.length ? initial.episodes.map(entry => <article key={entry.episode_id} className="space-y-1 rounded-xl border p-3 text-xs">
      <strong>Episode {entry.episode_number}: {entry.title}</strong><p className="text-pretty whitespace-pre-wrap">{entry.summary || "Ringkasan belum dibuat."}</p>
      <p>{entry.stale ? "Sumber berubah, perlu diperiksa" : entry.confirmed ? "Dikonfirmasi author" : "Belum dikonfirmasi"} · {sourceLabels[entry.source_kind]||"Ringkasan episode"}</p>
      {qualityLabels[entry.quality]&&<p className="text-pretty">{qualityLabels[entry.quality]}</p>}
    </article>) : <p className="text-xs">Belum ada ringkasan episode. Catatanmu di atas sudah dapat digunakan.</p>}
  </section>;
}

export function AIStoryMemoryButton({seriesId}: {seriesId: number}) {
  const tokens = useThemeStore(s => s.tokens), {user, isInitialized} = useAuthStore();
  const [open,setOpen]=useState(false), [memory,setMemory]=useState<AIMemory|null>(null), [error,setError]=useState(""), [notice,setNotice]=useState("");
  const generation=useRef(0),memoryOwner=useRef("");
  const owner=`${user?.id||0}:${seriesId}`,currentOwner=useRef(owner);currentOwner.current=owner;
  const load=async()=>{const version=++generation.current;setError("");try {const response=await getAIMemory(seriesId);if(version===generation.current&&currentOwner.current===owner){memoryOwner.current=owner;setMemory("memory" in response ? response.memory : response);}}catch(error){if(version===generation.current&&currentOwner.current===owner)setError(messageOf(error));}};
  useEffect(()=>{currentOwner.current=owner;generation.current++;setMemory(null);setOpen(false);setNotice("");return()=>{generation.current++;if(currentOwner.current===owner)currentOwner.current="";};},[owner]);
  return <><button type="button" className="pop-btn-outline min-h-10 px-3 py-2 text-xs" disabled={!seriesId || !user || !isInitialized} onClick={()=>{setOpen(true);setNotice("");void load();}}>Ingatan seri</button>
    {open && <dialog ref={node=>{if(node&&!node.open)node.showModal();}} aria-label="Ingatan seri" onCancel={()=>setOpen(false)} className="m-auto max-h-[calc(100dvh-2rem)] w-[calc(100%-2rem)] max-w-xl overflow-y-auto rounded-2xl border p-5 shadow-xl backdrop:bg-black/60" style={{backgroundColor:tokens.surface,color:tokens.textPrimary,borderColor:tokens.border}}>
      <div className="mb-4 flex items-center justify-between gap-3"><h2 className="text-balance text-lg font-bold">Ingatan seri</h2><button type="button" className="min-h-10 px-3 text-sm" onClick={()=>setOpen(false)}>Tutup</button></div>
      {error ? <div role="alert" className="space-y-3"><p className="text-sm">{error}</p><button type="button" className="pop-btn-outline min-h-10 px-3" onClick={()=>void load()}>Coba lagi</button></div> : memory&&memoryOwner.current===owner ? <MemoryEditor key={`${seriesId}:${memory.revision}`} seriesId={seriesId} initial={memory} onSaved={()=>{setNotice("Ingatan seri tersimpan.");return load();}} /> : <p role="status">Memuat ingatan seri...</p>}
      {notice&&<p role="status" className="mt-3 text-pretty text-xs">{notice}</p>}
    </dialog>}
  </>;
}

type PartnerProps = {episodeId: number; seriesId: number; mode: "classic" | "modern" | "photo" | "external"; beforeAI?: () => Promise<boolean>; adoptAfterAI?: () => Promise<boolean>; hasLocalChanges?: () => boolean; target?: {id: string; label: string}; disabled?: boolean};
export function AIStoryPartner({episodeId,seriesId,mode,beforeAI,adoptAfterAI,hasLocalChanges,target,disabled=false}: PartnerProps) {
  const tokens=useThemeStore(s=>s.tokens), {user,isInitialized}=useAuthStore();
  const [open,setOpen]=useState(false), [tab,setTab]=useState("discussion"), [loadedState,setState]=useState<AIState|null>(null);
  const [loading,setLoading]=useState(false), [busy,setBusy]=useState(false), [error,setError]=useState(""), [notice,setNotice]=useState("");
  const [message,setMessage]=useState(""), [chips,setChips]=useState<string[]>([]), [job,setJob]=useState<AIJob|null>(null);
  const [blueprint,setBlueprint]=useState<AIBlueprint|null>(null), [insertMode,setInsertMode]=useState("append"), [anchor,setAnchor]=useState(""), [choice,setChoice]=useState("");
  const [sourceId,setSourceId]=useState(0), [recap,setRecap]=useState(""), [tail,setTail]=useState(""), [sourceHash,setSourceHash]=useState(""), [recapQuality,setRecapQuality]=useState("manual");
  const [recapMethod,setRecapMethod]=useState("text"), [who,setWho]=useState(""), [conflict,setConflict]=useState(""), [files,setFiles]=useState<File[]>([]);
  const [review,setReview]=useState(false);
  const [pendingRequest,setPendingRequest]=useState<AIPendingJob|null>(null), [pendingMissing,setPendingMissing]=useState(false);
  const generation=useRef(0), working=useRef(false), poll=useRef<AbortController|null>(null), intent=useRef<{key:string;body:Record<string,unknown>}|null>(null);
  const pending=useRef<AIPendingJob|null>(null);
  const writeRequests=useRef(new Map<string,string>());
  const privateFiles=useRef(new Map<File,{requestId:string;id?:string;expiresAt?:number}>());
  const writeId=(key:string)=>{const existing=writeRequests.current.get(key);if(existing)return existing;const id=aiRequestId();writeRequests.current.set(key,id);return id;};
  const identity=`${user?.id||0}:${seriesId}:${episodeId}:${mode}`, currentIdentity=useRef(identity);currentIdentity.current=identity;
  const stateOwner=useRef("");
  const state=stateOwner.current===identity?loadedState:null;
  const rememberPending=(value:AIPendingJob|null)=>{pending.current=value;setPendingRequest(value);setPendingMissing(false);writeAIPending(identity,value,pendingStorage());};
  const external=mode==="external", sourceOnly=external||mode==="photo", providerReady=aiProviderReady(state), readonly=busy||loading;
  useEffect(()=>{currentIdentity.current=identity;stateOwner.current="";generation.current++;poll.current?.abort();working.current=false;pending.current=null;setPendingRequest(null);setPendingMissing(false);setOpen(false);setState(null);setError("");setNotice("");setBusy(false);setLoading(false);setMessage("");setChips([]);setFiles([]);setJob(null);setBlueprint(null);setReview(false);setTab("discussion");setInsertMode("append");setAnchor("");setChoice("");setSourceId(0);setSourceHash("");setRecap("");setTail("");setWho("");setConflict("");setRecapMethod("text");setRecapQuality("manual");intent.current=null;writeRequests.current.clear();privateFiles.current.clear();return()=>{generation.current++;poll.current?.abort();if(currentIdentity.current===identity)currentIdentity.current="";};},[identity]);
  const install=(next:AIState,preserveBlueprintEdits=false)=>{if(currentIdentity.current!==identity)throw new DOMException("Aborted","AbortError");if(!aiStateMatches(next,episodeId,seriesId))throw new AIStudioError("revision_conflict");stateOwner.current=identity;setState(next);if(!preserveBlueprintEdits||!blueprint||JSON.stringify(blueprint)===JSON.stringify(state?.session.blueprint))setBlueprint(next.session.blueprint);const proposal=next.session.proposal;const target=proposal&&typeof proposal.insert_mode==="string"?proposal:proposal?.target;if(target){setInsertMode(target.insert_mode||"");setAnchor(target.anchor_scene_id||"");setChoice(target.anchor_choice_index===undefined?"":String(target.anchor_choice_index));}else{setInsertMode(next.canvas.is_empty?"replace_empty":"append");if(!anchor)setAnchor(next.canvas.anchors[0]?.id||"");}if(next.session.active_job)setJob(next.session.active_job);return next;};
  const refresh=async()=>{const version=++generation.current;setLoading(true);setError("");try{const next=await getAIState(episodeId);if(version===generation.current&&currentIdentity.current===identity){install(next,true);const currentSource=next.context.current_source;const id=(external||mode==="photo"||currentSource?.needs_recap)?episodeId:next.context.previous_episode_id||currentSource?.episode_id||0;setSourceId(id);const entry=id===episodeId?currentSource||next.memory.episodes.find(x=>x.episode_id===id):next.memory.episodes.find(x=>x.episode_id===id);setSourceHash(entry?.source_hash||(id===episodeId?next.canvas.fingerprint:""));setRecap(entry?.summary||"");setTail(entry?.tail_text||"");await recoverPending();}}catch(error){if(version===generation.current)setError(messageOf(error));}finally{if(version===generation.current)setLoading(false);}};
  const readyState=async()=>{if(beforeAI&&!(await beforeAI()))throw new AIStudioError("", "Draf belum tersimpan. Selesaikan simpan atau pemulihan draf sebelum memakai AI.");if(currentIdentity.current!==identity)throw new DOMException("Aborted","AbortError");return install(await getAIState(episodeId));};
  const acceptJob=async(finished:AIJob,action:string,owner:string)=>{
    if(currentIdentity.current!==owner)return;
    const result=finished.result||{};
    setChips(Array.isArray(result.quick_chips)?result.quick_chips.filter((value):value is string=>typeof value==="string"&&value.trim().toLowerCase()!=="susun blueprint"):[]);
    const fresh=await getAIState(episodeId);if(currentIdentity.current!==owner)return;install(fresh,true);
    if(action==="digest"){setSourceId(Number(result.source_episode_id||sourceId));setSourceHash(String(result.source_hash||""));setRecap(String(result.summary||""));setTail(String(result.tail_text||""));setRecapQuality(String(result.quality||"partial"));setNotice("Periksa ringkasan hasil pembacaan, lalu konfirmasikan. Karakter yang terdeteksi adalah usulan; tambahkan melalui Cast bila sudah benar.");}
    else if(["prepare","generate","inline-assist","inline"].includes(action)){setTab("blueprint");setReview(false);setNotice("Usulan siap diperiksa. Draf belum diubah.");}
    else{setMessage("");if(fresh.session.blueprint)setTab("blueprint");}
  };
  const recoverPending=async()=>{
    const pointer=pending.current||readAIPending(identity,pendingStorage());if(!pointer||working.current)return;
    const owner=identity;rememberPending(pointer);working.current=true;setBusy(true);setError("");
    try{
      const recovered=pointer.jobId?await getAIJob(episodeId,pointer.jobId):await getAIJobByRequest(episodeId,pointer.requestId);
      if(currentIdentity.current!==owner)return;setJob(recovered);
      if(recovered.status==="succeeded"){await acceptJob(recovered,pointer.action,owner);if(currentIdentity.current===owner){rememberPending(null);setNotice("Hasil permintaan sebelumnya sudah dipulihkan. Periksa hasilnya sebelum melanjutkan.");}}
      else if(aiJobFinished(recovered)){rememberPending(null);setError(recovered.status==="cancelled"?"Permintaan sebelumnya sudah dibatalkan.":aiFriendlyError(recovered.error_code));}
      else{rememberPending({...pointer,jobId:recovered.id});setNotice("Permintaan sebelumnya masih diproses. Lanjutkan menunggu untuk melihat hasilnya.");}
    }catch(error){if(currentIdentity.current===owner){const missing=Boolean(error&&typeof error==="object"&&"statusCode" in error&&error.statusCode===404);setPendingMissing(missing);setError(missing?"Permintaan sebelumnya belum ditemukan. Periksa lagi terlebih dahulu. Jika kamu yakin belum terkirim, pilih Mulai permintaan baru; tindakan itu belum mengirim permintaan AI.":"Status permintaan sebelumnya belum dapat diperiksa. Periksa kembali agar permintaan dan kuota tidak terhitung dua kali.");}}
    finally{if(currentIdentity.current===owner){working.current=false;setBusy(false);}}
  };
  const runJob=async(action:"chat"|"prepare"|"inline-assist"|"digest",extra:Record<string,unknown>)=>{
    if(working.current||!providerReady||(sourceOnly&&action!=="digest"))return;
    const key=JSON.stringify({action,extra});if((pending.current||readAIPending(identity,pendingStorage()))&&intent.current?.key!==key){setError("Periksa permintaan sebelumnya dahulu agar kuota tidak terpakai dua kali.");return;}
    if(blueprint&&JSON.stringify(blueprint)!==JSON.stringify(state?.session.blueprint)){setError("Simpan perubahan blueprint terlebih dahulu agar arahanmu tidak hilang.");return;}
    working.current=true;setBusy(true);setError("");setNotice("");const owner=identity;let submitting=false,acknowledged=false;
    try{
      const fresh=await readyState();if(currentIdentity.current!==owner)return;
      if(intent.current?.key!==key)intent.current={key,body:{...aiGuards(fresh),...extra,request_id:aiRequestId()}};
      const pointer={requestId:String(intent.current.body.request_id),action};rememberPending(pointer);
      submitting=true;const started=await startAIJob(episodeId,action,intent.current.body);acknowledged=true;
      if(currentIdentity.current!==owner)return;intent.current=null;rememberPending({...pointer,jobId:started.id});setJob(started);const controller=new AbortController();poll.current=controller;
      const finished=await waitForAIJob(episodeId,started,controller.signal,next=>{if(currentIdentity.current===owner){setJob(next);if(aiJobFinished(next)&&next.status!=="succeeded")rememberPending(null);}});
      await acceptJob(finished,action,owner);
      if(currentIdentity.current===owner)rememberPending(null);
    }catch(error){
      if(currentIdentity.current!==owner||(error instanceof DOMException&&error.name==="AbortError"))return;
      const rejectedBeforeJob=error instanceof AIStudioError&&["provider_unconfigured","provider_unavailable","feature_disabled"].includes(error.code);
      const status=error&&typeof error==="object"&&"statusCode" in error?error.statusCode:undefined;
      const clientRejection=typeof status==="number"&&status>=400&&status<500&&status!==408;
      if(submitting&&!acknowledged&&(rejectedBeforeJob||clientRejection)){
        rememberPending(null);
        intent.current=null;
      }
      setError(messageOf(error));
      try{
        const next=await getAIState(episodeId);
        if(currentIdentity.current===owner)install(next,true);
      }catch{/* Keep the original failure visible if state cannot refresh. */}
    }
    finally{if(currentIdentity.current===owner){working.current=false;setBusy(false);}}
  };
  const resumeJob=async()=>{
    if(!job||working.current)return;
    const owner=identity;working.current=true;setBusy(true);setError("");const controller=new AbortController();poll.current=controller;
    try{const finished=await waitForAIJob(episodeId,job,controller.signal,next=>{if(currentIdentity.current===owner){setJob(next);if(aiJobFinished(next)&&next.status!=="succeeded")rememberPending(null);}});await acceptJob(finished,job.action,owner);if(currentIdentity.current===owner)rememberPending(null);}
    catch(error){
      if(currentIdentity.current!==owner||(error instanceof DOMException&&error.name==="AbortError"))return;
      setError(messageOf(error));
      try{
        const next=await getAIState(episodeId);
        if(currentIdentity.current===owner)install(next,true);
      }catch{/* Preserve the original failure. */}
    }
    finally{if(currentIdentity.current===owner){working.current=false;setBusy(false);}}
  };
  const saveBlueprint=async(approved:boolean)=>{if(!state||!blueprint||working.current)return;const validation=aiBlueprintError(blueprint);if(validation){setError(validation);return;}const owner=identity;working.current=true;setBusy(true);setError("");try{await saveAIBlueprint(episodeId,state.session.revision,{...blueprint,approved});if(currentIdentity.current!==owner)return;install(await getAIState(episodeId));setNotice(approved?"Blueprint disetujui. Siapkan usulan kanvas untuk diperiksa.":"Blueprint tersimpan; belum disetujui.");}catch(error){if(currentIdentity.current===owner)setError(messageOf(error));}finally{if(currentIdentity.current===owner){working.current=false;setBusy(false);}}};
  const blueprintDirty=Boolean(blueprint)&&JSON.stringify(blueprint)!==JSON.stringify(state?.session.blueprint);
  const proposalCards=aiProposalCards(state?.session.proposal?.content);
  const apply=async()=>{if(!state?.session.proposal||working.current||!review||blueprintDirty||!proposalCards.length)return;if(hasLocalChanges?.()){setError("Draf di editor berubah. Simpan lalu susun ulang usulan agar tulisan terbaru tetap aman.");return;}working.current=true;setBusy(true);setError("");const owner=identity;try{const result=await applyAIProposal(episodeId,{...aiGuards(state),request_id:writeId(`apply:${state.session.proposal.id}:${state.canvas.fingerprint}`),proposal_id:state.session.proposal.id,insert_mode:insertMode,anchor_scene_id:anchor||undefined,...(choice!==""?{anchor_choice_index:Number(choice)}:{})});if(currentIdentity.current!==owner)return;install(result.state);setReview(false);const adopted=await adoptAfterAI?.();if(currentIdentity.current!==owner)return;if(adopted===false)setError("Draf server tersimpan, tetapi editor memiliki perubahan lokal. Pulihkan draf melalui pilihan konflik sebelum melanjutkan.");else setNotice(mode==="classic"?"Usulan diterapkan ke draf. Tekan Simpan & Render sebelum menerbitkan slide baru. Pembatalan AI tersedia sebelum draf diubah atau dirender ulang.":"Usulan diterapkan ke draf. Uji baca sebelum menerbitkan.");}catch(error){if(currentIdentity.current===owner)setError(messageOf(error));}finally{if(currentIdentity.current===owner){working.current=false;setBusy(false);}}};
  const undo=async()=>{
    if(!state?.session.last_apply||working.current)return;
    if(hasLocalChanges?.()){setError("Draf sudah diedit. Pembatalan AI hanya tersedia selama draf hasil AI belum berubah.");return;}
    const owner=identity;working.current=true;setBusy(true);setError("");
    try{
      const result=await undoAIProposal(episodeId,{request_id:writeId(`undo:${state.session.last_apply.id}:${state.canvas.fingerprint}`),undo_id:state.session.last_apply.id,expected_canvas_fingerprint:state.canvas.fingerprint});
      if(currentIdentity.current!==owner)return;install(result.state);
      const adopted=await adoptAfterAI?.();
      if(currentIdentity.current===owner)setNotice(adopted===false?"Perubahan AI dibatalkan di akun. Periksa draf lokal sebelum memuat ulang editor.":"Perubahan AI dibatalkan di draf. Episode terbit tidak berubah.");
    }catch(error){if(currentIdentity.current===owner)setError(messageOf(error));}
    finally{if(currentIdentity.current===owner){working.current=false;setBusy(false);}}
  };
  const confirmRecap=async()=>{if(!sourceId||!sourceHash||working.current)return;const summary=recapMethod==="questions"?`Tokoh dan hubungan: ${who.trim()}\nKonflik: ${conflict.trim()}`:recap.trim();if(!summary||!tail.trim()||(recapMethod==="questions"&&(!who.trim()||!conflict.trim()))){setError("Isi ringkasan, tokoh, konflik, dan adegan penutup sesuai cara yang kamu pilih agar konteksnya jelas.");return;}const validation=aiRecapError(summary,tail.trim());if(validation){setError(validation);return;}const owner=identity;working.current=true;setBusy(true);setError("");try{await saveAIRecap(episodeId,{source_episode_id:sourceId,expected_source_hash:sourceHash,summary,tail_text:tail.trim(),quality:recapMethod==="screenshots"?recapQuality:"manual",confirmed:true});if(currentIdentity.current!==owner)return;install(await getAIState(episodeId),true);setNotice("Ringkasan dikonfirmasi dan disimpan dalam ingatan seri.");}catch(error){if(currentIdentity.current===owner)setError(messageOf(error));}finally{if(currentIdentity.current===owner){working.current=false;setBusy(false);}}};
  const digest=async()=>{if(!sourceId||working.current)return;const owner=identity,ids:string[]=[];if(files.length){setBusy(true);working.current=true;setError("");try{for(const file of files){let receipt=privateFiles.current.get(file);if(!receipt||(receipt.expiresAt!==undefined&&receipt.expiresAt<=Date.now())){receipt={requestId:aiRequestId()};privateFiles.current.set(file,receipt);}if(!receipt.id){const attachment=await uploadAIAttachment(episodeId,file,receipt.requestId);if(currentIdentity.current!==owner)return;receipt.id=attachment.id;receipt.expiresAt=Date.parse(attachment.expires_at)||0;}ids.push(receipt.id);}}catch(error){if(currentIdentity.current===owner)setError(messageOf(error));return;}finally{if(currentIdentity.current===owner){setBusy(false);working.current=false;}}}if(currentIdentity.current===owner)await runJob("digest",{source_episode_id:sourceId,attachment_ids:ids});};
  const selectedAnchor=state?.canvas.anchors.find(item=>item.id===anchor);
  const inlineProposal=Boolean(state?.session.proposal?.target_id)||(Boolean(state?.session.proposal)&&insertMode==="");
  const needsAnchor=!inlineProposal&&mode==="modern"&&insertMode==="append";
  const targetIncomplete=needsAnchor&&(!selectedAnchor||(Boolean(selectedAnchor.choices?.length)&&choice===""));
  const coverage=state?job?.result?.context_coverage:undefined;
  const coverageWarnings=coverage&&typeof coverage==="object"&&"warnings" in coverage&&Array.isArray(coverage.warnings)?coverage.warnings.filter((value):value is string=>typeof value==="string").slice(0,5):[];
  const digestResult=state&&job?.action==="digest"&&job.status==="succeeded"&&job.result?.source_episode_id===sourceId&&job.result.source_hash===sourceHash?job.result:null;
  const digestCoverage=digestResult?.coverage&&typeof digestResult.coverage==="object"?digestResult.coverage as Record<string,unknown>:null;
  const sampledPages=Array.isArray(digestCoverage?.sampled_pages)?digestCoverage.sampled_pages.flatMap(value=>value&&typeof value==="object"&&"page_number" in value&&typeof value.page_number==="number"?[value.page_number]:[]).slice(0,15):[];
  const suggestedCharacters=Array.isArray(digestResult?.detected_characters)?digestResult.detected_characters.filter((value):value is string=>typeof value==="string"&&Boolean(value.trim())).slice(0,40):[];
  const cancel=async()=>{if(!job)return;const owner=identity,controller=poll.current;try{const cancelled=await cancelAIJob(episodeId,job.id);if(currentIdentity.current!==owner)return;setJob(cancelled);if(cancelled.status==="cancelled")rememberPending(null);controller?.abort();setNotice(cancelled.status==="cancelled"?"Permintaan dibatalkan.":"Permintaan sudah selesai. Muat ulang AI untuk melihat hasil terbarunya.");}catch(error){if(currentIdentity.current===owner)setError(messageOf(error));}};
  const sourceEntries=(state?.memory.episodes||[]).filter(x=>x.episode_id!==episodeId);
  const currentSource=state?.context.current_source||((external||mode==="photo")?{episode_id:episodeId,episode_number:state?.episode.episode_number,title:"Episode ini",source_hash:state?.canvas.fingerprint||"",summary:"",tail_text:""}:null);
  const selectSource=(id:number)=>{setSourceId(id);const entry=id===episodeId?currentSource:sourceEntries.find(x=>x.episode_id===id);setSourceHash(entry?.source_hash||"");setRecap(entry?.summary||"");setTail(entry?.tail_text||"");setWho("");setConflict("");setRecapQuality("manual");setFiles([]);privateFiles.current.clear();};
  const fieldClass="pop-input w-full", buttonClass="pop-btn-outline min-h-10 px-3 py-2 text-xs";
  return <>
    <button type="button" className={buttonClass} disabled={disabled||!user||!isInitialized||!episodeId||!seriesId} onClick={()=>{setOpen(true);if(!blueprintDirty)void refresh();}}><span className="inline-flex items-center gap-2"><Sparkles className="size-4" />{external||mode==="photo"?"Ringkasan & ingatan AI":"Teman AI"}</span></button>
    {open&&<dialog ref={node=>{if(node&&!node.open)node.showModal();}} aria-label="Teman diskusi AI" onCancel={event=>{if(busy)event.preventDefault();else setOpen(false);}} className="m-auto flex max-h-[calc(100dvh-1rem)] w-[calc(100%-1rem)] max-w-2xl flex-col rounded-2xl border p-0 shadow-xl backdrop:bg-black/60" style={{backgroundColor:tokens.surface,color:tokens.textPrimary,borderColor:tokens.border}}>
      <header className="flex shrink-0 items-start justify-between gap-3 border-b p-4" style={{borderColor:tokens.border}}><div><h2 className="text-balance font-display text-lg font-bold">Teman diskusi AI</h2><p className="text-pretty text-xs" style={{color:tokens.textSecondary}}>{state?.series.title||"Memuat seri"} · Episode {state?.episode.episode_number||""}</p></div><button type="button" aria-label="Tutup AI" className="flex size-10 shrink-0 items-center justify-center" disabled={busy} onClick={()=>setOpen(false)}><X className="size-5" /></button></header>
      <div className="flex shrink-0 gap-1 border-b p-2" role="group" aria-label="Bagian asisten AI" style={{borderColor:tokens.border}}>{(sourceOnly?[["discussion","Ringkasan"],["memory","Ingatan seri"]]:[["discussion","Diskusi"],["blueprint","Blueprint"],["memory","Ingatan seri"]]).map(([id,label])=><button type="button" key={id} aria-pressed={tab===id} className={cn("min-h-10 flex-1 rounded-lg px-2 text-xs font-bold",tab===id&&"border")} onClick={()=>setTab(id)}>{label}</button>)}</div>
      <div className="min-h-0 space-y-4 overflow-y-auto p-4">
        <p className="text-pretty text-xs" style={{color:tokens.textSecondary}}>Saat kamu meminta bantuan, konteks cerita dan screenshot yang dipilih dikirim ke penyedia AI yang diatur pengelola. Periksa hasilnya sebelum menerapkan. AI tidak menerbitkan episode.</p>
        {loading&&!state&&<p role="status">Memuat konteks seri...</p>}
        {state&&!providerReady&&<p role="status" className="rounded-xl border p-3 text-pretty text-xs">{state.capabilities.reason||aiFriendlyError(!state.capabilities.enabled?"feature_disabled":state.capabilities.configured?"provider_unavailable":"provider_unconfigured")}</p>}
        {state&&<p className="text-xs tabular-nums">Sisa hari ini: diskusi {state.quota.chat.remaining}/{state.quota.chat.limit}, usulan kanvas {state.quota.apply.remaining}/{state.quota.apply.limit}, pembacaan {state.quota.digest.remaining}/{state.quota.digest.limit}. Reset {new Date(state.quota.reset_at).toLocaleString("id-ID")}.</p>}
        {coverageWarnings.length>0&&<aside aria-label="Cakupan konteks AI" className="space-y-1 rounded-xl border p-3 text-pretty text-xs"><strong>Periksa cakupan konteks AI</strong>{coverageWarnings.map((warning,index)=><p key={index}>{warning}</p>)}</aside>}
        {state&&!busy&&job&&["queued","running"].includes(job.status)&&<button type="button" className={buttonClass} onClick={()=>void resumeJob()}>Lanjutkan menunggu permintaan aktif</button>}
        {state&&tab==="memory"&&<MemoryEditor key={state.memory.revision} initial={state.memory} seriesId={seriesId} disabled={readonly} onSaved={()=>{setNotice("Ingatan seri tersimpan.");return refresh();}} />}
        {state&&tab==="discussion"&&<>
          <section className="space-y-2 rounded-xl border p-3"><h3 className="text-balance text-sm font-bold">Sambungan cerita</h3><p className="text-pretty whitespace-pre-wrap text-xs">{state.context.greeting||"Ceritakan ide episode ini. Kamu yang menentukan arah ceritanya."}</p>{state.context.previous_tail&&<blockquote className="whitespace-pre-wrap border-l-2 pl-3 text-xs">{state.context.previous_tail}</blockquote>}{state.context.warnings.map((warning,index)=><p className="text-pretty text-xs" key={index}>{warning}</p>)}</section>
          {(sourceEntries.length>0||currentSource)&&<section className="space-y-3 rounded-xl border p-3" aria-label="Ringkasan episode sumber">
            <h3 className="text-balance text-sm font-bold">{state.context.needs_recap?"Lengkapi konteks episode sebelumnya":"Pelajari atau koreksi ringkasan"}</h3>
            <label className="block space-y-1 text-xs font-semibold">Episode sumber<select className={fieldClass} value={sourceId} disabled={readonly} onChange={event=>selectSource(Number(event.target.value))}><option value={0}>Pilih episode</option>{[...(currentSource?[currentSource]:[]),...sourceEntries].map(entry=><option value={entry.episode_id} key={entry.episode_id}>Episode {entry.episode_number}: {entry.title}{entry.episode_id===episodeId?" (episode ini)":""}</option>)}</select></label>
            <div className="flex flex-wrap gap-2">{[["text","Tempel naskah / ringkasan"],["questions","Jawab 3 pemandu"],["screenshots","Screenshot / pindai gambar"]].map(([id,label])=><button type="button" key={id} className={buttonClass} aria-pressed={recapMethod===id} disabled={readonly} onClick={()=>setRecapMethod(id)}>{label}</button>)}</div>
            {recapMethod==="screenshots"&&<><p className="text-pretty text-xs">Pilih hingga 5 screenshot akhir (maksimal 5 MB per gambar). Untuk episode foto yang sudah diunggah, kamu dapat memindai langsung tanpa memilih file. Pembacaan sebagian gambar akan ditandai agar bisa diperiksa.</p><input type="file" aria-label="Screenshot konteks AI" accept="image/png,image/jpeg,image/webp" multiple disabled={readonly||!providerReady} onChange={event=>{const selected=Array.from(event.target.files||[]);if(selected.length>5||selected.some(file=>file.size>5242880||!["image/png","image/jpeg","image/webp"].includes(file.type))){setError("Pilih maksimal 5 gambar PNG, JPG, atau WebP, masing-masing hingga 5 MB.");return;}for(const file of privateFiles.current.keys())if(!selected.includes(file))privateFiles.current.delete(file);setFiles(selected);setError("");}}/><button type="button" className={buttonClass} disabled={readonly||!providerReady||!sourceId} onClick={()=>void digest()}>Pelajari gambar / sumber episode</button><p className="text-xs">Hasil pembacaan perlu kamu konfirmasi. Screenshot tidak ditambahkan sebagai halaman publik.</p></>}
            {recapMethod==="questions"?<><label className="block text-xs">Siapa tokoh dan hubungannya?<textarea className={fieldClass} rows={2} value={who} disabled={readonly} onChange={event=>setWho(event.target.value)}/></label><label className="block text-xs">Apa konflik utama episode lalu?<textarea className={fieldClass} rows={2} value={conflict} disabled={readonly} onChange={event=>setConflict(event.target.value)}/></label><p className="text-xs">Gabungan jawaban menjadi ringkasan maksimal 1.600 karakter.</p></>:<label className="block space-y-1 text-xs">Ringkasan / naskah episode<textarea aria-label="Ringkasan / naskah episode" className={fieldClass} rows={4} value={recap} disabled={readonly} onChange={event=>setRecap(event.target.value)}/><span className="tabular-nums">{aiCharacterCount(recap).toLocaleString("id-ID")} / 1.600 karakter</span></label>}
            <label className="block space-y-1 text-xs">Berhenti pada adegan atau kalimat apa?<textarea aria-label="Berhenti pada adegan atau kalimat apa?" className={fieldClass} rows={2} value={tail} disabled={readonly} onChange={event=>setTail(event.target.value)}/><span className="tabular-nums">{aiCharacterCount(tail).toLocaleString("id-ID")} / 2.400 karakter</span></label>
            {recapMethod==="screenshots"&&qualityLabels[recapQuality]&&<p role="status" className="text-pretty text-xs">{qualityLabels[recapQuality]}</p>}
            {digestResult&&<aside aria-label="Cakupan pembacaan sumber" className="space-y-2 rounded-xl border p-3 text-pretty text-xs"><strong>Periksa hasil pembacaan</strong>{typeof digestCoverage?.images_examined==="number"&&typeof digestCoverage.total_images==="number"&&<p>{digestCoverage.images_examined} dari {digestCoverage.total_images} gambar diperiksa{digestCoverage.origin==="author_screenshots"?" dari screenshot pilihanmu":" dari episode sumber"}.</p>}{sampledPages.length>0&&<p>Halaman yang diperiksa: {sampledPages.join(", ")}.</p>}{suggestedCharacters.length>0&&<p>Nama terdeteksi: {suggestedCharacters.join(", ")}. Nama ini masih usulan; periksa lalu tambahkan melalui Cast bila benar.</p>}<p>Lengkapi bagian yang belum tercakup sebelum mengonfirmasi ringkasan.</p></aside>}
            <button type="button" className={buttonClass} disabled={readonly||!sourceId||!sourceHash} onClick={()=>void confirmRecap()}>Konfirmasi ringkasan ini</button>
          </section>}
          {sourceOnly?<div className="space-y-2 text-pretty text-sm"><p>{external?"Episode tautan eksternal tetap memakai sumber aslinya. Simpan ringkasannya di sini, lalu buat episode Native Modern Studio untuk melanjutkan dengan AI.":"Halaman foto yang sudah diunggah tetap tersimpan. Konfirmasikan ringkasannya di sini, lalu buka Studio Classic untuk menyusun kelanjutannya."}</p><Link className="inline-flex min-h-10 items-center font-semibold underline" href={external?`/author/series/${seriesId}/episodes`:`/author/episodes/${episodeId}/classic-studio?seriesId=${seriesId}`}>{external?"Kelola episode lanjutan":"Lanjutkan di Studio Classic"}</Link></div>:<>
            <div className="space-y-3" aria-label="Percakapan AI">{state.session.messages.map((entry,index)=><article className="rounded-xl border p-3 text-sm" key={index}><strong className="mb-1 block text-xs">{entry.role==="user"?"Kamu":"Teman AI"}</strong><p className="whitespace-pre-wrap text-pretty">{entry.content}</p></article>)}</div>
            <div className="flex flex-wrap gap-2">{chips.map(chip=><button type="button" key={chip} className={buttonClass} disabled={readonly||!providerReady} onClick={()=>setMessage(chip)}>{chip}</button>)}</div>
            <label className="block space-y-1 text-xs font-semibold">Ide atau arahanmu<textarea className={fieldClass} rows={3} value={message} maxLength={state.capabilities.max_prompt_chars||1500} disabled={readonly||!providerReady} onChange={event=>setMessage(event.target.value)} placeholder="Contoh: lanjutkan dari telepon terakhir, tetap pakai gaya chat Laras."/></label>
            <div className="flex flex-wrap gap-2"><button type="button" className="pop-btn-primary min-h-10 px-4 py-2 text-sm" disabled={readonly||!providerReady||!message.trim()} onClick={()=>void runJob("chat",{message:message.trim()})}>Kirim ide</button><button type="button" className={buttonClass} disabled={readonly||!providerReady||state.context.needs_recap} onClick={()=>void runJob("chat",{message:"Susun blueprint episode ini berdasarkan diskusi dan ingatan seri. Tanyakan detail yang masih kurang sebelum menyiapkannya.",intent:"blueprint"})}>Susun blueprint</button>{target&&<button type="button" className={buttonClass} disabled={readonly||!providerReady||!message.trim()} onClick={()=>void runJob("inline-assist",{target_id:target.id,instruction:message.trim()})}>Poles bagian aktif: {target.label}</button>}</div>
          </>}
        </>}
        {state&&tab==="blueprint"&&!sourceOnly&&<>
          {external?<p className="text-sm">Kanvas AI tersedia untuk episode Native Studio. Episode ini menggunakan tautan eksternal.</p>:blueprint?<>
            <label className="block space-y-1 text-xs font-semibold">Judul blueprint<input aria-label="Judul blueprint" className={fieldClass} value={blueprint.title} disabled={readonly} onChange={event=>setBlueprint({...blueprint,title:event.target.value,approved:false})}/><span className="font-normal">Maksimal {AI_INPUT_LIMITS.title} karakter</span></label>
            <label className="block space-y-1 text-xs">Ringkasan alur<textarea aria-label="Ringkasan alur" className={fieldClass} rows={2} value={blueprint.summary} disabled={readonly} onChange={event=>setBlueprint({...blueprint,summary:event.target.value,approved:false})}/><span>Maksimal 1.600 karakter</span></label>
            {blueprint.beats.map((beat,index)=><article key={beat.id} className="space-y-2 rounded-xl border p-3"><div className="flex items-center justify-between"><strong className="text-sm">Bagian {index+1}</strong><div className="flex gap-1"><button type="button" aria-label={`Naikkan bagian ${index+1}`} className="flex size-10 items-center justify-center" disabled={readonly||index===0} onClick={()=>setBlueprint(moveAIBeat(blueprint,beat.id,-1))}><ArrowUp className="size-4"/></button><button type="button" aria-label={`Turunkan bagian ${index+1}`} className="flex size-10 items-center justify-center" disabled={readonly||index===blueprint.beats.length-1} onClick={()=>setBlueprint(moveAIBeat(blueprint,beat.id,1))}><ArrowDown className="size-4"/></button><button type="button" aria-label={`Hapus bagian ${index+1}`} className="flex size-10 items-center justify-center" disabled={readonly} onClick={()=>setBlueprint({...blueprint,approved:false,beats:blueprint.beats.filter(x=>x.id!==beat.id)})}><Trash2 className="size-4"/></button></div></div><label className="block text-xs">Judul bagian<input className={fieldClass} value={beat.title} disabled={readonly} onChange={event=>setBlueprint(editAIBeat(blueprint,beat.id,{title:event.target.value}))}/></label><label className="block text-xs">Apa yang terjadi?<textarea className={fieldClass} rows={3} value={beat.description} disabled={readonly} onChange={event=>setBlueprint(editAIBeat(blueprint,beat.id,{description:event.target.value}))}/></label><p className="text-xs">Jenis: {beat.type} · Karakter: {beat.character_keys.join(", ")||"Belum dipilih"}</p></article>)}
            <div className="flex flex-wrap gap-2"><button type="button" className={buttonClass} disabled={readonly||blueprint.beats.length>=12} onClick={()=>setBlueprint({...blueprint,approved:false,beats:[...blueprint.beats,{id:aiRequestId(),title:"Bagian baru",description:"",type:mode==="modern"?"chat":"chat",character_keys:[]}]})}>Tambah bagian</button><button type="button" className={buttonClass} disabled={readonly} onClick={()=>void saveBlueprint(false)}>Simpan blueprint</button><button type="button" className="pop-btn-primary min-h-10 px-4 py-2 text-xs" disabled={readonly} onClick={()=>void saveBlueprint(true)}>Setujui blueprint</button></div>
            <p role="status" className="text-xs">{blueprint.approved?"Blueprint sudah disetujui.":"Perubahan blueprint memerlukan persetujuan ulang."}</p>
            {!inlineProposal&&insertMode!==""&&<label className="block space-y-1 text-xs">Cara menerapkan<select className={fieldClass} value={insertMode} disabled={readonly||Boolean(state.session.proposal)} onChange={event=>{setInsertMode(event.target.value);setReview(false);}}><option value="append">Tambahkan ke draf</option><option value="replace_empty" disabled={!state.canvas.is_empty}>Isi draf kosong</option></select></label>}
            {!inlineProposal&&mode==="modern"&&insertMode==="append"&&<><label className="block text-xs">Sambungkan setelah adegan<select className={fieldClass} value={anchor} disabled={readonly||Boolean(state.session.proposal)} onChange={event=>{setAnchor(event.target.value);setChoice("");setReview(false);}}><option value="">Pilih sambungan</option>{state.canvas.anchors.map(item=><option key={item.id} value={item.id}>{item.title||item.id}</option>)}</select></label>{Boolean(state.canvas.anchors.find(item=>item.id===anchor)?.choices?.length)&&<label className="block text-xs">Pilihan cabang<select className={fieldClass} value={choice} disabled={readonly||Boolean(state.session.proposal)} onChange={event=>{setChoice(event.target.value);setReview(false);}}><option value="">Pilih cabang</option>{state.canvas.anchors.find(item=>item.id===anchor)?.choices?.map(item=><option key={item.index} value={item.index}>{item.label}</option>)}</select></label>}</>}
            {targetIncomplete&&<p role="status" className="text-pretty text-xs">Pilih adegan sambungan{selectedAnchor?.choices?.length?" dan cabang yang akan dilanjutkan":""} sebelum menyiapkan usulan.</p>}
            <button type="button" className={buttonClass} disabled={readonly||!providerReady||inlineProposal||insertMode===""||!blueprint.approved||!state.session.blueprint?.approved||!state.capabilities.can_apply||state.context.needs_recap||targetIncomplete} onClick={()=>{if(!targetIncomplete&&insertMode!=="")void runJob("prepare",{insert_mode:insertMode,anchor_scene_id:anchor||undefined,...(choice!==""?{anchor_choice_index:Number(choice)}:{})});}}>Siapkan usulan kanvas</button>
          </>:<p className="text-pretty text-sm">Mulai dari Diskusi, lalu pilih Susun blueprint. Kamu dapat mengedit urutan dan isi sebelum menyetujuinya.</p>}
          {state.session.proposal&&!external&&<section className="space-y-3 rounded-xl border p-4" aria-label="Tinjau usulan AI">
            <h3 className="text-balance font-bold">Tinjau sebelum menerapkan</h3><p className="whitespace-pre-wrap text-pretty text-sm">{state.session.proposal.summary}</p>
            {inlineProposal&&<p className="text-xs">Polesan ini mengganti bagian aktif yang kamu pilih. Urutan bagian lainnya tetap sama.</p>}
            {proposalCards.map((card,index)=><article className="space-y-2 rounded-lg border p-3 text-xs" key={index}><strong>{card.title}</strong><p>{card.kind}</p>{card.lines.map((line,index)=><p className="whitespace-pre-wrap text-pretty" key={index}>{line}</p>)}{card.choices.map((choice,index)=><p key={index}>Pilihan {index+1}: {choice}</p>)}</article>)}
            {!proposalCards.length&&<p role="alert" className="text-xs">Pratinjau usulan belum dapat dibaca. Susun ulang usulan sebelum menerapkan.</p>}
            <p className="text-xs">{mode==="classic"?"Menerapkan usulan belum mengubah slide pembaca. Pada episode yang sudah terbit, Simpan & Render akan langsung memperbarui slide tersebut.":"Draf terbit tidak berubah."} Server akan memeriksa versi draf dan ingatan sekali lagi.</p>
            <label className="flex items-start gap-2 text-xs"><input type="checkbox" disabled={readonly||blueprintDirty||!proposalCards.length} checked={review} onChange={event=>setReview(event.target.checked)}/>Saya sudah memeriksa usulan dan sambungannya.</label>
            <button type="button" className="pop-btn-primary min-h-11 px-4 py-2 text-sm" disabled={readonly||!review||blueprintDirty||!proposalCards.length||!state.capabilities.can_apply} onClick={()=>void apply()}>Terapkan usulan ke draf</button>
            {blueprint&&<button type="button" className={buttonClass} disabled={readonly} onClick={()=>void saveBlueprint(false)}>Revisi blueprint / target</button>}
          </section>}
          {state.session.last_apply?.can_undo&&<button type="button" className={buttonClass} disabled={readonly} onClick={()=>void undo()}>Batalkan perubahan AI terakhir</button>}
        </>}
      </div>
      <footer className="shrink-0 space-y-2 border-t p-4" style={{borderColor:tokens.border,paddingBottom:"max(1rem, env(safe-area-inset-bottom))"}}>
        {busy&&<div role="status" className="flex items-center justify-between gap-3 text-xs"><span>{job&&["queued","running"].includes(job.status)?"AI sedang memproses permintaan...":"Menyimpan dan memeriksa versi draf..."}</span>{job&&["queued","running"].includes(job.status)&&<button type="button" className={buttonClass} onClick={()=>void cancel()}>Batalkan permintaan</button>}</div>}
        {error&&<p role="alert" className="text-pretty text-xs text-red-600">{error}</p>}{notice&&<p role="status" className="text-pretty text-xs">{notice}</p>}
        {state&&pendingRequest&&!busy&&<div className="flex flex-wrap gap-2"><button type="button" className={buttonClass} onClick={()=>void recoverPending()}>Periksa permintaan sebelumnya</button>{pendingMissing&&<button type="button" className={buttonClass} onClick={()=>{rememberPending(null);intent.current=null;setError("");setNotice("Kamu dapat menulis arahan baru. AI baru berjalan setelah kamu mengirimkannya.");}}>Mulai permintaan baru</button>}</div>}
        {!busy&&<div className="flex flex-wrap items-center gap-3"><button type="button" className={buttonClass} onClick={()=>void refresh()}>Muat ulang AI</button><Link href="/author/pro" className="min-h-10 py-3 text-xs font-semibold">Lihat paket Author Pro</Link></div>}
      </footer>
    </dialog>}
  </>;
}

"use client";

import {useRef, useState, type FormEvent} from "react";
import {useQuery, useQueryClient} from "@tanstack/react-query";
import {AlertDialog} from "@base-ui/react/alert-dialog";
import {KeyRound, Plus, RefreshCw, ShieldCheck} from "lucide-react";
import {api} from "@/lib/api";
import {useAuthStore} from "@/lib/auth-store";
import {cn} from "@/lib/utils";
import {Button} from "@/components/ui/button";
import {Card, CardContent, CardDescription, CardHeader, CardTitle} from "@/components/ui/card";
import {Input} from "@/components/ui/input";
import {Label} from "@/components/ui/label";
import {Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle} from "@/components/ui/dialog";
import {ROUTING_KINDS, ROUTING_PROVIDER_DEFAULTS, keyFormError, providerFormError, readRoutingState, routingFailure, routingPoolStatus, routingStatus, routingLastOutcome, routingWrite, secureRoutingTransport, RoutingRequestError, type AIProviderKind, type RoutingCommand, type RoutingKey, type RoutingPool, type RoutingProvider, type RoutingProviderForm} from "@/lib/ai-provider-routing";

type ProviderEditor={provider:RoutingProvider|null;form:RoutingProviderForm};
type KeyEditor={provider:RoutingProvider;key:RoutingKey|null;label:string;enabled:boolean;max_concurrent:number};
type DeleteTarget={type:"provider";value:RoutingProvider}|{type:"key";value:RoutingKey};
const when=(value:string|null)=>value?new Date(value).toLocaleString("id-ID",{dateStyle:"medium",timeStyle:"short",timeZone:"Asia/Jakarta"}):"Belum ada";

export function AIProviderRoutingPanel(){
  const adminId=useAuthStore(state=>state.user?.id);
  // An identity change remounts every form and its write-only password input.
  return adminId?<RoutingPanel key={adminId} adminId={adminId}/>:null;
}

function RoutingPanel({adminId}:{adminId:number}){
  const qc=useQueryClient();
  const [providerEditor,setProviderEditor]=useState<ProviderEditor|null>(null);
  const [keyEditor,setKeyEditor]=useState<KeyEditor|null>(null);
  const [deleteTarget,setDeleteTarget]=useState<DeleteTarget|null>(null);
  const [busy,setBusy]=useState(false),[message,setMessage]=useState(""),[failed,setFailed]=useState(false);
  const [formError,setFormError]=useState("");
  const writeLock=useRef(false),apiKeyInput=useRef<HTMLInputElement|null>(null);
  const queryKey=["admin-ai-routing",adminId];
  const listing=useQuery({queryKey,queryFn:async()=>{
    try {return readRoutingState((await api.get("/admin/ai/providers")).data.data);}
    catch(error){throw routingFailure(error);}
  },refetchInterval:15000,refetchIntervalInBackground:false,staleTime:10000});
  const providers=listing.data?.providers??[];
  const supported=listing.data?.supported_kinds??[];
  const allKeys=providers.flatMap(provider=>provider.keys);
  const sameAdmin=()=>useAuthStore.getState().user?.id===adminId;
  const clearKeyInput=()=>{if(apiKeyInput.current)apiKeyInput.current.value="";};
  const closeKey=()=>{clearKeyInput();setKeyEditor(null);setFormError("");};
  const resetMessage=()=>{setMessage("");setFailed(false);setFormError("");};

  async function run(command:RoutingCommand,success="Perubahan tersimpan. Router memakai konfigurasi baru untuk permintaan berikutnya."){
    if(writeLock.current)return false;
    writeLock.current=true;setBusy(true);setMessage("");setFailed(false);
    try {
      if(!secureRoutingTransport(api.defaults.baseURL??"",window.location.href))throw new RoutingRequestError("Gunakan HTTPS untuk halaman Admin dan endpoint API sebelum mengelola secret provider.");
      // A secret write is never a React Query mutation: its variables and Axios
      // errors must not be retained in the mutation cache or developer tools.
      await routingWrite(request=>api.request(request),command);
      if(!sameAdmin())return false;
      await qc.invalidateQueries({queryKey:["admin-ai-routing",adminId]});
      if(!sameAdmin())return false;
      setMessage(success);return true;
    }catch(error){
      if(!sameAdmin())return false;
      const safe=error as RoutingRequestError;
      setMessage(safe.message);setFailed(true);setFormError(safe.message);
      if(safe.status===409)await qc.invalidateQueries({queryKey:["admin-ai-routing",adminId]});
      return false;
    }finally {if(command.data&&"api_key" in command.data)command.data.api_key="";command.data=undefined;writeLock.current=false;if(sameAdmin())setBusy(false);}
  }

  function editProvider(provider:RoutingProvider|null){
    resetMessage();
    setProviderEditor({provider,form:provider?{name:provider.name,kind:provider.kind,endpoint:provider.endpoint,model:provider.model,enabled:provider.enabled,supports_vision:provider.supports_vision,max_output_tokens:provider.max_output_tokens,timeout_seconds:provider.timeout_seconds}:{...ROUTING_PROVIDER_DEFAULTS,kind:supported[0]??"openai_compatible",endpoint:ROUTING_KINDS[supported[0]??"openai_compatible"].endpoint}});
  }
  function editKey(provider:RoutingProvider,key:RoutingKey|null){
    resetMessage();clearKeyInput();setKeyEditor({provider,key,label:key?.label??"",enabled:key?.enabled??true,max_concurrent:key?.max_concurrent??2});
  }
  async function saveProvider(event:FormEvent){
    event.preventDefault();if(!providerEditor)return;
    const error=providerFormError(providerEditor.form);if(error){setFormError(error);return;}
    const {provider,form}=providerEditor;
    const body={...form,name:form.name.trim(),endpoint:form.endpoint.trim(),model:form.model.trim(),...(provider?{expected_revision:provider.revision}:{})};
    if(await run({method:provider?"PUT":"POST",url:provider?`/admin/ai/providers/${provider.id}`:"/admin/ai/providers",data:body}))setProviderEditor(null);
  }
  async function saveKey(event:FormEvent){
    event.preventDefault();if(!keyEditor)return;
    const value={label:keyEditor.label,enabled:keyEditor.enabled,max_concurrent:keyEditor.max_concurrent,api_key:apiKeyInput.current?.value??""};
    const error=keyFormError(value,Boolean(keyEditor.key));if(error){setFormError(error);return;}
    clearKeyInput();
    const {provider,key}=keyEditor;
    const body={...value,label:value.label.trim(),...(key?{expected_revision:key.revision}:{expected_provider_revision:provider.revision})};value.api_key="";
    if(await run({method:key?"PUT":"POST",url:key?`/admin/ai/keys/${key.id}`:`/admin/ai/providers/${provider.id}/keys`,data:body},key?"Pengaturan key tersimpan. Jika key diganti, statusnya akan diperiksa kembali saat digunakan.":"Key tersimpan dan otomatis ikut pemilihan saat provider serta key diaktifkan."))closeKey();
  }
  async function toggleProvider(provider:RoutingProvider){
    await run({method:"PUT",url:`/admin/ai/providers/${provider.id}`,data:{name:provider.name,kind:provider.kind,endpoint:provider.endpoint,model:provider.model,enabled:!provider.enabled,supports_vision:provider.supports_vision,max_output_tokens:provider.max_output_tokens,timeout_seconds:provider.timeout_seconds,expected_revision:provider.revision}});
  }
  async function toggleKey(key:RoutingKey){
    await run({method:"PUT",url:`/admin/ai/keys/${key.id}`,data:{label:key.label,enabled:!key.enabled,max_concurrent:key.max_concurrent,expected_revision:key.revision}});
  }
  async function remove(){
    if(!deleteTarget)return;
    const {type,value}=deleteTarget;
    if(await run({method:"DELETE",url:`/admin/ai/${type==="provider"?"providers":"keys"}/${value.id}`,data:{expected_revision:value.revision}},type==="provider"?"Provider dihapus dari pemilihan untuk permintaan baru.":"Key dihapus dari pemilihan untuk permintaan baru."))setDeleteTarget(null);
  }

  return <Card>
    <CardHeader>
      <CardTitle className="flex items-center gap-2 text-balance"><ShieldCheck className="size-5" aria-hidden="true"/>Provider &amp; rotasi API key</CardTitle>
      <CardDescription className="text-pretty">Kelola provider dan key tanpa restart layanan. Router memilih key yang sesuai, melewati key yang sedang dibatasi, dan memeriksa kesehatannya dari respons provider.</CardDescription>
    </CardHeader>
    <CardContent className="space-y-5">
      <p className="text-pretty text-xs text-muted-foreground">API key hanya dikirim saat ditambah atau diganti. Setelah tersimpan, daftar hanya menampilkan empat karakter terakhir. Saldo dan sisa kuota provider tidak ditebak.</p>
      {listing.isPending?<div role="status" className="space-y-3"><p className="text-sm">Memuat provider AI...</p><div className="h-24 rounded-lg bg-muted"/></div>:listing.isError?<div role="alert" className="space-y-3 text-sm"><p className="text-pretty">Daftar provider belum dapat dimuat. {(listing.error as RoutingRequestError).message}</p><Button variant="outline" onClick={()=>void listing.refetch()}>Muat ulang provider</Button></div>:<>
        <div className="grid grid-cols-3 gap-2 sm:gap-3">
          <Metric label="Provider aktif" value={providers.filter(provider=>provider.enabled).length}/>
          <Metric label="Key tersimpan" value={allKeys.length}/>
          <Metric label="Berjalan" value={allKeys.reduce((sum,key)=>sum+key.in_flight,0)}/>
        </div>
        <PoolSummary pool={listing.data.pool}/>
        <div className="flex flex-wrap items-start justify-between gap-3">
          <p className="max-w-2xl text-pretty text-sm text-muted-foreground">{listing.data.managed?(listing.data.configured?"Pool terkonfigurasi. Kesiapan setiap key tetap mengikuti izin, kemampuan model, kapasitas, dan waktu pemulihannya.":"Belum ada key aktif yang dapat digunakan. Tambahkan key atau aktifkan provider dan key yang sesuai."):"Pool Admin belum diatur. Konfigurasi server lama tetap berlaku sampai API key pertama disimpan di pool Admin."}</p>
          <div className="flex flex-wrap gap-2"><Button variant="outline" disabled={busy||listing.isFetching} onClick={()=>void listing.refetch()}><RefreshCw className="size-4" aria-hidden="true"/>Muat ulang</Button><Button disabled={busy||providers.length>=50||!supported.length} onClick={()=>editProvider(null)}><Plus className="size-4" aria-hidden="true"/>Tambah provider</Button></div>
        </div>
        {!supported.length&&<p role="alert" className="text-pretty text-sm text-destructive">Format provider belum tersedia. Periksa versi layanan sebelum menambahkan provider.</p>}
        {!providers.length?<div className="rounded-lg border border-dashed p-5"><h3 className="text-balance font-medium">Mulai dari satu provider</h3><p className="mt-1 text-pretty text-sm text-muted-foreground">Tambahkan nama, format API, endpoint, dan model. Setelah itu masukkan API key pada provider tersebut.</p></div>:providers.map(provider=><section key={provider.id} aria-label={`Provider ${provider.name}`} className="min-w-0 space-y-4 rounded-lg border p-4">
          <div className="flex flex-wrap items-start justify-between gap-3">
            <div className="min-w-0 flex-1 space-y-1"><h3 className="break-words text-balance font-semibold">{provider.name}</h3><p className="break-all text-pretty text-xs text-muted-foreground">{ROUTING_KINDS[provider.kind].label} · {provider.model}</p><p className="break-all text-pretty text-xs text-muted-foreground">{provider.endpoint||"Endpoint tidak tersedia"}</p><p className="text-pretty text-xs text-muted-foreground">{provider.enabled?"Provider diaktifkan":"Provider dijeda"} · {provider.supports_vision?"Teks dan gambar":"Teks saja"} · Maks. <span className="tabular-nums">{provider.max_output_tokens.toLocaleString("id-ID")}</span> token</p></div>
            <div className="flex flex-wrap gap-2"><Button variant="outline" disabled={busy} onClick={()=>editProvider(provider)}>Ubah provider</Button><Button variant="outline" disabled={busy} onClick={()=>void toggleProvider(provider)}>{provider.enabled?"Jeda provider":"Aktifkan provider"}</Button><Button disabled={busy||allKeys.length>=200} onClick={()=>editKey(provider,null)}><KeyRound className="size-4" aria-hidden="true"/>Tambah key</Button><Button variant="destructive" disabled={busy} onClick={()=>{resetMessage();setDeleteTarget({type:"provider",value:provider});}}>Hapus provider</Button></div>
          </div>
          {!provider.keys.length?<p className="text-pretty text-sm text-muted-foreground">Belum ada key. Tambahkan key agar provider ini dapat menerima permintaan.</p>:<div className="space-y-3">{provider.keys.map(key=><KeyRow key={key.id} value={key} providerEnabled={provider.enabled} busy={busy} onEdit={()=>editKey(provider,key)} onToggle={()=>void toggleKey(key)} onDelete={()=>{resetMessage();setDeleteTarget({type:"key",value:key});}} onTest={()=>void run({method:"POST",url:`/admin/ai/keys/${key.id}/test`,data:{expected_revision:key.revision}},"Pemeriksaan selesai. Lihat status terbaru pada key; pemeriksaan dapat memakai token provider.")}/>)}</div>}
        </section>)}
        <p className="text-pretty text-xs text-muted-foreground">Status diperbarui setiap 15 detik saat halaman aktif. Uji koneksi mengirim permintaan kecil dan dapat memakai token provider. Format API dan dukungan gambar harus sesuai dengan model yang dipilih.</p>
      </>}
      {message&&<p role={failed?"alert":"status"} className={cn("text-pretty text-sm",failed?"text-destructive":"text-foreground")}>{message}</p>}

      <Dialog open={providerEditor!==null} onOpenChange={open=>{if(!open&&!busy){setProviderEditor(null);setFormError("");}}}>
        <DialogContent className="max-h-[calc(100dvh-2rem)] overflow-y-auto sm:max-w-xl" showCloseButton={!busy}>
          <DialogHeader><DialogTitle className="text-balance">{providerEditor?.provider?"Ubah provider AI":"Tambah provider AI"}</DialogTitle><DialogDescription className="text-pretty">Pengaturan baru berlaku untuk permintaan berikutnya. Nama model harus cocok dengan provider dan format API.</DialogDescription></DialogHeader>
          {providerEditor&&<form onSubmit={event=>void saveProvider(event)} className="space-y-4">
            <Field id="routing-provider-name" label="Nama provider"><Input id="routing-provider-name" maxLength={80} required disabled={busy} value={providerEditor.form.name} onChange={event=>setProviderEditor({...providerEditor,form:{...providerEditor.form,name:event.target.value}})}/></Field>
            <Field id="routing-provider-kind" label="Format API"><select id="routing-provider-kind" className="h-9 w-full rounded-lg border bg-background px-3 text-sm" disabled={busy||Boolean(providerEditor.provider?.keys.length)} value={providerEditor.form.kind} onChange={event=>{const kind=event.target.value as AIProviderKind;setProviderEditor({...providerEditor,form:{...providerEditor.form,kind,endpoint:ROUTING_KINDS[kind].endpoint}});}}>{supported.map(kind=><option key={kind} value={kind}>{ROUTING_KINDS[kind].label}</option>)}</select></Field>
            <Field id="routing-provider-model" label="Nama model"><Input id="routing-provider-model" required maxLength={128} spellCheck={false} autoCapitalize="none" disabled={busy} value={providerEditor.form.model} onChange={event=>setProviderEditor({...providerEditor,form:{...providerEditor.form,model:event.target.value}})}/></Field>
            <Field id="routing-provider-endpoint" label="Endpoint HTTPS lengkap"><Input id="routing-provider-endpoint" required maxLength={512} spellCheck={false} autoCapitalize="none" disabled={busy||Boolean(providerEditor.provider?.keys.length)} value={providerEditor.form.endpoint} onChange={event=>setProviderEditor({...providerEditor,form:{...providerEditor.form,endpoint:event.target.value}})}/><p className="text-pretty text-xs text-muted-foreground">Tanpa API key, parameter query, atau kredensial di URL.{providerEditor.form.kind==="gemini"?" Placeholder {model} mengikuti nama model di atas.":""}</p></Field>
            {Boolean(providerEditor.provider?.keys.length)&&<p className="text-pretty text-xs text-muted-foreground">Untuk mengganti tujuan API, buat provider baru dan masukkan key kembali.</p>}
            <div className="grid gap-4 sm:grid-cols-2"><Field id="routing-provider-tokens" label="Batas output per permintaan"><Input id="routing-provider-tokens" type="number" min={64} max={16000} step={1} required disabled={busy} value={providerEditor.form.max_output_tokens} onChange={event=>setProviderEditor({...providerEditor,form:{...providerEditor.form,max_output_tokens:Number(event.target.value)}})}/></Field><Field id="routing-provider-timeout" label="Waktu tunggu (detik)"><Input id="routing-provider-timeout" type="number" min={10} max={120} step={1} required disabled={busy} value={providerEditor.form.timeout_seconds} onChange={event=>setProviderEditor({...providerEditor,form:{...providerEditor.form,timeout_seconds:Number(event.target.value)}})}/></Field></div>
            <label className="flex min-h-10 items-center gap-2 text-sm"><input type="checkbox" disabled={busy} checked={providerEditor.form.supports_vision} onChange={event=>setProviderEditor({...providerEditor,form:{...providerEditor.form,supports_vision:event.target.checked}})}/>Model ini mendukung input gambar</label>
            <label className="flex min-h-10 items-center gap-2 text-sm"><input type="checkbox" disabled={busy} checked={providerEditor.form.enabled} onChange={event=>setProviderEditor({...providerEditor,form:{...providerEditor.form,enabled:event.target.checked}})}/>Aktifkan provider</label>
            {formError&&<p role="alert" className="text-pretty text-sm text-destructive">{formError}</p>}
            <DialogFooter><Button type="button" variant="outline" disabled={busy} onClick={()=>setProviderEditor(null)}>Batal</Button><Button type="submit" disabled={busy}>{busy?"Menyimpan...":"Simpan provider"}</Button></DialogFooter>
          </form>}
        </DialogContent>
      </Dialog>

      <Dialog open={keyEditor!==null} onOpenChange={open=>{if(!open&&!busy)closeKey();}}>
        <DialogContent className="max-h-[calc(100dvh-2rem)] overflow-y-auto sm:max-w-lg" showCloseButton={!busy}>
          <DialogHeader><DialogTitle className="text-balance">{keyEditor?.key?"Pengaturan / ganti API key":"Tambah API key"}</DialogTitle><DialogDescription className="text-pretty">{keyEditor?.provider.name}. Key lengkap tidak dapat dibaca kembali setelah disimpan.</DialogDescription></DialogHeader>
          {keyEditor&&<form autoComplete="off" onSubmit={event=>void saveKey(event)} className="space-y-4">
            <Field id="routing-key-label" label="Label key"><Input id="routing-key-label" required maxLength={80} disabled={busy} value={keyEditor.label} onChange={event=>setKeyEditor({...keyEditor,label:event.target.value})}/><p className="text-pretty text-xs text-muted-foreground">Gunakan nama pengenal, misalnya Utama. Jangan tempel API key pada label.</p></Field>
            <Field id="routing-key-secret" label={keyEditor.key?"API key pengganti (opsional)":"API key"}><Input ref={apiKeyInput} id="routing-key-secret" type="password" autoComplete="new-password" autoCapitalize="none" autoCorrect="off" spellCheck={false} data-1p-ignore data-lpignore="true" maxLength={4096} required={!keyEditor.key} disabled={busy}/><p className="text-pretty text-xs text-muted-foreground">{keyEditor.key?`Key saat ini: ${keyEditor.key.masked_key}. Kosongkan untuk mempertahankan key lama.`:"Key disimpan terenkripsi dan hanya digunakan oleh server."} Isian ini dikosongkan setelah dikirim, termasuk bila penyimpanan gagal.</p></Field>
            <Field id="routing-key-concurrency" label="Maksimal permintaan bersamaan"><Input id="routing-key-concurrency" type="number" min={1} max={16} step={1} required disabled={busy} value={keyEditor.max_concurrent} onChange={event=>setKeyEditor({...keyEditor,max_concurrent:Number(event.target.value)})}/><p className="text-pretty text-xs text-muted-foreground">Mulai dari 2. Sesuaikan dengan kapasitas akun provider.</p></Field>
            <label className="flex min-h-10 items-center gap-2 text-sm"><input type="checkbox" disabled={busy} checked={keyEditor.enabled} onChange={event=>setKeyEditor({...keyEditor,enabled:event.target.checked})}/>Ikutkan key dalam rotasi</label>
            {!listing.data?.managed&&<p className="text-pretty text-xs text-muted-foreground">Menyimpan key pertama mengalihkan routing ke pool Admin. Pastikan provider dan key yang akan digunakan sudah diaktifkan.</p>}
            {formError&&<p role="alert" className="text-pretty text-sm text-destructive">{formError}</p>}
            <DialogFooter><Button type="button" variant="outline" disabled={busy} onClick={closeKey}>Batal</Button><Button type="submit" disabled={busy}>{busy?"Menyimpan...":"Simpan key"}</Button></DialogFooter>
          </form>}
        </DialogContent>
      </Dialog>

      <AlertDialog.Root open={deleteTarget!==null} onOpenChange={open=>{if(!open&&!busy)setDeleteTarget(null);}}>
        <AlertDialog.Portal><AlertDialog.Backdrop className="fixed inset-0 z-50 bg-black/50"/><AlertDialog.Popup className="fixed left-1/2 top-1/2 z-50 w-full max-w-[calc(100%-2rem)] -translate-x-1/2 -translate-y-1/2 space-y-4 rounded-xl border bg-popover p-5 text-popover-foreground shadow-lg sm:max-w-md">
          <AlertDialog.Title className="text-balance text-lg font-semibold">Hapus {deleteTarget?.type==="provider"?"provider":"key"} ini?</AlertDialog.Title>
          <AlertDialog.Description className="text-pretty text-sm text-muted-foreground">{deleteTarget?.type==="provider"?`Provider ${deleteTarget.value.name} beserta key-nya tidak lagi dipilih. Anda perlu memasukkan ulang key jika menambahkannya lagi.`:`Key ${deleteTarget?.value.label??""} tidak lagi dipilih dan tidak dapat dibaca kembali.`} Permintaan yang sudah dikirim ke provider mungkin masih selesai.</AlertDialog.Description>
          {failed&&message&&<p role="alert" className="text-pretty text-sm text-destructive">{message}</p>}
          <div className="flex flex-wrap justify-end gap-2"><AlertDialog.Close render={<Button variant="outline" disabled={busy}/>}>Batal</AlertDialog.Close><Button variant="destructive" disabled={busy} onClick={()=>void remove()}>{busy?"Menghapus...":"Ya, hapus"}</Button></div>
        </AlertDialog.Popup></AlertDialog.Portal>
      </AlertDialog.Root>
    </CardContent>
  </Card>;
}

function Metric({label,value}:{label:string;value:number}){return <div className="rounded-lg border p-3"><p className="text-pretty text-xs text-muted-foreground">{label}</p><p className="mt-1 text-xl font-semibold tabular-nums">{value.toLocaleString("id-ID")}</p></div>;}
function Field({id,label,children}:{id:string;label:string;children:React.ReactNode}){return <div className="min-w-0 space-y-1.5"><Label htmlFor={id}>{label}</Label>{children}</div>;}
function PoolSummary({pool}:{pool:RoutingPool|null}){
  const status=routingPoolStatus(pool);
  return <section role="status" aria-label="Kesiapan rotasi AI" className={cn("min-w-0 space-y-3 rounded-lg border p-4",status.tone==="danger"?"border-destructive/40":status.tone==="warning"?"border-amber-500/50":status.tone==="good"?"border-primary/40":"border-border")}>
    <div className="space-y-1"><h3 className="text-balance text-sm font-semibold">{status.label}</h3><p className="text-pretty text-sm text-muted-foreground">{status.description}</p></div>
    {pool&&<>
      <dl className="grid grid-cols-2 gap-x-4 gap-y-3 text-xs sm:grid-cols-3">{([["Siap dipilih",pool.eligible_keys],["Menunggu jeda",pool.waiting_keys],["Kapasitas penuh",pool.busy_keys],["Key / akses ditolak",pool.invalid_keys],["Dijeda",pool.disabled_keys],["Model tidak cocok",pool.unsupported_keys]] as const).map(([label,value])=><div key={label}><dt className="text-pretty text-muted-foreground">{label}</dt><dd className="mt-0.5 text-base font-semibold tabular-nums">{value.toLocaleString("id-ID")}</dd></div>)}</dl>
      <p className="text-pretty text-xs text-muted-foreground">Kapasitas siap dipilih: <span className="tabular-nums">{pool.text_eligible_keys}</span> key untuk teks, <span className="tabular-nums">{pool.vision_eligible_keys}</span> key untuk gambar. Setiap permintaan tetap mengikuti batas output model.</p>
      {pool.next_retry_at?<p className="text-pretty text-xs">Dicoba kembali paling cepat: <span className="tabular-nums">{when(pool.next_retry_at)} WIB</span>. Waktu ini menandai akhir jeda percobaan, bukan kepastian kuota atau saldo pulih. Router mencoba saat ada permintaan baru.</p>:(pool.state==="limited"||pool.state==="exhausted"||pool.state==="unavailable")&&<p className="text-pretty text-xs">Belum ada waktu percobaan berikutnya yang diketahui. Periksa akun provider dan status tiap key; waktu reset kuota harian tidak ditebak.</p>}
    </>}
  </section>;
}
function KeyRow({value,providerEnabled,busy,onEdit,onToggle,onDelete,onTest}:{value:RoutingKey;providerEnabled:boolean;busy:boolean;onEdit:()=>void;onToggle:()=>void;onDelete:()=>void;onTest:()=>void}){
  const paused=!value.enabled||!providerEnabled;
  const status=routingStatus({...value,enabled:!paused});
  const observed=routingStatus({enabled:true,status:value.health_status});
  const outcome=routingLastOutcome(value.last_code);
  return <article className="space-y-3 rounded-lg bg-muted/40 p-3" aria-label={`Key ${value.label}`}>
    <div className="flex flex-wrap items-center justify-between gap-2"><div className="min-w-0"><h4 className="break-words text-balance text-sm font-medium">{value.label}</h4><p className="font-mono text-xs">{value.masked_key}</p></div><span className={cn("rounded-md border px-2 py-1 text-xs font-medium",status.tone==="danger"?"border-destructive/40 text-destructive":status.tone==="good"?"border-primary/40 text-primary":"border-border text-foreground")}>{status.label}</span></div>
    <p className="text-pretty text-xs text-muted-foreground">{status.description}</p>
    {outcome&&<p aria-label="Hasil permintaan terakhir" className="text-pretty text-xs text-foreground"><strong>{outcome.label}.</strong> {outcome.description}</p>}
    {!providerEnabled&&<p className="text-pretty text-xs text-muted-foreground">Provider dijeda. Aktifkan provider agar key ini dapat ikut dipilih kembali.</p>}
    {(paused||status.label==="Siap dicoba lagi")&&<p className="text-pretty text-xs">Status terakhir: {observed.label}.</p>}
    {value.cooldown_until&&<p className="text-pretty text-xs">Batas jeda percobaan: <span className="tabular-nums">{when(value.cooldown_until)} WIB</span>. Ini bukan kepastian kuota pulih.{paused?" Provider dan key tetap harus diaktifkan untuk menerima permintaan.":" Router memeriksa kembali saat ada permintaan baru."}</p>}
    <dl className="grid gap-x-4 gap-y-2 text-xs sm:grid-cols-3"><div><dt className="text-muted-foreground">Berjalan / kapasitas</dt><dd className="tabular-nums">{value.in_flight} / {value.max_concurrent}</dd></div><div><dt className="text-muted-foreground">Berhasil / gagal</dt><dd className="tabular-nums">{value.successes} / {value.failures}</dd></div><div><dt className="text-muted-foreground">Terakhir berhasil</dt><dd className="tabular-nums">{when(value.last_success_at)}</dd></div></dl>
    <div className="flex flex-wrap gap-2"><Button variant="outline" disabled={busy} aria-label={`Pengaturan key ${value.label}`} onClick={onEdit}>Pengaturan / ganti key</Button><Button variant="outline" disabled={busy} aria-label={`${value.enabled?"Jeda":"Aktifkan"} key ${value.label}`} onClick={onToggle}>{value.enabled?"Jeda key":"Aktifkan key"}</Button><Button variant="outline" disabled={busy} aria-label={`Uji koneksi key ${value.label}`} onClick={onTest}>Uji koneksi</Button><Button variant="destructive" disabled={busy} aria-label={`Hapus key ${value.label}`} onClick={onDelete}>Hapus key</Button></div>
  </article>;
}

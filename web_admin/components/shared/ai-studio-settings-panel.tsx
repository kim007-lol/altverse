"use client";
import {useState} from "react";
import {useMutation,useQuery,useQueryClient} from "@tanstack/react-query";
import {api} from "@/lib/api";
import {apiErrorMessage} from "@/lib/utils";
import {AI_SETTING_DEFAULTS,aiSettingsError,readAISettings,type AIStudioSettings,type AIUsage} from "@/lib/ai-studio-settings";
import {Card,CardContent,CardHeader,CardTitle,CardDescription} from "@/components/ui/card";
import {Button} from "@/components/ui/button";
import {Input} from "@/components/ui/input";
import {Label} from "@/components/ui/label";
import {AIProviderRoutingPanel} from "@/components/shared/ai-provider-routing-panel";

const budgets = [
  ["chat","Diskusi dan blueprint"], ["apply","Siapkan usulan kanvas"], ["digest","Pelajari episode / gambar"],
] as const;
class AISettingsValidationError extends Error {}
export function AIStudioSettingsPanel() {
  const qc=useQueryClient(), [draft,setDraft]=useState<AIStudioSettings|null>(null), [message,setMessage]=useState("");
  const settings=useQuery({queryKey:["admin-ai-settings"],queryFn:async()=>readAISettings((await api.get("/admin/settings")).data.data)});
  const usage=useQuery<AIUsage>({queryKey:["admin-ai-usage"],queryFn:async()=>(await api.get("/admin/ai/usage")).data.data,refetchInterval:30000,refetchIntervalInBackground:false});
  const saved=settings.data??AI_SETTING_DEFAULTS, form=draft??saved;
  const change=(key:keyof AIStudioSettings,value:number|boolean)=>{setMessage("");setDraft(current=>({...current??saved,[key]:value}));};
  const save=useMutation({mutationFn:async()=>{const error=aiSettingsError(form);if(error)throw new AISettingsValidationError(error);await api.put("/admin/settings",{settings:form});},onSuccess:()=>{setDraft(null);setMessage("Pengaturan AI tersimpan. Batas baru diperiksa oleh server pada setiap permintaan.");void qc.invalidateQueries({queryKey:["admin-ai-settings"]});void qc.invalidateQueries({queryKey:["admin-settings"]});},onError:error=>setMessage(error instanceof AISettingsValidationError?error.message:apiErrorMessage(error,"Pengaturan AI belum tersimpan. Periksa isian lalu coba lagi."))});
  return <div className="space-y-6"><AIProviderRoutingPanel/><Card>
    <CardHeader><CardTitle className="text-balance">AI Author Studio</CardTitle><CardDescription className="text-pretty">Kuota Free dan Pro, penghentian layanan, serta penggunaan token hari ini (WIB). Provider dan API key dikelola melalui panel rotasi di atas.</CardDescription></CardHeader>
    <CardContent className="space-y-5">
      {settings.isLoading?<p role="status" className="text-sm">Memuat pengaturan AI...</p>:settings.isError?<div role="alert" className="space-y-2 text-sm"><p>Pengaturan AI belum dapat dimuat.</p><Button variant="outline" onClick={()=>void settings.refetch()}>Muat ulang pengaturan AI</Button></div>:<>
        <label className="flex min-h-10 items-center gap-3 text-sm font-medium"><input type="checkbox" checked={form.ai_studio_enabled} disabled={save.isPending} onChange={event=>change("ai_studio_enabled",event.target.checked)}/>AI Author Studio aktif</label>
        <p className="text-pretty text-xs text-muted-foreground">Saat dinonaktifkan, permintaan AI dari author dihentikan. Ingatan dan ringkasan manual tetap tersedia. Uji koneksi oleh Admin tetap dapat dijalankan.</p>
        <div className="overflow-x-auto"><table className="w-full text-left text-sm"><thead><tr><th className="py-2 pr-3">Aktivitas per hari</th><th className="p-2">Author Free</th><th className="p-2">Author Pro</th></tr></thead><tbody>{budgets.map(([key,label])=><tr key={key}><th className="py-2 pr-3 text-xs font-medium">{label}</th>{["free","pro"].map(tier=>{const field=`ai_${tier}_daily_${key}_limit` as keyof AIStudioSettings;return <td key={tier} className="p-2"><Input type="number" min={0} max={10000} step={1} aria-label={`${label} ${tier==="free"?"Free":"Pro"}`} className="min-w-20 tabular-nums" value={String(form[field])} disabled={save.isPending} onChange={event=>change(field,Number(event.target.value))}/></td>;})}</tr>)}</tbody></table></div>
        <div className="grid gap-4 sm:grid-cols-3">{[["ai_max_prompt_chars","Batas karakter pesan"],["ai_vision_digest_max_images_per_episode","Maksimal gambar per episode"],["ai_max_output_tokens","Batas token output"]].map(([key,label])=><div key={key} className="space-y-1"><Label htmlFor={key}>{label}</Label><Input id={key} type="number" min={1} max={key.includes("images")?15:key.includes("tokens")?16000:10000} step={1} value={String(form[key as keyof AIStudioSettings])} disabled={save.isPending} className="tabular-nums" onChange={event=>change(key as keyof AIStudioSettings,Number(event.target.value))}/></div>)}</div>
        <Button disabled={save.isPending||draft===null} onClick={()=>save.mutate()}>{save.isPending?"Menyimpan...":"Simpan pengaturan AI"}</Button>
        {message&&<p role={save.isError?"alert":"status"} className="text-pretty text-sm">{message}</p>}
      </>}
      <section className="space-y-3 border-t pt-4" aria-label="Pemakaian AI hari ini">
        <h3 className="text-balance font-semibold">Status penyedia dan pemakaian</h3>
        {usage.isLoading?<p role="status" className="text-sm">Memuat pemakaian...</p>:usage.isError?<div role="alert" className="space-y-2 text-sm"><p>Data pemakaian belum tersedia. Angka tidak ditampilkan sampai server mengonfirmasi.</p><Button variant="outline" onClick={()=>void usage.refetch()}>Muat ulang pemakaian AI</Button></div>:usage.data?<>
          <p className="text-sm">{usage.data.configured?`Router terkonfigurasi: ${usage.data.provider||"konfigurasi server"}. Kesiapan setiap key ditampilkan pada panel rotasi.`:"Belum ada konfigurasi provider aktif. Generasi AI belum tersedia."}</p>
          <p className="text-sm tabular-nums">{usage.data.totals.requests.toLocaleString("id-ID")} permintaan · {usage.data.totals.input_tokens.toLocaleString("id-ID")} token masuk · {usage.data.totals.output_tokens.toLocaleString("id-ID")} token keluar</p>
          <div className="overflow-x-auto"><table className="w-full text-left text-xs"><thead><tr><th className="p-2">Aktivitas</th><th className="p-2">Status</th><th className="p-2">Permintaan</th><th className="p-2">Token masuk / keluar</th></tr></thead><tbody>{usage.data.rows.map((row,index)=><tr key={`${row.action}:${row.status}:${index}`}><td className="p-2">{row.action}</td><td className="p-2">{row.status}</td><td className="p-2 tabular-nums">{row.requests}</td><td className="p-2 tabular-nums">{row.input_tokens} / {row.output_tokens}</td></tr>)}</tbody></table></div>
          {!usage.data.rows.length&&<p className="text-xs text-muted-foreground">Belum ada permintaan AI hari ini.</p>}
          {usage.data.top_users.length>0&&<details><summary className="cursor-pointer py-2 text-sm">Penggunaan tertinggi hari ini</summary><ul className="space-y-2 text-xs">{usage.data.top_users.map(row=><li key={row.user_id} className="tabular-nums">User #{row.user_id}: {row.requests} permintaan, {row.input_tokens+row.output_tokens} token</li>)}</ul></details>}
        </>:null}
      </section>
    </CardContent>
  </Card></div>;
}

export type AIProviderKind="openai_compatible"|"openai_compatible_system"|"openai_responses"|"anthropic"|"gemini";
export interface RoutingKey {id:number;provider_id:number;label:string;masked_key:string;enabled:boolean;max_concurrent:number;revision:number;status:string;health_status:string;last_code?:string;status_message:string;cooldown_until:string|null;last_used_at:string|null;last_success_at:string|null;last_failure_at:string|null;consecutive_failures:number;total_requests:number;successes:number;failures:number;input_tokens:number;output_tokens:number;in_flight:number}
export interface RoutingProvider {id:number;name:string;kind:AIProviderKind;endpoint:string;model:string;enabled:boolean;supports_vision:boolean;max_output_tokens:number;timeout_seconds:number;revision:number;keys:RoutingKey[]}
export type RoutingPoolState="ready"|"degraded"|"busy"|"limited"|"exhausted"|"unavailable"|"paused"|"unconfigured";
export interface RoutingPool {state:RoutingPoolState;eligible_keys:number;waiting_keys:number;busy_keys:number;invalid_keys:number;disabled_keys:number;unsupported_keys:number;text_eligible_keys:number;vision_eligible_keys:number;next_retry_at:string|null}
export interface RoutingState {managed:boolean;configured:boolean;supported_kinds:AIProviderKind[];providers:RoutingProvider[];pool:RoutingPool|null}
export type RoutingProviderForm=Omit<RoutingProvider,"id"|"revision"|"keys">;
export interface RoutingKeyForm {label:string;api_key:string;enabled:boolean;max_concurrent:number}
export const ROUTING_PROVIDER_DEFAULTS:RoutingProviderForm={name:"",kind:"openai_compatible",endpoint:"https://api.openai.com/v1/chat/completions",model:"",enabled:true,supports_vision:true,max_output_tokens:6000,timeout_seconds:90};
export interface RoutingCommand {method:string;url:string;data?:Record<string,unknown>}
export class RoutingRequestError extends Error {status=0;}

export function secureRoutingTransport(baseURL:string,pageURL:string):boolean{
  try{
    const page=new URL(pageURL),api=new URL(baseURL,page);
    if(api.username||api.password||page.username||page.password)return false;
    if(page.protocol==="https:"&&api.protocol==="https:")return true;
    const loopback=(hostname:string)=>["localhost","127.0.0.1","[::1]"].includes(hostname);
    return page.protocol==="http:"&&api.protocol==="http:"&&loopback(page.hostname)&&loopback(api.hostname);
  }catch{return false;}
}

export const ROUTING_KINDS:Record<AIProviderKind,{label:string;endpoint:string}>={
  openai_compatible:{label:"OpenAI compatible",endpoint:"https://api.openai.com/v1/chat/completions"},
  openai_compatible_system:{label:"OpenAI compatible (system role)",endpoint:"https://api.openai.com/v1/chat/completions"},
  openai_responses:{label:"OpenAI Responses",endpoint:"https://api.openai.com/v1/responses"},
  anthropic:{label:"Anthropic",endpoint:"https://api.anthropic.com/v1/messages"},
  gemini:{label:"Google Gemini",endpoint:"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"},
};
const object=(value:unknown):Record<string,unknown>=>value!==null&&typeof value==="object"?value as Record<string,unknown>:{};
const text=(value:unknown,max:number)=>typeof value==="string"?value.slice(0,max):"";
const integer=(value:unknown,fallback=0)=>typeof value==="number"&&Number.isSafeInteger(value)&&value>=0?value:fallback;
const date=(value:unknown)=>typeof value==="string"&&value.length<=64&&Number.isFinite(Date.parse(value))?value:null;
const knownKind=(value:unknown):value is AIProviderKind=>typeof value==="string"&&Object.hasOwn(ROUTING_KINDS,value);
const knownStatuses=new Set(["unknown","ready","rate_limited","quota_exhausted","invalid","forbidden","unsupported","provider_error","unknown_result","cancelled"]);
const knownLastCodes=new Set(["unknown","ready","incomplete_output","provider_refused","rate_limited","quota_exhausted","invalid","invalid_credential","forbidden","permission_denied","unsupported","invalid_configuration","capability_mismatch","unsupported_configuration","redirect_rejected","probe_invalid_output","provider_error","connection_failed","invalid_output","unknown_result","ambiguous_result","cancelled","request_cancelled"]);
const knownPoolStates=new Set<RoutingPoolState>(["ready","degraded","busy","limited","exhausted","unavailable","paused","unconfigured"]);
const boundedKeyCount=(value:unknown)=>Math.min(200,integer(value));
function endpoint(value:unknown):string {
  if(typeof value!=="string"||value.length>512)return "";
  try {const url=new URL(value);return url.protocol==="https:"&&!url.username&&!url.password&&!url.search&&!url.hash?value:"";}catch{return "";}
}

// Whitelist the GET projection before it enters the query cache. Error bodies,
// ciphertext, API keys and provider diagnostics are deliberately not retained.
export function readRoutingState(raw:unknown):RoutingState {
  const value=object(raw);let keyCount=0;
  const providers:RoutingProvider[]=[];
  for(const item of (Array.isArray(value.providers)?value.providers:[]).slice(0,50)){
    const p=object(item);if(!integer(p.id)||!knownKind(p.kind))continue;
    const keys:RoutingKey[]=[];
    for(const row of Array.isArray(p.keys)?p.keys:[]){
      if(keyCount>=200)break;const k=object(row);if(!integer(k.id))continue;keyCount++;
      const masked=typeof k.masked_key==="string"&&/^(?:••••|\*{4})[!-~]{4}$/.test(k.masked_key)?k.masked_key:"Key tersimpan";
      const status=typeof k.status==="string"&&(knownStatuses.has(k.status)||k.status==="disabled")?k.status:"unknown",enabled=k.enabled===true;
      const last_code=typeof k.last_code==="string"&&knownLastCodes.has(k.last_code)?k.last_code:"";
      const health_status=typeof k.health_status==="string"&&knownStatuses.has(k.health_status)?k.health_status:knownStatuses.has(status)?status:"unknown";
      keys.push({id:integer(k.id),provider_id:integer(k.provider_id,integer(p.id)),label:text(k.label,80),masked_key:masked,enabled,max_concurrent:integer(k.max_concurrent,1),revision:integer(k.revision),status,health_status,last_code,status_message:routingStatus({enabled,status}).description,cooldown_until:date(k.cooldown_until),last_used_at:date(k.last_used_at),last_success_at:date(k.last_success_at),last_failure_at:date(k.last_failure_at),consecutive_failures:integer(k.consecutive_failures),total_requests:integer(k.total_requests),successes:integer(k.successes),failures:integer(k.failures),input_tokens:integer(k.input_tokens),output_tokens:integer(k.output_tokens),in_flight:integer(k.in_flight)});
    }
    providers.push({id:integer(p.id),name:text(p.name,80),kind:p.kind,endpoint:endpoint(p.endpoint),model:text(p.model,128),enabled:p.enabled===true,supports_vision:p.supports_vision===true,max_output_tokens:integer(p.max_output_tokens,6000),timeout_seconds:integer(p.timeout_seconds,90),revision:integer(p.revision),keys});
  }
  const p=object(value.pool),state=p.state as RoutingPoolState;
  // Pool reasons are fixed UI copy. Never cache a provider-supplied reason.
  const pool:RoutingPool|null=knownPoolStates.has(state)?{state,eligible_keys:boundedKeyCount(p.eligible_keys),waiting_keys:boundedKeyCount(p.waiting_keys),busy_keys:boundedKeyCount(p.busy_keys),invalid_keys:boundedKeyCount(p.invalid_keys),disabled_keys:boundedKeyCount(p.disabled_keys),unsupported_keys:boundedKeyCount(p.unsupported_keys),text_eligible_keys:boundedKeyCount(p.text_eligible_keys),vision_eligible_keys:boundedKeyCount(p.vision_eligible_keys),next_retry_at:date(p.next_retry_at)}:null;
  return {managed:value.managed===true,configured:value.configured===true,supported_kinds:(Array.isArray(value.supported_kinds)?value.supported_kinds:[]).filter(knownKind),providers,pool};
}

type RoutingStatusCopy={label:string;description:string;tone:"neutral"|"good"|"warning"|"danger"};
export function routingPoolStatus(pool:RoutingPool|null):RoutingStatusCopy {
  switch(pool?.state){
    case "ready":return {label:"Rotasi siap menerima permintaan",description:"Router dapat memilih key yang memenuhi kapasitas dan kemampuan model. Status akhir tetap mengikuti respons provider.",tone:"good"};
    case "degraded":return {label:"Fallback tetap tersedia",description:"Sebagian key belum dapat dipakai. Permintaan baru dapat dialihkan ke key lain yang siap dan mendukung kebutuhan tersebut.",tone:"warning"};
    case "busy":return {label:"Semua slot sedang dipakai",description:"Key yang dapat digunakan sedang menangani permintaan. Coba lagi setelah slot tersedia.",tone:"warning"};
    case "limited":return {label:"Semua key sedang dibatasi",description:"Key yang dapat dipulihkan terkena limit provider. Permintaan baru belum dapat dilayani sampai ada key yang bisa dipilih kembali.",tone:"warning"};
    case "exhausted":return {label:"Kuota seluruh key habis",description:"Key yang dapat dipulihkan melaporkan kuota atau saldo habis. Periksa akun provider, tambah key, atau ganti key agar permintaan dapat dilayani kembali.",tone:"danger"};
    case "unavailable":return {label:"Belum ada key yang dapat dipilih",description:"Periksa status setiap key di bawah. Pulihkan akses atau konfigurasi yang bermasalah, atau tambahkan key yang sesuai.",tone:"danger"};
    case "paused":return {label:"Rotasi dijeda",description:"Semua key atau providernya dinonaktifkan. Aktifkan provider dan key yang sesuai untuk menerima permintaan baru.",tone:"neutral"};
    case "unconfigured":return {label:"Pool Admin belum siap",description:"Belum ada key pada pool atau routing masih memakai konfigurasi server lama. Ringkasan ini belum menyatakan kesiapan konfigurasi lama.",tone:"neutral"};
    default:return {label:"Ringkasan pool belum tersedia",description:"Periksa status setiap key dan muat ulang daftar. Versi layanan ini belum memberikan ringkasan kesiapan pool.",tone:"neutral"};
  }
}

export function routingLastOutcome(code?:string):RoutingStatusCopy|null {
  if(code==="incomplete_output")return {label:"Respons terhenti",description:"Respons terakhir belum selesai dan hasil parsial tidak diterapkan. Router dapat mencoba provider lain jika masih ada waktu dan jatah percobaan.",tone:"warning"};
  if(code==="provider_refused")return {label:"Permintaan ditolak",description:"Provider menolak permintaan terakhir. Periksa instruksi sebelum mengirim permintaan baru.",tone:"warning"};
  return null;
}

export function routingStatus(value:{enabled:boolean;status:string;cooldown_until?:string|null},now=Date.now()):RoutingStatusCopy {
  if(!value.enabled)return {label:"Nonaktif",description:"Key ini tidak dipilih untuk permintaan baru.",tone:"neutral"};
  if(value.cooldown_until&&date(value.cooldown_until)&&Date.parse(value.cooldown_until)<=now&&["rate_limited","quota_exhausted","provider_error","unknown_result"].includes(value.status))return {label:"Siap dicoba lagi",description:"Jeda percobaan telah lewat. Router boleh mencoba kembali, tetapi ini belum menjamin kuota atau layanan provider sudah pulih.",tone:"neutral"};
  switch(value.status){
    case "ready":return {label:"Aktif",description:"Key siap dipilih untuk permintaan baru.",tone:"good"};
    case "rate_limited":return {label:"Limit sementara",description:"Key sedang beristirahat mengikuti batas provider. Router dapat memakai key lain yang siap.",tone:"warning"};
    case "quota_exhausted":return {label:"Kuota habis",description:"Provider melaporkan kuota atau saldo tidak mencukupi. Periksa akun provider atau ganti key.",tone:"warning"};
    case "invalid":return {label:"Key ditolak",description:"Kredensial ditolak oleh provider. Ganti key yang valid sebelum digunakan lagi.",tone:"danger"};
    case "forbidden":return {label:"Akses ditolak",description:"Key tidak memiliki izin yang diperlukan. Periksa akses model pada provider.",tone:"danger"};
    case "unsupported":return {label:"Model tidak cocok",description:"Model atau format permintaan belum didukung. Periksa konfigurasi provider.",tone:"danger"};
    case "provider_error":return {label:"Gangguan provider",description:"Layanan provider gagal merespons dengan baik. Key tidak otomatis dianggap mati.",tone:"warning"};
    case "unknown_result":return {label:"Hasil belum pasti",description:"Koneksi terputus setelah permintaan dikirim. Permintaan tersebut tidak diulang otomatis agar tidak berisiko ganda.",tone:"warning"};
    case "cancelled":return {label:"Dibatalkan",description:"Permintaan terakhir dibatalkan. Ini bukan bukti key tidak valid.",tone:"neutral"};
    default:return {label:"Belum diuji",description:"Key dapat dipilih untuk permintaan berikutnya. Status akan diperbarui dari respons provider.",tone:"neutral"};
  }
}

export function providerFormError(value:RoutingProviderForm):string {
  if(!value.name.trim()||Array.from(value.name.trim()).length>80)return "Nama provider wajib diisi, maksimal 80 karakter.";
  if(!knownKind(value.kind))return "Pilih format API yang didukung.";
  if(!value.model.trim()||Array.from(value.model).length>128)return "Nama model wajib diisi, maksimal 128 karakter.";
  if(!value.endpoint.trim()||value.endpoint.length>512)return "Endpoint wajib diisi, maksimal 512 karakter.";
  try {
    const url=new URL(value.endpoint);
    if(url.protocol!=="https:")return "Endpoint harus menggunakan HTTPS.";
    if(url.username||url.password)return "Endpoint tidak boleh memuat kredensial.";
    if(url.search||url.hash)return "Endpoint tidak boleh memuat query, API key, atau fragmen.";
  }catch{return "Format endpoint belum valid. Masukkan URL HTTPS lengkap.";}
  if(!Number.isSafeInteger(value.max_output_tokens)||value.max_output_tokens<64||value.max_output_tokens>16000)return "Batas output harus berupa bilangan bulat antara 64 dan 16.000 token.";
  if(!Number.isSafeInteger(value.timeout_seconds)||value.timeout_seconds<10||value.timeout_seconds>120)return "Waktu tunggu harus berupa bilangan bulat antara 10 dan 120 detik.";
  return "";
}
export function keyFormError(value:RoutingKeyForm,replacing:boolean):string {
  if(!value.label.trim()||Array.from(value.label).length>80)return "Label key wajib diisi, maksimal 80 karakter.";
  if(!replacing&&!value.api_key.trim())return "API key wajib diisi.";
  if(/[\x00-\x20\x7f]/.test(value.api_key))return "API key tidak boleh memuat spasi atau baris baru.";
  if(value.api_key&&value.api_key.length<8)return "API key minimal 8 karakter. Periksa kembali key yang disalin.";
  if(value.api_key.length>4096)return "API key maksimal 4.096 karakter.";
  if(!Number.isSafeInteger(value.max_concurrent)||value.max_concurrent<1||value.max_concurrent>16)return "Permintaan bersamaan harus antara 1 dan 16.";
  return "";
}

export function routingFailure(error:unknown):RoutingRequestError {
  const status=integer(object(object(error).response).status);
  const messages:Record<number,string>={400:"Isian belum valid. Periksa nama, model, endpoint, dan batas yang dimasukkan.",401:"Sesi Admin sudah berakhir. Masuk kembali untuk melanjutkan.",403:"Akun ini tidak memiliki izin mengelola provider AI.",404:"Provider atau key tidak ditemukan. Muat ulang daftar.",409:"Konfigurasi sudah berubah. Tutup form lalu buka kembali dari daftar terbaru sebelum mencoba lagi.",422:"Isian belum dapat disimpan. Periksa nama, model, endpoint, dan batas yang dimasukkan.",426:"Gunakan HTTPS untuk halaman Admin dan endpoint API sebelum mengelola secret provider.",429:"Terlalu banyak percobaan. Tunggu sebentar sebelum mencoba lagi.",503:"Pengelolaan provider belum tersedia. Periksa kesiapan layanan dan kunci enkripsi server."};
  const result=new RoutingRequestError(messages[status]??"Permintaan belum berhasil. Periksa koneksi lalu muat ulang daftar sebelum mencoba lagi.");
  result.status=status;return result;
}
function discardTransport(value:unknown){
  const row=object(value),config=object(row.config),response=object(row.response);
  // Axios errors otherwise retain the original JSON request containing api_key.
  try {config.data=undefined;row.data=undefined;row.request=undefined;response.data=undefined;object(response.config).data=undefined;}catch{/* Foreign immutable transports are not retained or rethrown. */}
}
export async function routingWrite(send:(command:RoutingCommand)=>Promise<unknown>,command:RoutingCommand):Promise<void>{
  try {discardTransport(await send(command));}
  catch(error){const safe=routingFailure(error);if(safe.status===409&&command.url.endsWith("/test"))safe.message="Key sedang dipakai, baru saja diuji, atau konfigurasinya berubah. Tunggu beberapa detik lalu muat ulang daftar.";else if(safe.status===409&&command.url.includes("/keys"))safe.message="Key sudah terdaftar atau konfigurasinya berubah. Tutup form dan periksa daftar terbaru sebelum mencoba key lain.";discardTransport(error);throw safe;}
  finally {if(command.data&&"api_key" in command.data)command.data.api_key="";command.data=undefined;}
}

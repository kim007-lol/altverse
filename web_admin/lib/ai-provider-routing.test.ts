import test from "node:test";
import assert from "node:assert/strict";
import {readRoutingState, routingStatus, providerFormError, keyFormError, routingFailure, routingWrite, secureRoutingTransport, ROUTING_PROVIDER_DEFAULTS} from "./ai-provider-routing.ts";
import * as routing from "./ai-provider-routing.ts";

test("last outcome is whitelisted and does not turn incomplete or refused output into success",()=>{
  for(const code of ["incomplete_output","provider_refused"]){
    const key=readRoutingState({providers:[{id:1,kind:"openai_compatible",keys:[{id:2,enabled:true,status:"ready",health_status:"ready",last_code:code}]}]}).providers[0].keys[0];
    assert.equal(key.status,"ready");assert.equal(key.health_status,"ready");assert.equal(key.last_code,code);
    assert.equal(routingStatus(key).description.includes("berhasil"),false);
    const outcome=routing.routingLastOutcome(key.last_code);
    assert.ok(outcome);assert.equal(outcome.tone,"warning");
    if(code==="incomplete_output"){
      assert.match(outcome.description,/hasil parsial tidak diterapkan/);
      assert.match(outcome.description,/jika masih ada waktu dan jatah percobaan/);
      assert.equal(outcome.description.includes("tidak diulang otomatis"),false);
    }
  }
  const state=readRoutingState({providers:[{id:1,kind:"openai_compatible",keys:[{id:2,last_code:"secret-provider-detail"}]}]});
  assert.equal(state.providers[0].keys[0].last_code,"");
  assert.equal(JSON.stringify(state).includes("secret-provider-detail"),false);
  assert.equal(routing.routingLastOutcome("secret-provider-detail"),null);
});

test("Responses protocol is available without accepting unknown provider formats",()=>{
  const kind="openai_responses";
  const state=readRoutingState({supported_kinds:[kind,"unknown"],providers:[{id:1,kind,endpoint:"https://api.openai.com/v1/responses",keys:[]}]});
  assert.deepEqual(state.supported_kinds,[kind]);
  assert.equal(state.providers[0]?.kind,kind);
  assert.equal(routing.ROUTING_KINDS[kind as keyof typeof routing.ROUTING_KINDS]?.endpoint,"https://api.openai.com/v1/responses");
});

test("legacy system role is an explicit selectable protocol with the Chat Completions endpoint",()=>{
  const kind="openai_compatible_system";
  const state=readRoutingState({supported_kinds:[kind],providers:[{id:1,kind,endpoint:"https://api.openai.com/v1/chat/completions",keys:[]}]});
  assert.deepEqual(state.supported_kinds,[kind]);
  assert.equal(state.providers[0]?.kind,kind);
  assert.equal(routing.ROUTING_KINDS[kind as keyof typeof routing.ROUTING_KINDS]?.endpoint,"https://api.openai.com/v1/chat/completions");
  assert.equal(ROUTING_PROVIDER_DEFAULTS.kind,"openai_compatible");
});

test("pool projection whitelists state and counts without retaining arbitrary reasons or diagnostics",()=>{
  const secret="sk-pool-diagnostic-must-not-be-retained";
  const state=readRoutingState({managed:true,pool:{state:"limited",reason:secret,eligible_keys:0,waiting_keys:2,busy_keys:0,invalid_keys:1,disabled_keys:0,unsupported_keys:0,text_eligible_keys:0,vision_eligible_keys:0,next_retry_at:"2026-11-20T10:00:00Z",api_key:secret}});
  assert.deepEqual(state.pool,{state:"limited",eligible_keys:0,waiting_keys:2,busy_keys:0,invalid_keys:1,disabled_keys:0,unsupported_keys:0,text_eligible_keys:0,vision_eligible_keys:0,next_retry_at:"2026-11-20T10:00:00Z"});
  assert.equal(JSON.stringify(state).includes(secret),false);
});

test("missing and invalid pool snapshots do not invent readiness or unsafe retry timestamps",()=>{
  assert.equal(readRoutingState({}).pool,null);
  assert.equal(readRoutingState({pool:{state:"provider-secret"}}).pool,null);
  const pool=readRoutingState({pool:{state:"ready",eligible_keys:999999,waiting_keys:-1,busy_keys:2.5,next_retry_at:"secret-date"}}).pool;
  assert.equal(pool?.eligible_keys,200);
  assert.equal(pool?.waiting_keys,0);
  assert.equal(pool?.busy_keys,0);
  assert.equal(pool?.next_retry_at,null);
});

test("paused key retains only sanitized observed health independently of its disabled status",()=>{
  const keys=readRoutingState({providers:[{id:1,kind:"openai_compatible",keys:[{id:1,enabled:false,status:"disabled",health_status:"quota_exhausted"},{id:2,enabled:false,status:"disabled",health_status:"secret-provider-response"},{id:3,enabled:false,status:"rate_limited"}]}]}).providers[0].keys;
  assert.equal(keys[0].status,"disabled");
  assert.equal(keys[0].health_status,"quota_exhausted");
  assert.equal(keys[1].health_status,"unknown");
  assert.equal(keys[2].health_status,"rate_limited");
  assert.equal(JSON.stringify(keys).includes("secret-provider-response"),false);
});

test("elapsed cooldown is a retry opportunity and does not claim confirmed provider recovery",()=>{
  const value={enabled:true,status:"quota_exhausted",cooldown_until:"2026-11-20T09:00:00Z"};
  const status=routingStatus(value,Date.parse("2026-11-20T09:01:00Z"));
  assert.equal(status.label,"Siap dicoba lagi");
  assert.match(status.description,/belum menjamin kuota/);
  assert.equal(routingStatus({...value,status:"invalid"},Date.parse("2026-11-20T09:01:00Z")).label,"Key ditolak");
});

test("pool summaries clearly distinguish fallback availability and exhaustion without promising reset",()=>{
  assert.equal(typeof routing.routingPoolStatus,"function");
  const pool=readRoutingState({pool:{state:"limited",waiting_keys:2}}).pool;
  assert.equal(routing.routingPoolStatus(pool).label,"Semua key sedang dibatasi");
  assert.match(routing.routingPoolStatus(pool).description,/belum dapat/);
  assert.equal(routing.routingPoolStatus({...pool!,state:"exhausted"}).label,"Kuota seluruh key habis");
  assert.equal(routing.routingPoolStatus({...pool!,state:"degraded",eligible_keys:1}).label,"Fallback tetap tersedia");
  assert.equal(routing.routingPoolStatus({...pool!,state:"busy"}).label,"Semua slot sedang dipakai");
  assert.equal(routing.routingPoolStatus({...pool!,state:"paused"}).label,"Rotasi dijeda");
  assert.equal(routing.routingPoolStatus({...pool!,state:"unavailable"}).label,"Belum ada key yang dapat dipilih");
  assert.equal(routing.routingPoolStatus(null).label,"Ringkasan pool belum tersedia");
});

test("routing responses keep an explicit safe whitelist and never retain provider error text", () => {
  const secret = "sk-secret-must-not-be-retained";
  const state = readRoutingState({managed:true,configured:true,supported_kinds:["openai_compatible","evil"],api_key:secret,providers:[{id:1,name:"Provider A",kind:"openai_compatible",endpoint:"https://api.example.test/v1/chat/completions",model:"story-model",enabled:true,supports_vision:true,max_output_tokens:6000,timeout_seconds:90,revision:1,secret,keys:[{id:2,provider_id:1,label:"Utama",masked_key:"••••ABCD",enabled:true,revision:1,status:"invalid",status_message:secret,api_key:secret,ciphertext:secret,max_concurrent:2}]}]});
  assert.equal(state.providers[0].keys[0].masked_key,"••••ABCD");
  assert.deepEqual(state.supported_kinds,["openai_compatible"]);
  assert.equal(JSON.stringify(state).includes(secret),false);
  assert.equal("api_key" in state.providers[0].keys[0],false);
});

test("malformed mask and credential-bearing endpoints never become displayed key material", () => {
  const state=readRoutingState({providers:[{id:1,kind:"openai_compatible",endpoint:"https://host.test/path?api_key=topsecret",keys:[{id:1,masked_key:"full-secret-value",status:"ready"}]}]});
  assert.equal(state.providers[0].endpoint,"");
  assert.equal(state.providers[0].keys[0].masked_key,"Key tersimpan");
});

test("unknown health values are discarded instead of retaining raw provider diagnostics", () => {
  const secret="sk-provider-diagnostic-secret";
  const state=readRoutingState({providers:[{id:1,kind:"openai_compatible",keys:[{id:1,status:secret,enabled:true,masked_key:"••••ABCD"}]}]});
  assert.equal(state.providers[0].keys[0].status,"unknown");
  assert.equal(JSON.stringify(state).includes(secret),false);
});

test("status labels distinguish temporary limits, invalid credentials and ambiguous provider failures", () => {
  assert.equal(routingStatus({enabled:true,status:"rate_limited"}).label,"Limit sementara");
  assert.equal(routingStatus({enabled:true,status:"quota_exhausted"}).label,"Kuota habis");
  assert.equal(routingStatus({enabled:true,status:"invalid"}).label,"Key ditolak");
  assert.equal(routingStatus({enabled:true,status:"unknown_result"}).label,"Hasil belum pasti");
  assert.equal(routingStatus({enabled:false,status:"ready"}).label,"Nonaktif");
  assert.equal(routingStatus({enabled:true,status:"unknown"}).label,"Belum diuji");
});

test("provider forms validate protocol, safe HTTPS endpoint and integer processing bounds", () => {
  const form={...ROUTING_PROVIDER_DEFAULTS,name:"Provider",model:"story-model"};
  assert.equal(providerFormError(form),"");
  assert.match(providerFormError({...form,endpoint:"http://169.254.169.254/latest"}),/HTTPS/);
  assert.match(providerFormError({...form,endpoint:"https://user:password@api.test/"}),/kredensial/);
  assert.match(providerFormError({...form,endpoint:"https://api.test/?key=secret"}),/query/);
  assert.match(providerFormError({...form,max_output_tokens:63}),/64/);
  assert.match(providerFormError({...form,timeout_seconds:121}),/120/);
  assert.match(providerFormError({...form,name:" "}),/Nama/);
});

test("key replacement may retain an existing key but create requires one", () => {
  assert.match(keyFormError({label:"Utama",api_key:"",enabled:true,max_concurrent:2},false),/API key/);
  assert.equal(keyFormError({label:"Utama",api_key:"",enabled:true,max_concurrent:2},true),"");
  assert.match(keyFormError({label:"Utama",api_key:"key\nheader",enabled:true,max_concurrent:2},false),/baris/);
  assert.match(keyFormError({label:"Utama",api_key:"short",enabled:true,max_concurrent:2},false),/8/);
  assert.match(keyFormError({label:"Utama",api_key:"test-value",enabled:true,max_concurrent:17},false),/16/);
});

test("safe errors preserve actionable conflicts without retaining Axios requests, raw bodies or causes", () => {
  const secret="sk-private-error-value";
  const original={message:secret,config:{data:secret,headers:{Authorization:"Bearer admin-token"}},request:{body:secret},response:{status:409,data:{message:secret,errors:{api_key:secret}}}};
  const safe=routingFailure(original);
  assert.equal(safe.status,409);
  assert.match(safe.message,/berubah/);
  assert.equal(JSON.stringify(safe).includes(secret),false);
  assert.equal("config" in safe,false);
  assert.equal("cause" in safe,false);
});

test("secret writes discard their response and erase retained request/error payload references", async () => {
  const secret="sk-private-write-value";
  const body={api_key:secret,label:"Utama"};
  const command={method:"POST",url:"/admin/ai/providers/1/keys",data:body};
  const response={config:{data:JSON.stringify(body)},data:{api_key:secret},request:{responseText:secret}};
  await routingWrite(async value=>{assert.equal(value.data?.api_key,secret);return response;},command);
  assert.equal(body.api_key,"");
  assert.equal(command.data,undefined);
  assert.equal(response.config.data,undefined);
  assert.equal(response.data,undefined);
  const failed={config:{data:secret},response:{status:422,data:{message:secret}}};
  await assert.rejects(routingWrite(async()=>{throw failed;},{method:"PUT",url:"/admin/ai/keys/1",data:{api_key:secret}}),error=>error instanceof Error&&!error.message.includes(secret));
  assert.equal(failed.config.data,undefined);
});

test("secret entry requires HTTPS in production while allowing explicit loopback development",()=>{
  assert.equal(secureRoutingTransport("https://api.example.test/api/v1","https://admin.example.test/dashboard"),true);
  assert.equal(secureRoutingTransport("http://127.0.0.1:8080/api/v1","http://localhost:3308/dashboard"),true);
  assert.equal(secureRoutingTransport("http://api.example.test/api/v1","http://admin.example.test/dashboard"),false);
  assert.equal(secureRoutingTransport("http://127.0.0.1:8080/api/v1","https://admin.example.test/dashboard"),false);
  assert.equal(secureRoutingTransport("https://api.example.test/api/v1","http://admin.example.test/dashboard"),false);
  assert.equal(secureRoutingTransport("https://user:key@api.example.test/api/v1","https://admin.example.test/dashboard"),false);
});

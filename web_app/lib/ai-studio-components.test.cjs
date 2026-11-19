const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const ts=require('typescript');
const root=path.resolve(__dirname,'..');
const fixture=JSON.parse(fs.readFileSync(path.join(root,'../contracts/ai-studio-fixture.json'),'utf8'));
const clone=value=>JSON.parse(JSON.stringify(value));
function compile(file,modules,timers={}) {
  const exports={};const code=ts.transpileModule(fs.readFileSync(path.join(root,file),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,esModuleInterop:true}}).outputText;
  new Function('require','exports','setTimeout','clearTimeout',code)(name=>{assert.ok(name in modules,`Unknown dependency ${name}`);return modules[name];},exports,timers.setTimeout||setTimeout,timers.clearTimeout||clearTimeout);
  return exports;
}
const nodes=tree=>!tree||typeof tree!=='object'?[]:Array.isArray(tree)?tree.flatMap(nodes):[tree,...nodes(tree.props?.children)];
const text=tree=>typeof tree==='string'||typeof tree==='number'?String(tree):!tree?'':Array.isArray(tree)?tree.map(text).join(''):text(tree.props?.children);
function button(tree,label){const node=nodes(tree).find(node=>node.type==='button'&&(text(node)===label||node.props['aria-label']===label));assert.ok(node,`Missing button ${label}`);return node.props;}
function field(tree,label){const wrapper=nodes(tree).find(node=>node.type==='label'&&text(node).startsWith(label));assert.ok(wrapper,`Missing field ${label}`);const input=nodes(wrapper).find(node=>['input','textarea','select'].includes(node.type));assert.ok(input);return input.props;}
const flush=()=>new Promise(setImmediate);
function harness(initial=fixture,overrides={}){
  let state=clone(initial),cursor=0,mounting=true;const slots=[],effects=[],cleanups=[],calls=[];
  const react={useState(initial){const i=cursor++;if(!(i in slots))slots[i]=typeof initial==='function'?initial():initial;return[slots[i],next=>{slots[i]=typeof next==='function'?next(slots[i]):next;}];},useRef(initial){const i=cursor++;if(!(i in slots))slots[i]={current:initial};return slots[i];},useEffect(effect){if(mounting)effects.push(effect);}};
  const jsx=(type,props)=>({type,props});
  class AIStudioError extends Error{constructor(code,message){super(message||code);this.code=code;}}
  const services={AIStudioError,getAIState:async()=>clone(state),getAIMemory:async()=>clone(state.memory),saveAIMemory:async(...args)=>{calls.push(['memory',...args]);return{memory:state.memory};},
    saveAIBlueprint:async(id,revision,blueprint)=>{calls.push(['blueprint',id,revision,clone(blueprint)]);state.session.blueprint=clone(blueprint);state.session.blueprint.revision=(state.session.blueprint.revision||0)+1;state.session.revision++;state.session.proposal=null;},
    startAIJob:async(id,action,body)=>{calls.push(['start',id,action,clone(body)]);state.session.revision++;if(action==='chat'&&body.intent==='blueprint')state.session.blueprint={title:'Panggilan',summary:'Lanjut dari telepon',approved:false,beats:[{id:'b1',title:'Telepon',description:'Laras menjawab telepon.',type:'chat',character_keys:['laras']}]};if(action==='prepare')state.session.proposal={id:'p1',summary:'Satu adegan telepon',kind:'modern',content:{scenes:[{id:'new',type:'chat',text:'Halo, siapa ini?'}]},target:{insert_mode:'replace_empty'}};return{id:'j1',action,status:'queued'};},
    waitForAIJob:async(id,job,signal,onUpdate)=>{const finished={...job,status:'succeeded',result:{quick_chips:['Jawab telepon']}};onUpdate(finished);return finished;},cancelAIJob:async()=>({id:'j1',action:'chat',status:'cancelled'}),
    applyAIProposal:async(id,body)=>{calls.push(['apply',id,clone(body)]);state.canvas.fingerprint='after-apply';state.canvas.revision++;state.session.last_apply={id:'undo1',can_undo:true};state.session.proposal=null;return{applied:true,undo_id:'undo1',state:clone(state)};},
    undoAIProposal:async(id,body)=>{calls.push(['undo',id,clone(body)]);state.canvas.fingerprint='after-undo';state.session.last_apply=null;return{undone:true,state:clone(state)};},
    saveAIRecap:async(id,body)=>{calls.push(['recap',id,clone(body)]);state.memory.revision++;return{memory:clone(state.memory)};},uploadAIAttachment:async(id,file,requestId)=>{calls.push(['attachment',id,file.name,requestId]);return{id:'private-image',mime:file.type,expires_at:'2026-11-20T00:00:00Z'};},...overrides};
  const modules={react,'react/jsx-runtime':{jsx,jsxs:jsx,Fragment:'fragment'},'next/link':{__esModule:true,default:'Link'},'lucide-react':new Proxy({},{get:(_,name)=>String(name)}),'@/lib/cn':{cn:(...values)=>values.filter(Boolean).join(' ')},'@/lib/theme-store':{useThemeStore:select=>select({tokens:{}})},'@/lib/auth-store':{useAuthStore:()=>({user:{id:9},isInitialized:true})},'@/lib/ai-studio-client':services};
  modules['@/lib/ai-studio-logic']=compile('lib/ai-studio-logic.ts',{});
  const {AIStoryPartner}=compile('components/studio/ai/ai-story-partner.tsx',modules);
  return{calls,services,get state(){return state;},render(props){cursor=0;const tree=AIStoryPartner(props);mounting=false;return tree;},async mount(props){this.render(props);for(const effect of effects){const cleanup=effect();if(cleanup)cleanups.push(cleanup);}await flush();},async open(props){await this.mount(props);button(this.render(props),props.mode==='external'||props.mode==='photo'?'Ringkasan & ingatan AI':'Teman AI').onClick();await flush();return this.render(props);},unmount(){cleanups.forEach(fn=>fn());}};
}
test('unconfigured AI keeps manual memory accessible and cannot fabricate a chat job',async()=>{
  const state=clone(fixture);state.capabilities.configured=false;
  const h=harness(state),props={episodeId:103,seriesId:10,mode:'modern'};
  let tree=await h.open(props);assert.match(text(tree),/belum diaktifkan/);assert.equal(button(tree,'Kirim ide').disabled,true);
  await button(tree,'Kirim ide').onClick();await flush();assert.equal(h.calls.length,0);
  button(tree,'Ingatan seri').onClick();tree=h.render(props);const memory=nodes(tree).find(node=>typeof node.type==='function'&&node.type.name==='MemoryEditor');assert.ok(memory);assert.equal(memory.props.disabled,false);
});
test('blueprint requires explicit approval, real proposal review and server CAS before adopting a draft',async()=>{
  const h=harness();let saves=0,adopts=0,dirty=false;
  const props={episodeId:103,seriesId:10,mode:'modern',beforeAI:async()=>{saves++;return true;},adoptAfterAI:async()=>{adopts++;return true;},hasLocalChanges:()=>dirty};
  let tree=await h.open(props);button(tree,'Susun blueprint').onClick();await flush();tree=h.render(props);
  assert.equal(h.calls[0][3].intent,'blueprint');assert.equal(h.state.session.blueprint.approved,false);assert.equal(button(tree,'Siapkan usulan kanvas').disabled,true);
  button(tree,'Setujui blueprint').onClick();await flush();tree=h.render(props);assert.equal(h.calls[1][0],'blueprint');assert.equal(h.calls[1][3].approved,true);
  button(tree,'Siapkan usulan kanvas').onClick();await flush();tree=h.render(props);assert.ok(text(tree).includes('Halo, siapa ini?'));
  assert.equal(button(tree,'Terapkan usulan ke draf').disabled,true);button(tree,'Terapkan usulan ke draf').onClick();await flush();assert.equal(h.calls.filter(call=>call[0]==='apply').length,0);
  const review=nodes(tree).find(node=>node.type==='input'&&node.props.type==='checkbox');assert.equal(review.props.checked,false);review.props.onChange({target:{checked:true}});
  dirty=true;button(h.render(props),'Terapkan usulan ke draf').onClick();await flush();assert.equal(adopts,0);assert.match(text(h.render(props)),/Draf di editor berubah/);
  dirty=false;button(h.render(props),'Terapkan usulan ke draf').onClick();await flush();tree=h.render(props);
  assert.equal(adopts,1);const applied=h.calls.find(call=>call[0]==='apply')[2];assert.equal(applied.expected_canvas_fingerprint,'fixture-canvas-v1');assert.equal(applied.proposal_id,'p1');assert.ok(applied.request_id);assert.equal(saves,2);
  button(tree,'Batalkan perubahan AI terakhir').onClick();await flush();assert.equal(h.calls.find(call=>call[0]==='undo')[2].expected_canvas_fingerprint,'after-apply');assert.equal(adopts,2);
});
test('external bridge can confirm a manual source recap without a provider or converting the episode',async()=>{
  const state=clone(fixture);state.capabilities.configured=false;state.capabilities.can_apply=false;state.episode.modern_source_type='external_link';
  const h=harness(state),props={episodeId:103,seriesId:10,mode:'external'};
  let tree=await h.open(props);field(tree,'Ringkasan / naskah episode').onChange({target:{value:'Laras menerima panggilan misterius.'}});field(h.render(props),'Berhenti pada adegan atau kalimat apa?').onChange({target:{value:'Telepon berdering.'}});
  button(h.render(props),'Konfirmasi ringkasan ini').onClick();await flush();const body=h.calls.find(call=>call[0]==='recap')[2];assert.equal(body.source_episode_id,103);assert.equal(body.expected_source_hash,'fixture-canvas-v1');assert.equal(body.confirmed,true);assert.equal(body.quality,'manual');assert.equal(h.calls.some(call=>['apply','start'].includes(call[0])),false);
});
test('photo management keeps existing pages and offers a clear native Classic continuation',async()=>{
  const h=harness(),props={episodeId:103,seriesId:10,mode:'photo'};
  const tree=await h.open(props);
  assert.equal(nodes(tree).some(node=>node.type==='button'&&['Kirim ide','Blueprint','Terapkan usulan ke draf'].includes(text(node))),false);
  const link=nodes(tree).find(node=>node.type==='Link'&&text(node)==='Lanjutkan di Studio Classic');
  assert.equal(link.props.href,'/author/episodes/103/classic-studio?seriesId=10');
  assert.equal(h.calls.length,0);
});
test('a network retry reuses the same generation request_id',async()=>{
  const h=harness(),props={episodeId:103,seriesId:10,mode:'modern'};let attempts=0;
  const original=h.services.startAIJob;h.services.startAIJob=async(...args)=>{attempts++;if(attempts===1){h.calls.push(['network-attempt',clone(args[2])]);throw new Error('offline');}return original(...args);};
  let tree=await h.open(props);field(tree,'Ide atau arahanmu').onChange({target:{value:'Lanjutkan dari panggilan.'}});
  button(h.render(props),'Kirim ide').onClick();await flush();button(h.render(props),'Kirim ide').onClick();await flush();
  assert.equal(h.calls.find(call=>call[0]==='network-attempt')[1].request_id,h.calls.find(call=>call[0]==='start')[3].request_id);
});
test('Modern append requires an explicit choice branch before preparing a proposal',async()=>{
  const state=clone(fixture);state.canvas.is_empty=false;state.canvas.anchors=[{id:'fork',title:'Pilih jawaban',choices:[{index:0,label:'Jawab telepon'},{index:1,label:'Abaikan'}]}];state.session.blueprint=clone(fixture.blueprint);
  const h=harness(state),props={episodeId:103,seriesId:10,mode:'modern'};
  let tree=await h.open(props);button(tree,'Blueprint').onClick();tree=h.render(props);
  assert.equal(button(tree,'Siapkan usulan kanvas').disabled,true);
  assert.match(text(tree),/dan cabang yang akan dilanjutkan/);
  field(tree,'Pilihan cabang').onChange({target:{value:'1'}});
  tree=h.render(props);assert.equal(button(tree,'Siapkan usulan kanvas').disabled,false);
  button(tree,'Siapkan usulan kanvas').onClick();await flush();const body=h.calls.find(call=>call[0]==='start')[3];assert.equal(body.anchor_scene_id,'fork');assert.equal(body.anchor_choice_index,1);
});
test('late blueprint and attachment completions cannot act on another episode',async()=>{
  const state=clone(fixture);state.session.blueprint=clone(fixture.blueprint);
  let complete,reads=0;
  const h=harness(state,{saveAIBlueprint:()=>new Promise(resolve=>{complete=resolve;})}),props={episodeId:103,seriesId:10,mode:'modern'};
  const original=h.services.getAIState;h.services.getAIState=async()=>{reads++;return original();};
  let tree=await h.open(props);button(tree,'Blueprint').onClick();tree=h.render(props);button(tree,'Simpan blueprint').onClick();await flush();
  h.render({...props,episodeId:104});complete();await flush();assert.equal(reads,1);
  const attachments=harness(fixture,{uploadAIAttachment:()=>new Promise(resolve=>{complete=resolve;})}),external={...props,mode:'external'};
  tree=await attachments.open(external);button(tree,'Screenshot / pindai gambar').onClick();tree=attachments.render(external);
  nodes(tree).find(node=>node.type==='input'&&node.props.type==='file').props.onChange({target:{files:[new File(['png'],'private.png',{type:'image/png'})]}});
  button(attachments.render(external),'Pelajari gambar / sumber episode').onClick();await flush();
  attachments.render({...external,episodeId:104});complete({id:'private-attachment'});await flush();assert.equal(attachments.calls.some(call=>call[0]==='start'),false);
});
test('an existing job resumes polling and can be cancelled without starting a duplicate job',async()=>{
  const state=clone(fixture);state.session.active_job={id:'existing',action:'chat',status:'running'};
  let observedSignal;
  const h=harness(state,{waitForAIJob:(_id,_job,signal)=>new Promise((_resolve,reject)=>{observedSignal=signal;signal.addEventListener('abort',()=>reject(new DOMException('Aborted','AbortError')),{once:true});})}),props={episodeId:103,seriesId:10,mode:'modern'};
  let tree=await h.open(props);button(tree,'Lanjutkan menunggu permintaan aktif').onClick();await flush();tree=h.render(props);
  button(tree,'Batalkan permintaan').onClick();await flush();tree=h.render(props);
  assert.equal(observedSignal.aborted,true);assert.match(text(tree),/Permintaan dibatalkan/);assert.equal(h.calls.some(call=>call[0]==='start'),false);
  assert.equal(button(tree,'Tutup AI').disabled,false);
});
test('bounded context coverage warnings remain visible after a completed AI request',async()=>{
  const warning='Sebagian percakapan lama tidak disertakan. Periksa kembali kesinambungan cerita.';
  const h=harness(fixture,{waitForAIJob:async(_id,job,_signal,onUpdate)=>{const done={...job,status:'succeeded',result:{context_coverage:{recent_messages_included:10,older_messages_omitted:2,earlier_episodes_included:3,earlier_episodes_omitted:1,warnings:[warning]}}};onUpdate(done);return done;}}),props={episodeId:103,seriesId:10,mode:'modern'};
  let tree=await h.open(props);field(tree,'Ide atau arahanmu').onChange({target:{value:'Lanjutkan.'}});button(h.render(props),'Kirim ide').onClick();await flush();tree=h.render(props);
  const coverage=nodes(tree).find(node=>node.props?.['aria-label']==='Cakupan konteks AI');assert.ok(coverage);assert.match(text(coverage),/Sebagian percakapan lama/);
});
test('provider suggestions do not duplicate the dedicated blueprint action',async()=>{
  const h=harness(fixture,{waitForAIJob:async(_id,job,_signal,onUpdate)=>{const done={...job,status:'succeeded',result:{quick_chips:['Susun blueprint','Lanjutkan konflik']}};onUpdate(done);return done;}}),props={episodeId:103,seriesId:10,mode:'modern'};
  let tree=await h.open(props);field(tree,'Ide atau arahanmu').onChange({target:{value:'Mulai diskusi.'}});button(h.render(props),'Kirim ide').onClick();await flush();tree=h.render(props);
  assert.equal(nodes(tree).filter(node=>node.type==='button'&&text(node)==='Susun blueprint').length,1);
  assert.ok(button(tree,'Lanjutkan konflik'));
});
test('retrying a digest reuses successful private uploads and the same generation intent',async()=>{
  const h=harness(),props={episodeId:103,seriesId:10,mode:'external'};let attempts=0;
  const original=h.services.startAIJob;
  h.services.startAIJob=async(...args)=>{h.calls.push(['digest-attempt',clone(args[2])]);if(++attempts===1)throw new Error('offline');return original(...args);};
  h.services.uploadAIAttachment=async(_id,file,requestId)=>{h.calls.push(['attachment',file.name,requestId]);return{id:'retained-private-id',mime:file.type,expires_at:new Date(Date.now()+3600000).toISOString()};};
  let tree=await h.open(props);button(tree,'Screenshot / pindai gambar').onClick();tree=h.render(props);
  nodes(tree).find(node=>node.type==='input'&&node.props.type==='file').props.onChange({target:{files:[new File(['png'],'private.png',{type:'image/png'})]}});
  button(h.render(props),'Pelajari gambar / sumber episode').onClick();await flush();button(h.render(props),'Pelajari gambar / sumber episode').onClick();await flush();
  assert.equal(h.calls.filter(call=>call[0]==='attachment').length,1);
  const bodies=h.calls.filter(call=>call[0]==='digest-attempt').map(call=>call[1]);assert.equal(bodies.length,2);assert.deepEqual(bodies[0].attachment_ids,['retained-private-id']);assert.equal(bodies[0].request_id,bodies[1].request_id);
});
test('AI transport uses owned private attachments, uncached job reads and safe typed errors',async()=>{
  const calls=[],delays=[];let jobReads=0;
  const logic=compile('lib/ai-studio-logic.ts',{});
  const modules={'./ai-studio-logic':logic,'@/lib/api-client':{
    apiGet:async(...args)=>{calls.push(['GET',...args]);return{success:true,data:{job:{id:'j',action:'chat',status:++jobReads===1?'running':'succeeded'}}};},
    apiPost:async(...args)=>{calls.push(['POST',...args]);return{success:true,data:{attachment:{id:'opaque-private',mime:'image/png',expires_at:'tomorrow'}}};},apiPut:async()=>{},apiPatch:async()=>{},apiDelete:async()=>{},
  }};
  const client=compile('lib/ai-studio-client.ts',modules,{setTimeout:(fn,ms)=>{delays.push(ms);queueMicrotask(fn);return 1;},clearTimeout:()=>{}});
  const file=new File(['png'],'last.png',{type:'image/png'});const attachment=await client.uploadAIAttachment(103,file,'same-intent');assert.equal(attachment.id,'opaque-private');assert.equal(calls[0][1],'author/episodes/103/ai/attachments');assert.equal(calls[0][2].get('request_id'),'same-intent');assert.equal(calls[0][2].get('file').name,'last.png');
  const finished=await client.waitForAIJob(103,{id:'j',action:'chat',status:'queued'},new AbortController().signal,()=>{});assert.equal(finished.status,'succeeded');assert.equal(jobReads,2);assert.ok(calls.filter(call=>call[0]==='GET').every(call=>call[3].forceRefresh&&call[3].allowStaleFallback===false));
  assert.deepEqual(delays,[2000,2000],'long AI jobs must leave API budget for author actions');
  const aborted=new AbortController();aborted.abort();await assert.rejects(()=>client.waitForAIJob(103,{id:'j',action:'chat',status:'running'},aborted.signal,()=>{}),{name:'AbortError'});
  await assert.rejects(()=>client.waitForAIJob(103,{id:'j',action:'chat',status:'failed',error_code:'invalid_output',message:'provider-secret-stack'},new AbortController().signal,()=>{}),error=>!error.message.includes('provider-secret-stack')&&error.message.includes('format studio'));
});

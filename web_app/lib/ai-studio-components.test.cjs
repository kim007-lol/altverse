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
  new Function('require','exports','setTimeout','clearTimeout','window',code)(name=>{assert.ok(name in modules,`Unknown dependency ${name}`);return modules[name];},exports,timers.setTimeout||setTimeout,timers.clearTimeout||clearTimeout,timers.window);
  return exports;
}
const nodes=tree=>!tree||typeof tree!=='object'?[]:Array.isArray(tree)?tree.flatMap(nodes):[tree,...nodes(tree.props?.children)];
const text=tree=>typeof tree==='string'||typeof tree==='number'?String(tree):!tree?'':Array.isArray(tree)?tree.map(text).join(''):text(tree.props?.children);
function button(tree,label){const node=nodes(tree).find(node=>node.type==='button'&&(text(node)===label||node.props['aria-label']===label));assert.ok(node,`Missing button ${label}`);return node.props;}
function field(tree,label){const wrapper=nodes(tree).find(node=>node.type==='label'&&text(node).startsWith(label));assert.ok(wrapper,`Missing field ${label}`);const input=nodes(wrapper).find(node=>['input','textarea','select'].includes(node.type));assert.ok(input);return input.props;}
const flush=()=>new Promise(setImmediate);
function harness(initial=fixture,overrides={},stored=new Map()){
  let state=clone(initial),cursor=0,mounting=true,accountId=9,locale='id';const slots=[],effects=[],cleanups=[],calls=[];
  const react={useState(initial){const i=cursor++;if(!(i in slots))slots[i]=typeof initial==='function'?initial():initial;return[slots[i],next=>{slots[i]=typeof next==='function'?next(slots[i]):next;}];},useRef(initial){const i=cursor++;if(!(i in slots))slots[i]={current:initial};return slots[i];},useEffect(effect){if(mounting)effects.push(effect);}};
  const jsx=(type,props)=>({type,props});
  class AIStudioError extends Error{constructor(code,message){super(message||code);this.code=code;}}
  const services={AIStudioError,getAIState:async()=>clone(state),getAIJob:async()=>{throw new Error('unknown job');},getAIJobByRequest:async()=>{throw new Error('unknown request');},getAIMemory:async()=>clone(state.memory),saveAIMemory:async(...args)=>{calls.push(['memory',...args]);return{memory:state.memory};},
    saveAIBlueprint:async(id,revision,blueprint)=>{calls.push(['blueprint',id,revision,clone(blueprint)]);state.session.blueprint=clone(blueprint);state.session.blueprint.revision=(state.session.blueprint.revision||0)+1;state.session.revision++;state.session.proposal=null;},
    startAIJob:async(id,action,body)=>{calls.push(['start',id,action,clone(body)]);state.session.revision++;if(action==='chat'&&body.intent==='blueprint')state.session.blueprint={title:'Panggilan',summary:'Lanjut dari telepon',approved:false,beats:[{id:'b1',title:'Telepon',description:'Laras menjawab telepon.',type:'chat',character_keys:['laras']}]};if(action==='prepare')state.session.proposal={id:'p1',summary:'Satu adegan telepon',kind:'modern',content:{scenes:[{id:'new',type:'chat',text:'Halo, siapa ini?'}]},target:{insert_mode:'replace_empty'}};return{id:'j1',action,status:'queued'};},
    waitForAIJob:async(id,job,signal,onUpdate)=>{const finished={...job,status:'succeeded',result:{quick_chips:['Jawab telepon']}};onUpdate(finished);return finished;},cancelAIJob:async()=>({id:'j1',action:'chat',status:'cancelled'}),
    applyAIProposal:async(id,body)=>{calls.push(['apply',id,clone(body)]);state.canvas.fingerprint='after-apply';state.canvas.revision++;state.session.last_apply={id:'undo1',can_undo:true};state.session.proposal=null;return{applied:true,undo_id:'undo1',state:clone(state)};},
    undoAIProposal:async(id,body)=>{calls.push(['undo',id,clone(body)]);state.canvas.fingerprint='after-undo';state.session.last_apply=null;return{undone:true,state:clone(state)};},
    saveAIRecap:async(id,body)=>{calls.push(['recap',id,clone(body)]);state.memory.revision++;return{memory:clone(state.memory)};},uploadAIAttachment:async(id,file,requestId)=>{calls.push(['attachment',id,file.name,requestId]);return{id:'private-image',mime:file.type,expires_at:'2026-11-20T00:00:00Z'};},...overrides};
  const modules={react,'react/jsx-runtime':{jsx,jsxs:jsx,Fragment:'fragment'},'next/link':{__esModule:true,default:'Link'},'lucide-react':new Proxy({},{get:(_,name)=>String(name)}),'@/lib/language-store':{useLanguageStore:select=>select({locale})},'@/lib/cn':{cn:(...values)=>values.filter(Boolean).join(' ')},'@/lib/theme-store':{useThemeStore:select=>select({tokens:{}})},'@/lib/auth-store':{useAuthStore:()=>({user:{id:accountId},isInitialized:true})},'@/lib/ai-studio-client':services};
  modules['@/lib/ai-studio-logic']=compile('lib/ai-studio-logic.ts',{});
  const storage={getItem:key=>stored.get(key)||null,setItem:(key,value)=>stored.set(key,value),removeItem:key=>stored.delete(key)};
  const {AIStoryPartner}=compile('components/studio/ai/ai-story-partner.tsx',modules,{window:{localStorage:storage}});let component=AIStoryPartner;
  return{calls,services,get state(){return state;},setAccount(id){accountId=id;},setLocale(value){locale=value;},useComponent(next){slots.length=0;effects.length=0;cleanups.length=0;mounting=true;component=next;},render(props){cursor=0;const tree=component(props);mounting=false;return tree;},async mount(props){this.render(props);for(const effect of effects){const cleanup=effect();if(cleanup)cleanups.push(cleanup);}await flush();},async open(props){await this.mount(props);button(this.render(props),props.mode==='external'||props.mode==='photo'?'Ringkasan & ingatan AI':'Teman AI').onClick();await flush();return this.render(props);},unmount(){cleanups.forEach(fn=>fn());}};
}

test('reopening after a lost start response restores the completed request without sending another job',async()=>{
  const stored=new Map(),props={episodeId:103,seriesId:10,mode:'modern'},first=harness(fixture,{startAIJob:async()=>{throw new Error('response lost');}},stored);
  let tree=await first.open(props);field(tree,'Ide atau arahanmu').onChange({target:{value:'SECRET AUTHOR PROMPT'}});button(first.render(props),'Kirim ide').onClick();await flush();first.unmount();
  assert.equal(stored.size,1);assert.doesNotMatch([...stored.values()].join(''),/SECRET AUTHOR PROMPT/);
  const second=harness(fixture,{getAIJobByRequest:async(id,request)=>{second.calls.push(['recover',id,request]);return{id:'completed',action:'chat',status:'succeeded',result:{quick_chips:['Hasil yang dipulihkan']}};}},stored);tree=await second.open(props);
  assert.ok(second.calls.find(c=>c[0]==='recover'));assert.equal(second.calls.some(c=>c[0]==='start'),false);assert.ok(button(tree,'Hasil yang dipulihkan'));assert.equal(stored.size,0);
});

test('unknown pending requests stay discoverable and are not automatically regenerated',async()=>{
  const stored=new Map(),props={episodeId:103,seriesId:10,mode:'modern'},first=harness(fixture,{startAIJob:async()=>{throw new Error('offline');}},stored);
  let tree=await first.open(props);field(tree,'Ide atau arahanmu').onChange({target:{value:'Ide'}});button(first.render(props),'Kirim ide').onClick();await flush();first.unmount();
  const second=harness(fixture,{getAIJobByRequest:async()=>{const error=new Error('not found');error.statusCode=404;throw error;}},stored);tree=await second.open(props);
  assert.match(text(tree),/belum ditemukan/);assert.ok(button(tree,'Periksa permintaan sebelumnya'));assert.ok(button(tree,'Mulai permintaan baru'));assert.equal(stored.size,1);assert.equal(second.calls.some(c=>c[0]==='start'),false);
});

test('a definitive rejected start clears the pending pointer so the author can correct the request',async()=>{
  const stored=new Map(),props={episodeId:103,seriesId:10,mode:'modern'},h=harness(fixture,{startAIJob:async()=>{const error=new Error('invalid request');error.statusCode=422;throw error;}},stored);
  let tree=await h.open(props);field(tree,'Ide atau arahanmu').onChange({target:{value:'Ide'}});button(h.render(props),'Kirim ide').onClick();await flush();assert.equal(stored.size,0);
});

test('provider availability rejection clears an uncreated job and failed jobs reload refunded quota',async()=>{
  const stored=new Map(),props={episodeId:103,seriesId:10,mode:'modern'},h=harness(fixture,{},stored);
  h.services.startAIJob=async()=>{throw new h.services.AIStudioError('provider_unavailable','Sedang sibuk');};
  let tree=await h.open(props);field(tree,'Ide atau arahanmu').onChange({target:{value:'Ide'}});button(h.render(props),'Kirim ide').onClick();await flush();
  assert.equal(stored.size,0);assert.match(text(h.render(props)),/Sedang sibuk/);
  h.services.startAIJob=async()=>({id:'failed-qc',action:'chat',status:'queued'});
  h.services.waitForAIJob=async(_id,job,_signal,onUpdate)=>{
    h.state.quota.chat.remaining=25;h.state.quota.chat.used=0;
    const failed={...job,status:'failed',error_code:'invalid_output'};onUpdate(failed);
    throw new h.services.AIStudioError('invalid_output','Coba lagi');
  };
  button(h.render(props),'Kirim ide').onClick();await flush();
  assert.equal(stored.size,0);assert.match(text(h.render(props)),/diskusi 25\/25/);
});

test('configured exhausted service keeps manual memory accessible and prevents requests',async()=>{
  const state=clone(fixture);state.capabilities.available=false;state.capabilities.availability='exhausted';state.capabilities.reason='AI sedang menunggu batas pemakaian pulih.';
  const h=harness(state),props={episodeId:103,seriesId:10,mode:'modern'};let tree=await h.open(props);
  assert.equal(button(tree,'Kirim ide').disabled,true);assert.match(text(tree),/menunggu batas pemakaian/);
  button(tree,'Ingatan seri').onClick();tree=h.render(props);const memory=nodes(tree).find(node=>typeof node.type==='function'&&node.type.name==='MemoryEditor');assert.ok(memory);assert.equal(memory.props.disabled,false);
  assert.equal(h.calls.some(x=>x[0]==='start'),false);
});

test('refreshing AI preserves unsaved author blueprint edits',async()=>{
  const state=clone(fixture);state.session.blueprint=clone(fixture.blueprint);const h=harness(state),props={episodeId:103,seriesId:10,mode:'modern'};let tree=await h.open(props);button(tree,'Rencana episode').onClick();tree=h.render(props);
  field(tree,'Judul rencana episode').onChange({target:{value:'Judul yang belum disimpan'}});button(h.render(props),'Muat ulang AI').onClick();await flush();assert.equal(field(h.render(props),'Judul rencana episode').value,'Judul yang belum disimpan');
});

test('confirming a source recap preserves unsaved blueprint edits',async()=>{
  const state=clone(fixture);state.session.blueprint=clone(fixture.blueprint);const h=harness(state),props={episodeId:103,seriesId:10,mode:'modern'};let tree=await h.open(props);button(tree,'Rencana episode').onClick();field(h.render(props),'Judul rencana episode').onChange({target:{value:'Blueprint lokal'}});button(h.render(props),'Diskusi').onClick();button(h.render(props),'Konfirmasi ringkasan ini').onClick();await flush();button(h.render(props),'Rencana episode').onClick();assert.equal(field(h.render(props),'Judul rencana episode').value,'Blueprint lokal');
});

test('native current-episode recap is discoverable and uses the server source fingerprint',async()=>{
  const state=clone(fixture);state.context.previous_episode_id=0;state.context.current_source={episode_id:103,episode_number:3,title:'Episode aktif',source_hash:'current-source-hash',source_kind:'classic_image_vision',summary:'Ringkasan episode aktif',tail_text:'Adegan akhir aktif',quality:'manual',confirmed:true,stale:false,needs_recap:true,has_images:true};
  const h=harness(state),props={episodeId:103,seriesId:10,mode:'classic'};let tree=await h.open(props);assert.equal(field(tree,'Episode sumber').value,103);assert.equal(field(tree,'Ringkasan / naskah episode').value,'Ringkasan episode aktif');assert.match(text(tree),/episode ini/);
  button(tree,'Konfirmasi ringkasan ini').onClick();await flush();const body=h.calls.find(c=>c[0]==='recap')[2];assert.equal(body.expected_source_hash,'current-source-hash');assert.equal(body.source_episode_id,103);
});

test('a normalized inline proposal explains replacement without showing append or branch controls',async()=>{
  const state=clone(fixture);state.canvas.is_empty=false;state.canvas.anchors=[{id:'fork',title:'Pilih',choices:[{index:0,label:'Ya'}]}];state.session.blueprint=clone(fixture.blueprint);state.session.proposal={id:'inline-new',kind:'modern',summary:'Polesan',content:{scenes:[{id:'fork',type:'chat',text:'Dipoles'}]},insert_mode:'append',target_id:'fork'};
  const h=harness(state),props={episodeId:103,seriesId:10,mode:'modern'};let tree=await h.open(props);button(tree,'Rencana episode').onClick();tree=h.render(props);
  assert.equal(nodes(tree).some(node=>node.type==='label'&&text(node).startsWith('Cara menerapkan')),false);assert.equal(nodes(tree).some(node=>node.type==='label'&&text(node).startsWith('Sambungkan setelah adegan')),false);assert.match(text(tree),/Polesan ini mengganti seluruh slide/);
});

test('memory stays locked until the saved revision reload finishes',async()=>{
  const h=harness(),props={episodeId:103,seriesId:10,mode:'modern'};let tree=await h.open(props);button(tree,'Ingatan seri').onClick();tree=h.render(props);
  const memory=nodes(tree).find(node=>typeof node.type==='function'&&node.type.name==='MemoryEditor');let release;const reload=new Promise(resolve=>{release=resolve;});
  h.useComponent(memory.type);const memoryProps={...memory.props,onSaved:()=>reload};await h.mount(memoryProps);button(h.render(memoryProps),'Simpan ingatan seri').onClick();await flush();
  assert.equal(field(h.render(memoryProps),'Premis cerita').disabled,true);release();await flush();assert.equal(field(h.render(memoryProps),'Premis cerita').disabled,false);
});

test('oversized manual recap shows an actionable error without sending it',async()=>{
  const h=harness(),props={episodeId:103,seriesId:10,mode:'external'};let tree=await h.open(props);field(tree,'Ringkasan / naskah episode').onChange({target:{value:'a'.repeat(1601)}});field(h.render(props),'Berhenti pada adegan atau kalimat apa?').onChange({target:{value:'Penutup'}});
  button(h.render(props),'Konfirmasi ringkasan ini').onClick();await flush();assert.equal(h.calls.filter(c=>c[0]==='recap').length,0);assert.match(text(h.render(props)),/1.600/);
});

test('digest review discloses sampled pages and character suggestions for only the selected source',async()=>{
  const h=harness(fixture,{waitForAIJob:async(_id,job,_signal,onUpdate)=>{const done={...job,status:'succeeded',result:{source_episode_id:103,source_hash:'digest-hash',summary:'Ringkasan',tail_text:'Penutup',quality:'partial',coverage:{images_examined:2,total_images:30,sampled_pages:[{page_number:1},{page_number:30}],origin:'episode'},detected_characters:['Laras']}};onUpdate(done);return done;}}),props={episodeId:103,seriesId:10,mode:'photo'};
  let tree=await h.open(props);button(tree,'Screenshot / pindai gambar').onClick();button(h.render(props),'Pelajari gambar / sumber episode').onClick();await flush();tree=h.render(props);
  const review=nodes(tree).find(node=>node.props?.['aria-label']==='Cakupan pembacaan sumber');assert.ok(review);assert.match(text(review),/2 dari 30 gambar/);assert.match(text(review),/1, 30/);assert.match(text(review),/Laras/);assert.match(text(review),/usulan/);
  field(tree,'Episode sumber').onChange({target:{value:'0'}});assert.equal(nodes(h.render(props)).some(node=>node.props?.['aria-label']==='Cakupan pembacaan sumber'),false);
});

test('server flat proposal restores the exact chosen branch after opening a saved proposal',async()=>{
  const state=clone(fixture);state.canvas.is_empty=false;state.canvas.anchors=[{id:'first',title:'Pertama'},{id:'fork',title:'Simpang',choices:[{index:0,label:'Ya'},{index:1,label:'Tidak'}]}];state.session.blueprint=clone(fixture.blueprint);
  state.session.proposal={id:'flat',summary:'Usulan tersimpan',kind:'modern',content:{scenes:[{id:'new',type:'narasi',text:'Teks'}]},insert_mode:'append',anchor_scene_id:'fork',anchor_choice_index:1};
  const h=harness(state),props={episodeId:103,seriesId:10,mode:'modern'};let tree=await h.open(props);button(tree,'Rencana episode').onClick();tree=h.render(props);
  assert.equal(field(tree,'Sambungkan setelah adegan').value,'fork');assert.equal(field(tree,'Pilihan cabang').value,'1');
  nodes(tree).find(n=>n.type==='input'&&n.props.type==='checkbox').props.onChange({target:{checked:true}});button(h.render(props),'Terapkan usulan ke draf').onClick();await flush();
  const body=h.calls.find(c=>c[0]==='apply')[2];assert.equal(body.anchor_scene_id,'fork');assert.equal(body.anchor_choice_index,1);
});

test('inline proposal preserves the empty insert mode required by the server',async()=>{
  const state=clone(fixture);state.canvas.is_empty=false;state.canvas.anchors=[{id:'first',title:'Pertama'}];state.session.proposal={id:'inline',summary:'Polesan',kind:'modern',content:{scenes:[{text:'Teks dipoles'}]},insert_mode:''};
  const h=harness(state),props={episodeId:103,seriesId:10,mode:'modern'};let tree=await h.open(props);button(tree,'Rencana episode').onClick();tree=h.render(props);nodes(tree).find(n=>n.type==='input'&&n.props.type==='checkbox').props.onChange({target:{checked:true}});button(h.render(props),'Terapkan usulan ke draf').onClick();await flush();
  assert.equal(h.calls.find(c=>c[0]==='apply')[2].insert_mode,'');
});

test('ambiguous completed job-start retries reuse the entire original guarded request body',async()=>{
  const h=harness(),props={episodeId:103,seriesId:10,mode:'modern'};let attempts=0;const bodies=[];
  const original=h.services.startAIJob;h.services.startAIJob=async(...args)=>{bodies.push(clone(args[2]));const result=await original(...args);if(++attempts===1)throw new Error('response lost after commit');return result;};
  let tree=await h.open(props);field(tree,'Ide atau arahanmu').onChange({target:{value:'Lanjutkan.'}});button(h.render(props),'Kirim ide').onClick();await flush();button(h.render(props),'Kirim ide').onClick();await flush();assert.deepEqual(bodies[1],bodies[0]);
});

test('account changes mask the previous account story before effect cleanup runs',async()=>{
  const state=clone(fixture);state.context.greeting='PRIVATE STORY FROM ACCOUNT A';state.session.messages=[{role:'user',content:'PRIVATE QUESTION FROM ACCOUNT A'}];
  const h=harness(state),props={episodeId:103,seriesId:10,mode:'modern'};await h.open(props);h.setAccount(10);const tree=h.render(props);
  assert.doesNotMatch(text(tree),/PRIVATE STORY|PRIVATE QUESTION/);
});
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
  let tree=await h.open(props);field(tree,'Ide atau arahanmu').onChange({target:{value:'Rencanakan panggilan Laras.'}});button(h.render(props),'Rencanakan episode').onClick();button(h.render(props),'Susun rencana episode').onClick();await flush();tree=h.render(props);
  assert.equal(h.calls[0][3].intent,'blueprint');assert.equal(h.state.session.blueprint.approved,false);assert.equal(button(tree,'Buat draf untuk ditinjau').disabled,true);
  button(tree,'Setujui rencana').onClick();await flush();tree=h.render(props);assert.equal(h.calls[1][0],'blueprint');assert.equal(h.calls[1][3].approved,true);
  button(tree,'Buat draf untuk ditinjau').onClick();await flush();tree=h.render(props);assert.ok(text(tree).includes('Halo, siapa ini?'));
  assert.equal(button(tree,'Terapkan usulan ke draf').disabled,true);button(tree,'Terapkan usulan ke draf').onClick();await flush();assert.equal(h.calls.filter(call=>call[0]==='apply').length,0);
  const review=nodes(tree).find(node=>node.type==='input'&&node.props.type==='checkbox');assert.equal(review.props.checked,false);review.props.onChange({target:{checked:true}});
  dirty=true;button(h.render(props),'Terapkan usulan ke draf').onClick();await flush();assert.equal(adopts,0);assert.match(text(h.render(props)),/Draf di editor berubah/);
  dirty=false;button(h.render(props),'Terapkan usulan ke draf').onClick();await flush();tree=h.render(props);
  assert.equal(adopts,1);const applied=h.calls.find(call=>call[0]==='apply')[2];assert.equal(applied.expected_canvas_fingerprint,'fixture-canvas-v1');assert.equal(applied.proposal_id,'p1');assert.ok(applied.request_id);assert.equal(saves,3);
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
  assert.equal(nodes(tree).some(node=>node.type==='button'&&['Kirim ide','Rencana episode','Terapkan usulan ke draf'].includes(text(node))),false);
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
  let tree=await h.open(props);button(tree,'Rencana episode').onClick();tree=h.render(props);
  assert.equal(button(tree,'Buat draf untuk ditinjau').disabled,true);
  assert.match(text(tree),/dan cabang yang akan dilanjutkan/);
  field(tree,'Pilihan cabang').onChange({target:{value:'1'}});
  tree=h.render(props);assert.equal(button(tree,'Buat draf untuk ditinjau').disabled,false);
  button(tree,'Buat draf untuk ditinjau').onClick();await flush();const body=h.calls.find(call=>call[0]==='start')[3];assert.equal(body.anchor_scene_id,'fork');assert.equal(body.anchor_choice_index,1);
});
test('late blueprint and attachment completions cannot act on another episode',async()=>{
  const state=clone(fixture);state.session.blueprint=clone(fixture.blueprint);
  let complete,reads=0;
  const h=harness(state,{saveAIBlueprint:()=>new Promise(resolve=>{complete=resolve;})}),props={episodeId:103,seriesId:10,mode:'modern'};
  const original=h.services.getAIState;h.services.getAIState=async()=>{reads++;return original();};
  let tree=await h.open(props);button(tree,'Rencana episode').onClick();tree=h.render(props);button(tree,'Simpan rencana').onClick();await flush();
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
  assert.equal(nodes(tree).filter(node=>node.type==='button'&&text(node)==='Susun blueprint').length,0);assert.ok(button(tree,'Rencanakan episode'));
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

test('goal switches and starters preserve a nonempty brief and never submit a hidden request',async()=>{
  const h=harness(),props={episodeId:103,seriesId:10,mode:'modern',target:{id:'call',label:'Panggilan'}};
  let tree=await h.open(props);field(tree,'Ide atau arahanmu').onChange({target:{value:'Keep this unsent brief.'}});
  for(const goal of ['Lanjutkan cerita','Rencanakan episode','Poles adegan ini','Cari ide']){button(h.render(props),goal).onClick();assert.equal(field(h.render(props),'Ide atau arahanmu').value,'Keep this unsent brief.');}
  button(h.render(props),'Beri tiga ide konflik untuk cerita ini.').onClick();tree=h.render(props);
  assert.match(field(tree,'Ide atau arahanmu').value,/^Keep this unsent brief\.\nBeri tiga/);assert.equal(h.calls.length,0);
});

test('each explicit goal submits its current brief to the intended action',async()=>{
  for(const [goal,submit,action]of [['Cari ide','Kirim ide','chat'],['Lanjutkan cerita','Susun kelanjutan','chat'],['Rencanakan episode','Susun rencana episode','chat'],['Poles adegan ini','Siapkan polesan','inline-assist']]){
    const h=harness(),props={episodeId:103,seriesId:10,mode:'modern',target:{id:'scene-9',label:'Scene 9'}};
    await h.open(props);field(h.render(props),'Ide atau arahanmu').onChange({target:{value:'My specific author instructions.'}});button(h.render(props),goal).onClick();assert.equal(h.calls.length,0);
    button(h.render(props),submit).onClick();await flush();const call=h.calls.find(call=>call[0]==='start');assert.ok(call);assert.equal(call[2],action);
    assert.equal(call[3][action==='chat'?'message':'instruction'],'My specific author instructions.');
    if(action==='inline-assist')assert.equal(call[3].target_id,'scene-9');else assert.equal(call[3].intent,goal==='Cari ide'?undefined:'blueprint');
  }
});

test('clarifying questions are visible and only prefill the current brief',async()=>{
  const h=harness(fixture,{waitForAIJob:async(_id,job,_signal,onUpdate)=>{const done={...job,status:'succeeded',result:{clarifying_questions:['Should the caller reveal a name?']}};onUpdate(done);return done;}}),props={episodeId:103,seriesId:10,mode:'modern'};
  let tree=await h.open(props);field(tree,'Ide atau arahanmu').onChange({target:{value:'Give me ideas.'}});button(h.render(props),'Kirim ide').onClick();await flush();tree=h.render(props);
  assert.match(text(tree),/Should the caller reveal a name/);const before=h.calls.length;button(tree,'Jawab pertanyaan ini').onClick();assert.match(field(h.render(props),'Ide atau arahanmu').value,/Should the caller/);assert.equal(h.calls.length,before);
});

test('quota, recap, capacity, target and capability gates remain independent',async()=>{
  const full=clone(fixture);full.canvas.max_new_units=0;full.session.blueprint=clone(fixture.blueprint);
  const h=harness(full),props={episodeId:103,seriesId:10,mode:'modern'};await h.open(props);field(h.render(props),'Ide atau arahanmu').onChange({target:{value:'Ideas still work.'}});
  assert.equal(button(h.render(props),'Kirim ide').disabled,false);button(h.render(props),'Poles adegan ini').onClick();assert.equal(button(h.render(props),'Siapkan polesan').disabled,true);assert.match(text(h.render(props)),/Pilih satu slide atau adegan/);
  button(h.render(props),'Rencana episode').onClick();assert.equal(button(h.render(props),'Buat draf untuk ditinjau').disabled,true);assert.match(text(h.render(props)),/batas adegan atau fitur paket akun/);
  const empty=clone(fixture);empty.quota.apply.remaining=0;empty.context.needs_recap=true;const g=harness(empty);await g.open(props);field(g.render(props),'Ide atau arahanmu').onChange({target:{value:'Still writing.'}});assert.equal(button(g.render(props),'Kirim ide').disabled,false);
  button(g.render(props),'Lanjutkan cerita').onClick();assert.equal(button(g.render(props),'Susun kelanjutan').disabled,true);
});

test('long semantic previews expand locally and unreadable parts cannot be acknowledged or applied',async()=>{
  const state=clone(fixture);state.session.proposal={id:'p',kind:'modern',summary:'Review every line',target_id:'call',insert_mode:'',content:{scenes:[{id:'call',type:'call',transcript:Array.from({length:65},(_,index)=>({sender:'laras',text:`Line ${index+1}`})),audio_url:'owned/audio.mp3',next:'end'}]}};
  const h=harness(state),props={episodeId:103,seriesId:10,mode:'modern'};let tree=await h.open(props);button(tree,'Rencana episode').onClick();tree=h.render(props);
  assert.match(text(tree),/Laras: Line 65/);assert.match(text(tree),/owned\/audio\.mp3/);assert.ok(nodes(tree).find(node=>node.type==='summary'&&text(node)==='Tampilkan 57 baris lainnya'));assert.equal(h.calls.length,0);
  const invalid=clone(state);invalid.session.proposal.content.scenes.push({id:'invalid',type:'unknown',payload:'not previewable'});const g=harness(invalid);tree=await g.open(props);button(tree,'Rencana episode').onClick();tree=g.render(props);
  const check=nodes(tree).find(node=>node.type==='input'&&node.props.type==='checkbox');assert.equal(check.props.disabled,true);check.props.onChange({target:{checked:true}});button(g.render(props),'Terapkan usulan ke draf').onClick();await flush();assert.equal(g.calls.length,0);assert.match(text(tree),/belum dapat dibaca lengkap/);
});

test('English default view switches to Indonesian without clearing the author brief',async()=>{
  const h=harness(),props={episodeId:103,seriesId:10,mode:'modern'};h.setLocale('en');await h.mount(props);button(h.render(props),'AI partner').onClick();await flush();let tree=h.render(props);
  for(const label of ['Find ideas','Continue the story','Plan an episode','Polish this scene'])assert.ok(button(tree,label));
  field(tree,'Your idea or instructions').onChange({target:{value:'Do not translate my writing.'}});h.setLocale('id');tree=h.render(props);
  assert.ok(button(tree,'Cari ide'));assert.equal(field(tree,'Ide atau arahanmu').value,'Do not translate my writing.');assert.equal(h.calls.length,0);
});

test('near-limit briefs remain exact across all goals and are transmitted without hidden prefixes',async()=>{
  const state=clone(fixture);state.capabilities.max_prompt_chars=20;
  const h=harness(state),props={episodeId:103,seriesId:10,mode:'modern',target:{id:'scene',label:'Adegan'}};let tree=await h.open(props);
  const brief='X'.repeat(19)+'😀';field(tree,'Ide atau arahanmu').onChange({target:{value:brief}});
  for(const goal of ['Poles adegan ini','Lanjutkan cerita','Rencanakan episode']){button(h.render(props),goal).onClick();assert.equal(field(h.render(props),'Ide atau arahanmu').value,brief);}
  button(h.render(props),'Susun episode pendek dengan pembuka, konflik, dan penutup.').onClick();tree=h.render(props);assert.equal(field(tree,'Ide atau arahanmu').value,brief);assert.match(text(tree),/Arahan terlalu panjang/);
  button(tree,'Susun rencana episode').onClick();await flush();assert.equal(h.calls.find(call=>call[0]==='start')[3].message,brief);
});

test('legacy clarifying questions stay visible and source-only modes expose no generation goals',async()=>{
  for(const questions of [[],['Who calls?','What do they want?','What changes?']]){
    const h=harness(fixture,{waitForAIJob:async(_id,job,_signal,onUpdate)=>{const done={...job,status:'succeeded',result:{clarifying_questions:questions}};onUpdate(done);return done;}}),props={episodeId:103,seriesId:10,mode:'modern'};
    let tree=await h.open(props);field(tree,'Ide atau arahanmu').onChange({target:{value:'Ideas'}});button(h.render(props),'Kirim ide').onClick();await flush();tree=h.render(props);for(const question of questions)assert.ok(text(tree).includes(question));assert.equal(h.calls.length,1);
  }
  for(const mode of ['photo','external']){const h=harness(),tree=await h.open({episodeId:103,seriesId:10,mode});assert.equal(nodes(tree).some(node=>node.props?.['aria-label']==='Tujuan bantuan AI'),false);assert.equal(h.calls.length,0);}
  const external=clone(fixture);external.episode.modern_source_type='external_link';const h=harness(external),tree=await h.open({episodeId:103,seriesId:10,mode:'modern'});assert.equal(nodes(tree).some(node=>node.props?.['aria-label']==='Tujuan bantuan AI'),false);
});

test('accepted job failure preserves the brief and never starts an automatic replacement',async()=>{
  const h=harness(fixture,{waitForAIJob:async(_id,job,_signal,onUpdate)=>{onUpdate({...job,status:'failed',error_code:'provider_timeout'});throw new Error('poll failed');}}),props={episodeId:103,seriesId:10,mode:'modern'};
  let tree=await h.open(props);field(tree,'Ide atau arahanmu').onChange({target:{value:'Keep this request recoverable.'}});button(h.render(props),'Kirim ide').onClick();await flush();tree=h.render(props);
  assert.equal(field(tree,'Ide atau arahanmu').value,'Keep this request recoverable.');assert.equal(h.calls.filter(call=>call[0]==='start').length,1);assert.match(text(tree),/tetap aman/);
});

test('explicit AI open saves host documents first, stays single-flight and uses the selected saved UID',async()=>{
  let release,reads=0;const actions=[];
  const props={episodeId:103,seriesId:10,mode:'classic',target:undefined,beforeAI:async action=>{actions.push(action);await new Promise(resolve=>{release=resolve;});props.target={id:'saved-new-slide',label:'Slide 1'};return true;}};
  const h=harness(fixture,{getAIState:async()=>{reads++;return clone(h.state);}});await h.mount(props);
  button(h.render(props),'Teman AI').onClick();button(h.render(props),'Teman AI').onClick();await flush();assert.deepEqual(actions,['state']);assert.equal(reads,0);release();await flush();assert.equal(reads,1);
  let tree=h.render(props);button(tree,'Poles slide ini').onClick();field(h.render(props),'Ide atau arahanmu').onChange({target:{value:'Polish the whole saved slide.'}});button(h.render(props),'Siapkan polesan').onClick();await flush();assert.deepEqual(actions,['state','inline-assist']);release();await flush();assert.equal(h.calls.find(call=>call[0]==='start')[3].target_id,'saved-new-slide');
});

test('failed host save keeps AI state unread and offers a safe retry without a generation request',async()=>{
  let reads=0,allowed=false;const props={episodeId:103,seriesId:10,mode:'classic',beforeAI:async()=>allowed};
  const h=harness(fixture,{getAIState:async()=>{reads++;return clone(h.state);}});let tree=await h.open(props);
  assert.equal(reads,0);assert.equal(h.calls.length,0);assert.match(text(tree),/Draf belum tersimpan/);
  allowed=true;button(tree,'Muat ulang AI').onClick();await flush();assert.equal(reads,1);assert.equal(h.calls.length,0);
});

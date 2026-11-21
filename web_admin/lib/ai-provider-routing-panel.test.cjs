const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const vm=require('node:vm');
const ts=require('typescript');
const React=require('react');
const {renderToStaticMarkup}=require('react-dom/server');

function compile(filename,resolve,tail=''){
  const source=fs.readFileSync(path.join(__dirname,filename),'utf8');
  const code=ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText;
  const module={exports:{}};
  vm.runInNewContext(code+tail,{module,exports:module.exports,require:resolve,Date,URL,Set,Object});
  return module.exports;
}
const domain=compile('ai-provider-routing.ts',require);
const primitive=({children,...props})=>React.createElement('div',props,children);
const panel=compile('../components/shared/ai-provider-routing-panel.tsx',name=>{
  if(name==='react'||name==='react/jsx-runtime')return require(name);
  if(name==='@/lib/ai-provider-routing')return domain;
  if(name==='@/lib/utils')return {cn:(...values)=>values.filter(Boolean).join(' ')};
  if(name==='@/components/ui/button')return {Button:({children,...props})=>React.createElement('button',props,children)};
  if(name.startsWith('@/components/ui/'))return new Proxy({},{get:()=>primitive});
  return {};
},'\nmodule.exports.TestKeyRow=KeyRow;');

for(const [code,label] of [['incomplete_output','Respons terhenti'],['provider_refused','Permintaan ditolak']]){
  test(`ready key renders ${code} as the separate last result`,()=>{
    const value=domain.readRoutingState({providers:[{id:1,kind:'openai_compatible',keys:[{id:2,label:'Owned QA',enabled:true,status:'ready',health_status:'ready',last_code:code}]}]}).providers[0].keys[0];
    const noop=()=>{};
    const html=renderToStaticMarkup(React.createElement(panel.TestKeyRow,{value,providerEnabled:true,busy:false,onEdit:noop,onToggle:noop,onDelete:noop,onTest:noop}));
    assert.match(html,/Aktif/);assert.match(html,/Hasil permintaan terakhir/);assert.ok(html.includes(label));
    assert.equal(html.includes('Permintaan terakhir dengan key ini berhasil'),false);
  });
}

import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { AI_BIBLE_FIELDS, AI_STAGES, AI_JOB_STATUSES, aiGuards, aiStateMatches, aiBibleError, aiRecapError, aiBlueprintError, editAIBeat, moveAIBeat, emptyAIBible, aiFriendlyError, aiTargetUnchanged, aiJobFinished, aiProposalCards, aiProviderReady, type AIState, type AIBlueprint } from "./ai-studio-logic.ts";
const fixture = JSON.parse(readFileSync(new URL('../../contracts/ai-studio-fixture.json', import.meta.url), 'utf8')) as AIState;
test('configured provider health independently disables AI while preserving manual edits', () => {
  assert.equal(aiProviderReady(fixture), true);
  const unavailable = {...fixture, capabilities:{...fixture.capabilities,configured:true,available:false,availability:'exhausted'}};
  assert.equal(aiProviderReady(unavailable), false);
  assert.equal(unavailable.capabilities.can_apply, fixture.capabilities.can_apply);
  assert.match(aiFriendlyError('provider_unavailable'), /sibuk/);
  assert.match(aiFriendlyError('not_found'), /tidak ditemukan/);
  assert.equal(aiFriendlyError('not_found').includes('format'), false);
});
test('incomplete AI output has an actionable message without upstream details', () => {
  const message = aiFriendlyError('incomplete_output', 'sensitive-upstream-canary');
  assert.match(message, /terhenti sebelum selesai/);
  assert.match(message, /Drafmu belum diubah/);
  assert.match(message, /lebih singkat/);
  assert.doesNotMatch(message, /sensitive-upstream-canary|provider|token|6000|API/);
});
test('AI Web states, guards and bible follow the shared server contract', () => {
  const contract = JSON.parse(readFileSync(new URL('../../contracts/ai-studio-contract.json', import.meta.url), 'utf8'));
  assert.deepEqual(AI_STAGES, contract.stages); assert.deepEqual(AI_JOB_STATUSES, contract.job_statuses); assert.deepEqual(AI_BIBLE_FIELDS, contract.memory_bible_fields);
  assert.deepEqual(aiGuards(fixture), {expected_session_revision:1,expected_memory_revision:4,expected_canvas_fingerprint:'fixture-canvas-v1'});
  assert.equal(aiStateMatches(fixture,103,10),true); assert.equal(aiStateMatches(fixture,103,11),false); assert.equal(aiStateMatches(fixture,104,10),false);
});
test('blueprint edits invalidate approval and preserve stable beat ids', () => {
  const b: AIBlueprint = {title:'Next',summary:'',approved:true,beats:[{id:'a',title:'A',description:'First',type:'chat',character_keys:['laras']},{id:'b',title:'B',description:'Next',type:'chat',character_keys:[]}]};
  assert.equal(aiBlueprintError(b),''); const changed=editAIBeat(b,'a',{description:'Changed',id:'wrong'}); assert.equal(changed.approved,false); assert.equal(changed.beats[0].id,'a'); assert.equal(b.beats[0].description,'First');
  const moved=moveAIBeat(b,'b',-1); assert.equal(moved.approved,false); assert.equal(moved.beats[0].id,'b'); assert.equal(moveAIBeat(b,'a',-1),b);
  assert.match(aiBlueprintError({...b,beats:[]}),/1 sampai 12/);
});
test('manual memory is editable, stale canvas fails closed, and provider errors stay understandable', () => {
  assert.equal(emptyAIBible({pinned_notes:'Keep'}).pinned_notes,'Keep'); assert.equal(emptyAIBible().premise,'');
  assert.equal(aiTargetUnchanged('old','new'),false); assert.equal(aiTargetUnchanged('same','same'),true); assert.equal(aiTargetUnchanged('',''),false);
  assert.match(aiFriendlyError('provider_unconfigured'),/manual/); assert.match(aiFriendlyError('quota_exhausted'),/tetap/); assert.equal(aiJobFinished({id:'j',action:'chat',status:'running'}),false); assert.equal(aiJobFinished({id:'j',action:'chat',status:'failed'}),true);
  assert.match(aiFriendlyError('attachment_limit'),/unggahan screenshot/); assert.equal(aiFriendlyError('attachment_limit').includes('hari ini'),false);
});
test('proposal review exposes real Classic dialogue and Modern choices without a JSON editor',()=>{
  const classic={panels:[{skin:'imessage_glass',doc:{messages:[{text:'Jangan jawab dulu.'}]}}]};
  assert.deepEqual(aiProposalCards(classic)[0].lines,['Jangan jawab dulu.']);
  assert.deepEqual(aiProposalCards({scenes:[{title:'Pilihan',type:'choice',text:'Jawab?',choices:[{text:'Ya',to:'end'}]}]})[0].choices,['Ya']);
  assert.equal(aiProposalCards({unknown:'text'}).length,0);
});

test('manual AI fields validate the same character boundaries as Go before saving',()=>{
  assert.equal(aiBibleError(emptyAIBible({premise:'😀'.repeat(4000)})),'');
  assert.match(aiBibleError(emptyAIBible({premise:'a'.repeat(4001)})),/4.000/);
  assert.match(aiBibleError(emptyAIBible({premise:'a'.repeat(4000),tone:'a'.repeat(4000),world_rules:'a'.repeat(4000),pinned_notes:'a'})),/12.000/);
  assert.equal(aiRecapError('😀'.repeat(1600),'a'.repeat(2400)),'');
  assert.match(aiRecapError('a'.repeat(1601),'Penutup'),/1.600/);
  assert.match(aiRecapError('Ringkasan','a'.repeat(2401)),/2.400/);
  const b: AIBlueprint={title:'Alur',summary:'',approved:false,beats:[{id:'b1',title:'Bagian',description:'Isi',type:'chat',character_keys:[]}]};
  assert.match(aiBlueprintError({...b,title:'a'.repeat(121)}),/120/);
  assert.match(aiBlueprintError({...b,summary:'a'.repeat(1601)}),/1.600/);
  assert.match(aiBlueprintError({...b,beats:[{...b.beats[0],title:'a'.repeat(121)}]}),/120/);
  assert.match(aiBlueprintError({...b,beats:[{...b.beats[0],description:'a'.repeat(1601)}]}),/1.600/);
});

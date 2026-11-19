import test from "node:test";
import assert from "node:assert/strict";
import {AI_SETTING_DEFAULTS, aiSettingsError, readAISettings} from "./ai-studio-settings.ts";
test("AI settings preserve explicit kill switch and reject secret/unknown fields",()=>{
  const value=readAISettings({ai_studio_enabled:false,ai_free_daily_chat_limit:0,api_key:"must-not-return"});
  assert.equal(value.ai_studio_enabled,false);assert.equal(value.ai_free_daily_chat_limit,0);assert.equal("api_key" in value,false);assert.equal(aiSettingsError(value),"");
});
test("AI quota inputs require finite integers and positive processing caps",()=>{
  assert.match(aiSettingsError({...AI_SETTING_DEFAULTS,ai_free_daily_chat_limit:1.5}),/bulat/);
  assert.match(aiSettingsError({...AI_SETTING_DEFAULTS,ai_max_prompt_chars:0}),/lebih besar/);
  assert.match(aiSettingsError({...AI_SETTING_DEFAULTS,ai_vision_digest_max_images_per_episode:16}),/15/);
  assert.match(aiSettingsError({...AI_SETTING_DEFAULTS,ai_max_output_tokens:NaN}),/bulat/);
  assert.match(aiSettingsError({...AI_SETTING_DEFAULTS,ai_max_output_tokens:16001}),/16.000/);
  assert.match(aiSettingsError({...AI_SETTING_DEFAULTS,ai_max_prompt_chars:10001}),/10.000/);
  assert.match(aiSettingsError({...AI_SETTING_DEFAULTS,ai_free_daily_chat_limit:10001}),/10.000/);
});

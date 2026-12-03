export const AI_SETTING_DEFAULTS = {
  ai_studio_enabled: true,
  ai_free_daily_chat_limit: 25, ai_pro_daily_chat_limit: 250,
  ai_free_daily_apply_limit: 3, ai_pro_daily_apply_limit: 35,
  ai_free_daily_digest_limit: 5, ai_pro_daily_digest_limit: 50,
  ai_max_prompt_chars: 1500, ai_vision_digest_max_images_per_episode: 15, ai_max_output_tokens: 6000,
};
export type AIStudioSettings = typeof AI_SETTING_DEFAULTS;
export function readAISettings(raw: Record<string, unknown> = {}): AIStudioSettings {
  const next = {...AI_SETTING_DEFAULTS};
  for (const key of Object.keys(next) as (keyof AIStudioSettings)[]) {
    if (key === "ai_studio_enabled") next[key] = typeof raw[key] === "boolean" ? raw[key] : next[key];
    else if (typeof raw[key] === "number") next[key] = raw[key];
  }
  return next;
}
export function aiSettingsError(value: AIStudioSettings): string {
  for (const [key, setting] of Object.entries(value)) {
    if (key === "ai_studio_enabled") continue;
    if (typeof setting !== "number" || !Number.isSafeInteger(setting) || setting < 0) return "Kuota dan batas AI harus berupa bilangan bulat, minimal 0.";
    if (!key.includes("daily") && setting < 1) return "Batas input, output, dan gambar AI harus lebih besar dari 0.";
    if (key.includes("daily") && setting > 10000) return "Kuota AI harian maksimal 10.000 per aktivitas.";
  }
  if (value.ai_vision_digest_max_images_per_episode > 15) return "Maksimal 15 gambar per pembacaan episode.";
  if (value.ai_max_prompt_chars > 10000) return "Pesan AI maksimal 10.000 karakter.";
  if (value.ai_max_output_tokens > 16000) return "Output AI maksimal 16.000 token per permintaan.";
  return "";
}
export interface AIUsage {
  configured: boolean; provider: string;
  rows: {action: string; status: string; requests: number; input_tokens: number; output_tokens: number}[];
  totals: {requests: number; input_tokens: number; output_tokens: number};
  top_users: {user_id: number; requests: number; input_tokens: number; output_tokens: number}[];
}

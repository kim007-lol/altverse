import { apiGet, apiPost, apiPut, apiPatch, apiDelete } from "@/lib/api-client";
import { aiFriendlyError, aiJobFinished, type AIJob, type AIState, type AIMemory, type AIBlueprint, type AIBible } from "./ai-studio-logic";
type Reply<T> = { success: boolean; data: T; message?: string; statusCode?: number };
export class AIStudioError extends Error {
  constructor(public code: string, message?: string, public retryAfter = 0, public statusCode = 0) { super(aiFriendlyError(code, message)); this.name = "AIStudioError"; }
}
function unwrap<T>(response: Reply<T>): T {
  if (!response.success) {
    const data = response.data as Record<string, unknown> | null;
    throw new AIStudioError(String(data?.code || ""), response.statusCode && response.statusCode < 500 ? response.message : undefined, Number(data?.retry_after_seconds || 0), response.statusCode || 0);
  }
  return response.data;
}
const path = (episodeId: number) => `author/episodes/${episodeId}/ai`;
export const getAIState = async (id: number) => unwrap(await apiGet<AIState>(`${path(id)}/state`, undefined, { forceRefresh: true, allowStaleFallback: false }));
export const getAIMemory = async (id: number) => unwrap(await apiGet<{memory: AIMemory} | AIMemory>(`author/series/${id}/ai/memory`, undefined, { forceRefresh: true, allowStaleFallback: false }));
export const saveAIMemory = async (id: number, revision: number, story_bible: AIBible) => unwrap(await apiPatch<{memory: AIMemory}>(`author/series/${id}/ai/memory`, { expected_memory_revision: revision, story_bible }));
export const saveAIBlueprint = async (id: number, revision: number, blueprint: AIBlueprint) => unwrap(await apiPut(`${path(id)}/blueprint`, { expected_session_revision: revision, blueprint }));
export const startAIJob = async (id: number, action: "chat" | "prepare" | "inline-assist" | "digest", body: Record<string, unknown>) => unwrap(await apiPost<{job: AIJob}>(`${path(id)}/${action}`, body)).job;
export const getAIJob = async (id: number, jobId: string) => unwrap(await apiGet<{job: AIJob}>(`${path(id)}/jobs/${encodeURIComponent(jobId)}`, undefined, { forceRefresh: true, allowStaleFallback: false })).job;
export const getAIJobByRequest = async (id: number, requestId: string) => unwrap(await apiGet<{job: AIJob}>(`${path(id)}/jobs/by-request/${encodeURIComponent(requestId)}`, undefined, { forceRefresh: true, allowStaleFallback: false })).job;
export const cancelAIJob = async (id: number, jobId: string) => unwrap(await apiDelete<{job: AIJob}>(`${path(id)}/jobs/${encodeURIComponent(jobId)}`)).job;
export const applyAIProposal = async (id: number, body: Record<string, unknown>) => unwrap(await apiPost<{applied: boolean; undo_id: string; state: AIState}>(`${path(id)}/apply`, body));
export const undoAIProposal = async (id: number, body: Record<string, unknown>) => unwrap(await apiPost<{undone: boolean; state: AIState}>(`${path(id)}/undo`, body));
export const saveAIRecap = async (id: number, body: Record<string, unknown>) => unwrap(await apiPost<{memory: AIMemory}>(`${path(id)}/recap`, body));
export async function uploadAIAttachment(id: number, file: File, requestId: string) {
  const body = new FormData(); body.append("file", file); body.append("request_id", requestId);
  return unwrap(await apiPost<{attachment: {id: string; mime: string; expires_at: string}}>(`${path(id)}/attachments`, body)).attachment;
}
export async function waitForAIJob(id: number, initial: AIJob, signal: AbortSignal, onUpdate: (job: AIJob) => void) {
  let job = initial;
  const started = Date.now();
  while (!aiJobFinished(job)) {
    if (signal.aborted) throw new DOMException("Aborted", "AbortError");
    if (Date.now() - started > 180_000) throw new AIStudioError("provider_timeout");
    await new Promise<void>((resolve, reject) => {
      const abort = () => { clearTimeout(timer); reject(new DOMException("Aborted", "AbortError")); };
      const timer = setTimeout(() => { signal.removeEventListener("abort", abort); resolve(); }, 2000);
      signal.addEventListener("abort", abort, { once: true });
    });
    if (signal.aborted) throw new DOMException("Aborted", "AbortError");
    job = await getAIJob(id, job.id); onUpdate(job);
  }
  if (job.status !== "succeeded") throw new AIStudioError(job.error_code || "", job.status === "cancelled" ? "Permintaan AI dibatalkan." : undefined);
  return job;
}

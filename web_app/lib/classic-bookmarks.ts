export function panelBookmarkMap(payload: unknown): Record<string, boolean> {
  const envelope = payload && typeof payload === "object"
    ? payload as { bookmarks?: unknown }
    : null;
  const rows = Array.isArray(envelope?.bookmarks)
    ? envelope.bookmarks
    : Array.isArray(payload)
      ? payload
      : [];
  const result: Record<string, boolean> = {};
  for (const row of rows) {
    if (!row || typeof row !== "object") continue;
    const panelUid = (row as { panel_uid?: unknown }).panel_uid;
    if (typeof panelUid === "string" && panelUid.trim()) result[panelUid] = true;
  }
  return result;
}

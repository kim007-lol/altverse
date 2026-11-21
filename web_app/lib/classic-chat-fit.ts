/** Preserve every bubble inside a fixed exported canvas without enlarging short chats. */
export function classicChatFitScale(availableHeight: number, contentHeight: number): number {
  if (availableHeight <= 0 || contentHeight <= 0) return 1;
  return Math.min(1, availableHeight / contentHeight);
}

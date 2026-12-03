import { test } from "node:test";
import assert from "node:assert/strict";
import { classicChatFitScale } from "./classic-chat-fit.ts";
import { classicGroupMemberCount } from "./classic-studio-logic.ts";

test("dense chat scales the complete content into export height while short chats stay full size", () => {
  assert.equal(classicChatFitScale(420, 600), 0.7);
  assert.equal(classicChatFitScale(420, 80), 1);
  assert.equal(classicChatFitScale(420, 0), 1);
  assert.ok(680 * classicChatFitScale(420, 680) <= 420);
});
test("group count combines explicit members with legacy speakers without counting duplicates or system rows", () => {
  assert.equal(classicGroupMemberCount({ contactId: "bunda", participantKeys: ["bunda", "ayah"], messages: [
    { id: "1", senderId: "bunda", text: "Hai", isMe: false },
    { id: "2", senderId: "dimas", text: "Ya", isMe: false },
    { id: "3", senderId: "kirana", text: "Ya", isMe: false },
    { id: "4", senderId: "rt", text: "Ya", isMe: false },
    { id: "5", kind: "separator", senderId: "system", text: "Besok", isMe: false },
  ] }), 5);
});

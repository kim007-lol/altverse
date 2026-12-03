import test from "node:test";
import assert from "node:assert/strict";
import {
  STATIC_QRIS_PAYLOAD,
  crc16Ccitt,
  generateDynamicQris,
  formatRupiah,
  isUploadedProofUrl,
  paymentRemainingSeconds,
  formatPaymentCountdown,
} from "./qris-helper.ts";

test("QRIS Helper Parity with Flutter", async (t) => {
  await t.test("receipt namespace excludes checkout links and traversal", () => {
    assert.equal(isUploadedProofUrl("proofs/receipt.png"), true);
    assert.equal(isUploadedProofUrl("https://img.altverse.web.id/proofs/receipt.png"), true);
    assert.equal(isUploadedProofUrl("https://app.midtrans.com/snap/order"), false);
    assert.equal(isUploadedProofUrl("proofs/../secret.png"), false);
    assert.equal(isUploadedProofUrl(""), false);
  });
  await t.test("static payload CRC matches ECD0", () => {
    const withoutCrc = STATIC_QRIS_PAYLOAD.substring(0, STATIC_QRIS_PAYLOAD.length - 4);
    const crc = crc16Ccitt(withoutCrc);
    assert.equal(crc, "ECD0");
  });

  await t.test("embeds dynamic amount in Tag 54 and recalculates CRC", () => {
    const dynamic = generateDynamicQris(29000);
    assert.match(dynamic, /540529000/);
    assert.match(dynamic, /010212/);
    assert.notEqual(dynamic, STATIC_QRIS_PAYLOAD);

    // Verify recalculation of CRC on generated payload
    const withoutCrc = dynamic.substring(0, dynamic.length - 4);
    const expectedCrc = dynamic.substring(dynamic.length - 4);
    assert.equal(crc16Ccitt(withoutCrc), expectedCrc);
  });

  await t.test("formatRupiah formats properly with dots", () => {
    assert.equal(formatRupiah(10000), "10.000");
    assert.equal(formatRupiah(249000), "249.000");
  });
});

test("QRIS deadline resumes from absolute server expiry and never becomes negative", () => {
  const deadline = "2026-11-22T08:00:00Z";
  assert.equal(paymentRemainingSeconds(deadline, Date.parse("2026-11-22T07:00:00Z")), 3600);
  assert.equal(paymentRemainingSeconds(deadline, Date.parse("2026-11-22T07:59:59.500Z")), 1);
  assert.equal(paymentRemainingSeconds(deadline, Date.parse(deadline)), 0);
  assert.equal(paymentRemainingSeconds(deadline, Date.parse("2026-11-23T08:00:00Z")), 0);
  assert.equal(paymentRemainingSeconds(undefined, Date.now()), null);
  assert.equal(paymentRemainingSeconds("broken", Date.now()), null);
  assert.equal(formatPaymentCountdown(3601), "01:00:01");
});


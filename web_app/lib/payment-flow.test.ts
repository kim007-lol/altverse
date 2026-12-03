import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import ts from "typescript";
import translationFixtures from "../tests/fixtures/translation.cjs";
import * as badgeTierVisuals from "./badge-tier-visuals.ts";
import { translateServerMessage } from "./i18n/index.ts";
import { isUploadedProofUrl, paymentRemainingSeconds, formatPaymentCountdown, QRIS_MERCHANT_NAME, QRIS_NMID } from "./qris-helper.ts";

// Execute the actual TSX event handlers without a DOM or additional dependencies.
// Only React hooks/JSX and external services are substituted; payment logic is not.
function harness(file: string, overrides: Record<string, any> = {}) {
  const slots: any[] = [];
  let cursor = 0;
  const effects: (() => any)[] = [];
  let mounting = true;
  const jsx = (type: any, props: any) => ({ type, props });
  const react = {
    useState(initial: any) {
      const i = cursor++;
      if (!(i in slots)) slots[i] = typeof initial === "function" ? initial() : initial;
      return [slots[i], (next: any) => { slots[i] = typeof next === "function" ? next(slots[i]) : next; }];
    },
    useRef(initial: any) {
      const i = cursor++;
      if (!(i in slots)) slots[i] = { current: initial };
      return slots[i];
    },
    useEffect(effect: () => any) { if (mounting) effects.push(effect); },
  };
  const errors: string[] = [];
  const calls: any[] = [];
  const services: Record<string, any> = {
    apiGet: async () => ({ success: true, data: [] }),
    apiPost: async (...args: any[]) => { calls.push(args); return { success: true, data: { order_id: "ORDER-1", total_transfer_idr: 76000, amount_idr: 16000 } }; },
    getCached: () => null,
    ...overrides,
  };
  const modules: Record<string, any> = {
    react,
    "react/jsx-runtime": { jsx, jsxs: jsx, Fragment: "fragment" },
    "next/link": { default: "a" },
    "lucide-react": new Proxy({}, { get: (_, name) => String(name) }),
    sonner: { toast: { error: (m: string) => errors.push(m), info() {}, success() {} } },
    "@/lib/api-client": services,
    "@/lib/auth-store": { useAuthStore: () => ({ user: { name: "Tester" }, refreshProfile: async () => {} }) },
    "@/lib/theme-store": { useThemeStore: (select: any) => select({ tokens: {} }) },
    "@/lib/use-translation": { useTranslation: () => translationFixtures.translationFixture("id") },
    "@/lib/badge-tier-visuals": badgeTierVisuals,
    "@/lib/i18n": { translateServerMessage },
    "@/lib/qris-helper": { generateDynamicQris: () => "unchanged-payload", formatRupiah: String, isUploadedProofUrl, paymentRemainingSeconds, formatPaymentCountdown, QRIS_MERCHANT_NAME, QRIS_NMID },
    "@/components/layout/app-shell": { AppShell: "shell" },
    "@/components/shared/qris-payment-modal": { QrisPaymentModal: "payment-modal" },
  };
  const source = readFileSync(new URL(file, import.meta.url), "utf8");
  const compiled = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX, esModuleInterop: true } }).outputText;
  const exports: any = {};
  new Function("require", "exports", compiled)((name: string) => {
    assert.ok(name in modules, `Unexpected dependency: ${name}`);
    return modules[name];
  }, exports);
  const Component = exports.default ?? exports.QrisPaymentModal;
  return {
    calls, errors, services,
    render(props: any = {}) { cursor = 0; const tree = Component(props); mounting = false; return tree; },
    async mountEffects() { for (const effect of effects) effect(); await new Promise<void>(resolve => setImmediate(resolve)); },
  };
}

function nodes(tree: any): any[] {
  if (!tree || typeof tree !== "object") return [];
  if (Array.isArray(tree)) return tree.flatMap(nodes);
  return [tree, ...nodes(tree.props?.children)];
}
function text(tree: any): string {
  if (typeof tree === "string" || typeof tree === "number") return String(tree);
  if (!tree) return "";
  if (Array.isArray(tree)) return tree.map(text).join(" ");
  return text(tree.props?.children);
}
function button(tree: any, label: string) {
  const found = nodes(tree).find(n => n.type === "button" && text(n).includes(label));
  assert.ok(found, `Missing button: ${label}`);
  return found.props;
}
function modal(tree: any) { return nodes(tree).find(n => n.type === "payment-modal")?.props; }
function deferred() {
  let resolve!: (value: any) => void;
  const promise = new Promise<any>(r => { resolve = r; });
  return { promise, resolve };
}
const pages = [
  { name: "Pro", file: "../app/author/pro/page.tsx", endpoint: "author/pro/subscribe", packageId: "pro_3m", amount: 76000 },
  { name: "wallet", file: "../app/wallet/page.tsx", endpoint: "reader/topup/create", packageId: "pkg_100", amount: 16000 },
];
function start(h: ReturnType<typeof harness>, name: string) {
  if (name === "Pro") {
    button(h.render(), "Bayar Sekarang").onClick();
    return button(h.render(), "Lanjut Bayar QRIS").onClick;
  }
  button(h.render(), "Rp").onClick();
  return button(h.render(), "Lanjut Bayar").onClick;
}

for (const page of pages) {
  for (const [label, response] of Object.entries({
    rejected: { success: false, message: "Server rejected", data: { order_id: "UNTRUSTED" } },
    missing: { success: true, data: null },
    empty: { success: true, data: { order_id: " " } },
    idOnly: { success: true, data: { id: 42 } },
    offline: null,
  })) {
    test(`${page.name}: ${label} order never opens payable modal`, async () => {
      const h = harness(page.file, { apiPost: async () => { if (!response) throw new Error("offline"); return response; } });
      await start(h, page.name)();
      assert.ok(!modal(h.render())?.isOpen);
      assert.equal(h.errors.length, 1);
    });
  }
  test(`${page.name}: uses source contract and server amount`, async () => {
    const h = harness(page.file);
    await start(h, page.name)();
    assert.equal(h.calls[0][0], page.endpoint);
    assert.deepEqual(h.calls[0][1], { package_id: page.packageId, ...(page.name === "wallet" ? { payment_method: "manual_qris" } : {}) });
    const payment = modal(h.render());
    assert.equal(payment.orderId, "ORDER-1");
    assert.equal(payment.amountIdr, page.amount);
  });
  test(`${page.name}: duplicate create clicks issue one request`, async () => {
    const pending = deferred();
    let count = 0;
    const h = harness(page.file, { apiPost: () => { count++; return pending.promise; } });
    const click = start(h, page.name);
    const first = click();
    const second = click();
    pending.resolve({ success: false, message: "Rejected" });
    await Promise.all([first, second]);
    assert.equal(count, 1);
  });
  test(`${page.name}: proof uses order path, busy guard, false on failure and true on retry`, async () => {
    const h = harness(page.file);
    await start(h, page.name)();
    const pending = deferred();
    const uploads: any[] = [];
    h.services.apiPost = (...args: any[]) => { uploads.push(args); return pending.promise; };
    const upload = modal(h.render()).onUploadProof;
    const file = new File(["proof"], "proof.png", { type: "image/png" });
    const first = upload(file);
    assert.equal(modal(h.render()).isUploadingProof, true);
    assert.equal(await upload(file), false);
    assert.equal(uploads.length, 1);
    assert.equal(uploads[0][0], "topup/ORDER-1/proof");
    assert.equal(uploads[0][1].get("file"), file);
    pending.resolve({ success: false, statusCode: 429, message: "Tunggu 10 detik sebelum mengirim bukti lagi." });
    assert.equal(await first, false);
    assert.equal(modal(h.render()).isUploadingProof, false);
    assert.equal(modal(h.render()).isOpen, true);
    assert.equal(modal(h.render()).proofUploadMessage, "Tunggu 10 detik sebelum mengirim bukti lagi.");
    h.services.apiPost = async () => ({ success: true });
    assert.equal(await modal(h.render()).onUploadProof(file), true);
  });
}

test("wallet keeps an accepted order when history refresh fails", async () => {
  const h = harness(pages[1].file, { apiGet: async () => { throw new Error("history unavailable"); } });
  await start(h, "wallet")();
  const payment = modal(h.render());
  assert.equal(payment?.isOpen, true);
  assert.equal(payment.orderId, "ORDER-1");
  assert.equal(h.errors.length, 0);
});

test("wallet always opens manual QRIS popup without a gateway action", async () => {
  const h = harness(pages[1].file, {
    apiPost: async () => ({ success: true, data: { order_id: "ORDER-1", amount_idr: 16000, payment_url: "https://pay.example/order" } }),
    apiGet: async (path: string) => path === "topup/ORDER-1"
      ? { success: true, data: { status: "pending" } }
      : { success: true, data: [] },
  });
  await start(h, "wallet")();
  const payment = modal(h.render());
  assert.equal(payment.paymentUrl, undefined);
  assert.equal(payment.onCheckPayment, undefined);
  assert.equal(payment.isOpen, true);
  assert.equal(typeof payment.onUploadProof, "function");
});

test("Pro creates the subscription order only after explicit package confirmation", async () => {
  const h = harness(pages[0].file);
  button(h.render(), "Bayar Sekarang").onClick();
  assert.equal(h.calls.length, 0);
  button(h.render(), "Batal").onClick();
  assert.equal(h.calls.length, 0);
  button(h.render(), "Bayar Sekarang").onClick();
  await button(h.render(), "Lanjut Bayar QRIS").onClick();
  assert.equal(h.calls[0][0], "author/pro/subscribe");
});

test("Pro reads days_left from status", async () => {
  const h = harness(pages[0].file, { apiGet: async () => ({ success: true, data: { is_author_pro: true, days_left: 27, author_pro_until: "2026-12-01" } }) });
  h.render();
  await h.mountEffects();
  assert.ok(text(h.render()).includes("27 Hari"));
});

const modalFile = "../components/shared/qris-payment-modal.tsx";
const modalProps = { isOpen: true, orderId: "ORDER-1", title: "Payment", packageName: "Package", amountIdr: 29000 };
test("expired QRIS hides new payment but retains receipt submission", () => {
  const h = harness(modalFile);
  const tree = h.render({ ...modalProps, expiresAt: "2020-01-01T00:00:00Z", onUploadProof: async () => true });
  assert.ok(text(tree).includes("Waktu pembayaran berakhir"));
  assert.ok(!nodes(tree).some(n => n.type === "img" && n.props.alt === "QRIS pembayaran Altverse"));
  assert.equal(button(tree, "Kirim bukti transfer").disabled, false);
  assert.ok(text(tree).includes("Jika sudah membayar"));
});
for (const result of [false, undefined, true, "throw"]) {
  test(`modal clears proof only on explicit success (${String(result)})`, async () => {
    const h = harness(modalFile);
    const props = { ...modalProps, onUploadProof: async () => { if (result === "throw") throw new Error("offline"); return result; } };
    const file = new File(["proof"], "proof.png");
    nodes(h.render(props)).find(n => n.type === "input").props.onChange({ target: { files: [file] } });
    await button(h.render(props), "Kirim").onClick();
    assert.equal(text(h.render(props)).includes("proof.png"), result !== true);
  });
}
test("modal blocks duplicate submission, file replacement, and close while uploading", async () => {
  const h = harness(modalFile);
  const pending = deferred();
  let count = 0;
  const props = { ...modalProps, onUploadProof: () => { count++; return pending.promise; } };
  nodes(h.render(props)).find(n => n.type === "input").props.onChange({ target: { files: [new File(["x"], "proof.png")] } });
  const click = button(h.render(props), "Kirim").onClick;
  const first = click();
  const second = click();
  const tree = h.render(props);
  assert.equal(button(tree, "Mengunggah").disabled, true);
  assert.equal(nodes(tree).find(n => n.type === "input").props.disabled, true);
  assert.equal(nodes(tree).find(n => n.type === "button").props.disabled, true);
  pending.resolve(true);
  await Promise.all([first, second]);
  assert.equal(count, 1);
});
test("modal refuses to render QR without an order", () => {
  const h = harness(modalFile);
  assert.equal(h.render({ ...modalProps, orderId: undefined }), null);
});

test("payment modal keeps both actions in a persistent footer", () => {
  const h = harness(modalFile);
  const tree = h.render({ ...modalProps, onUploadProof: async () => true });
  const footer = nodes(tree).find(n => n.type === "footer");
  assert.ok(footer, "payment actions must be outside the scrolling content");
  assert.equal(button(footer, "Kirim bukti transfer").disabled, false);
  assert.equal(button(footer, "Chat WhatsApp Admin").disabled, true);
  assert.ok(!/Web Admin|callback|backend|panel/i.test(text(tree)));
});

test("manual payment offers WhatsApp only after screenshot upload succeeds", async () => {
  const h = harness(modalFile);
  let uploaded = false;
  const props = { ...modalProps, onUploadProof: async () => uploaded };
  assert.equal(button(h.render(props), "Chat WhatsApp Admin").disabled, true);
  nodes(h.render(props)).find(n => n.type === "input").props.onChange({ target: { files: [new File(["proof"], "proof.png", { type: "image/png" })] } });
  uploaded = true;
  await button(h.render(props), "Kirim").onClick();
  assert.ok(nodes(h.render(props)).some(n => n.type === "a" && text(n).includes("Chat WhatsApp Admin")));
  assert.ok(text(h.render(props)).includes("Menunggu verifikasi"));
  nodes(h.render(props)).find(n => n.type === "input").props.onChange({ target: { files: [new File(["retry"], "replacement.png")] } });
  assert.ok(nodes(h.render(props)).some(n => n.type === "a" && text(n).includes("Chat WhatsApp Admin")));
});

test("replacement keeps stored proof and one selected file when cooldown rejects upload", async () => {
  const h = harness(modalFile);
  let accepted = false;
  const received: File[] = [];
  const props = { ...modalProps, initialProofUrl: "proofs/current.png",
    proofUploadMessage: "Tunggu 10 detik sebelum mengirim bukti lagi.",
    onUploadProof: async (file: File) => { received.push(file); return accepted; } };
  assert.ok(text(h.render(props)).includes("Mengirim bukti baru akan mengganti bukti sebelumnya untuk pesanan ini."));
  assert.ok(button(h.render(props), "Ganti bukti transfer"));
  const first = new File(["one"], "one.png");
  nodes(h.render(props)).find(n => n.type === "input").props.onChange({ target: { files: [first, new File(["two"], "two.png")] } });
  await button(h.render(props), "Kirim bukti pengganti").onClick();
  assert.deepEqual(received, [first]);
  assert.ok(text(h.render(props)).includes("one.png"));
  assert.ok(!text(h.render(props)).includes("two.png"));
  assert.ok(text(h.render(props)).includes("Tunggu 10 detik"));
  assert.ok(nodes(h.render(props)).some(n => n.type === "a" && text(n).includes("Chat WhatsApp Admin")));
  accepted = true;
  await button(h.render(props), "Kirim bukti pengganti").onClick();
  assert.ok(!text(h.render(props)).includes("one.png"));
});

test("modal restores uploaded screenshot proof but rejects legacy checkout URL", () => {
  for (const [url, valid] of [
    ["proofs/receipt.png", true],
    ["https://img.altverse.web.id/proofs/receipt.png", true],
    ["https://app.midtrans.com/snap/v2/vtweb/order", false],
  ] as const) {
    const h = harness(modalFile);
    const tree = h.render({ ...modalProps, initialProofUrl: url, onUploadProof: async () => true });
    const link = nodes(tree).find(n => n.type === "a" && text(n).includes("Chat WhatsApp Admin"));
    assert.equal(Boolean(link), valid);
  }
});

test("wallet history reopens the saved receipt without requiring another upload", async () => {
  const proof = "https://img.altverse.web.id/proofs/saved.png";
  const h = harness(pages[1].file, { apiGet: async (path: string) => ({ success: true,
    data: path === "reader/topup/history" ? [{ order_id: "OLD-ORDER", amount_idr: 15000,
      coins: 100, status: "pending", proof_url: proof }] : {} }) });
  h.render();
  await h.mountEffects();
  button(h.render(), "Bayar / Upload Bukti").onClick();
  assert.equal(modal(h.render()).initialProofUrl, proof);
  assert.equal(modal(h.render()).orderId, "OLD-ORDER");
});

test("Pro pending payment reopens the saved receipt", async () => {
  const proof = "proofs/pro-saved.png";
  const h = harness(pages[0].file, { apiGet: async () => ({ success: true, data: {
    pending_order: { order_id: "PRO-OLD", amount_idr: 75000, duration_days: 90, proof_url: proof },
  } }) });
  h.render();
  await h.mountEffects();
  button(h.render(), "Lanjutkan pembayaran").onClick();
  assert.equal(modal(h.render()).initialProofUrl, proof);
  assert.equal(modal(h.render()).orderId, "PRO-OLD");
});

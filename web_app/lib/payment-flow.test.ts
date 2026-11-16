import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import ts from "typescript";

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
    "lucide-react": new Proxy({}, { get: (_, name) => String(name) }),
    sonner: { toast: { error: (m: string) => errors.push(m), info() {}, success() {} } },
    "@/lib/api-client": services,
    "@/lib/auth-store": { useAuthStore: () => ({ user: { name: "Tester" }, refreshProfile: async () => {} }) },
    "@/lib/theme-store": { useThemeStore: (select: any) => select({ tokens: {} }) },
    "@/lib/qris-helper": { generateDynamicQris: () => "unchanged-payload", formatRupiah: String },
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
  if (name === "Pro") return button(h.render(), "Bayar Sekarang").onClick;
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
    assert.deepEqual(h.calls[0][1], { package_id: page.packageId });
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
    pending.resolve({ success: false, message: "Upload rejected" });
    assert.equal(await first, false);
    assert.equal(modal(h.render()).isUploadingProof, false);
    assert.equal(modal(h.render()).isOpen, true);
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

test("Pro reads days_left from status", async () => {
  const h = harness(pages[0].file, { apiGet: async () => ({ success: true, data: { is_author_pro: true, days_left: 27, author_pro_until: "2026-12-01" } }) });
  h.render();
  await h.mountEffects();
  assert.ok(text(h.render()).includes("27 Hari"));
});

const modalFile = "../components/shared/qris-payment-modal.tsx";
const modalProps = { isOpen: true, orderId: "ORDER-1", title: "Payment", packageName: "Package", amountIdr: 29000 };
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

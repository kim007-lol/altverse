// E2E smoke test untuk tiga hal yang diminta: login/auth, notifikasi (REST +
// realtime WebSocket), dan "yang berhubungan dengan Google".
//
//   node scripts/e2e_auth_notify.mjs
//   BASE=http://127.0.0.1:8090/api/v1 node scripts/e2e_auth_notify.mjs
//
// Test ini MEMILIKI efek ke database: membuat akun e2e-<waktu>@example.test
// (reader + author), satu admin (seeder), penyesuaian koin, dua tip, satu
// broadcast target=reader, enam toggle follow, satu serial + episode premium
// yang diterbitkan lalu DIHAPUS lagi di bagian 6c, satu unlock episode, klaim
// hadiah harian, dan satu klaim misi. Semua objek baru milik akun e2e - tidak
// menyentuh data siapa pun.
//
// Keranjang rate-limit auth = 10 request/menit per IP. Panggilan
// register/login/refresh sengaja dijaga di bawah 10, dan ada jeda satu jendela
// penuh sebelum bagian yang butuh auth lagi.

const BASE = process.env.BASE ?? "http://127.0.0.1:8090/api/v1";
const ROOT = new URL(BASE).origin;
const RUN = Date.now();
const email = (who) => `e2e-${who}-${RUN}@example.test`;
const PASSWORD = "Password123!";

let pass = 0;
let fail = 0;
let todoCount = 0;
const failures = [];
const notes = [];
const todos = [];
const xpasses = [];
// Tipe notifikasi yang benar-benar terbukti menghasilkan baris DB di run ini.
// Bagian 9 memakainya supaya audit produser tidak lagi hardcoded.
const proven = new Set();
// Cermin services.DefaultNotificationTypes. Daftar eksplisit (bukan sekadar
// hitung panjang) supaya tipe yang hilang/terganti nama langsung ketahuan;
// `announcement` ikut karena broadcast admin memakai tipe itu.
const CANONICAL_NOTIF_TYPES = [
  "new_follower", "new_comment", "comment_reply", "comment_like",
  "episode_like", "series_like", "new_episode", "episode_unlock",
  "tip_received", "mission_complete", "badge_earned", "level_up",
  "daily_reward", "announcement",
];

function check(name, ok, detail) {
  if (ok) {
    pass++;
    console.log(`  PASS  ${name}${detail ? ` - ${detail}` : ""}`);
  } else {
    fail++;
    failures.push(`${name}${detail ? ` - ${detail}` : ""}`);
    console.log(`  FAIL  ${name}${detail ? ` - ${detail}` : ""}`);
  }
}

// todo() = harapan yang belum bisa lulus karena fiturnya memang belum ada di
// backend (bukan regresi). Tidak dihitung gagal, tapi tetap dicetak supaya
// celahnya tidak hilang. Kalau suatu saat fitur dipasang, ia muncul sebagai
// XPASS dan tinggal dipromosikan jadi check() biasa.
function todo(name, ok, detail) {
  if (ok) {
    xpasses.push(name);
    console.log(`  XPASS ${name} - ternyata sudah terpasang! ${detail ?? ""}`);
  } else {
    todoCount++;
    todos.push(`${name}${detail ? ` - ${detail}` : ""}`);
    console.log(`  TODO  ${name} - ${detail ?? "fitur belum terpasang"}`);
  }
}

// note() = pengamatan yang tidak dinilai lulus/gagal: perilaku benar tapi
// layak dicatat, atau batasan yang sudah didokumentasikan sebelumnya.
function note(name, detail) {
  notes.push(`${name}${detail ? ` - ${detail}` : ""}`);
  console.log(`  i     ${name}${detail ? ` - ${detail}` : ""}`);
}

function section(title) {
  console.log(`\n── ${title} ${"─".repeat(Math.max(0, 62 - title.length))}`);
}

async function req(method, path, { token, body, headers } = {}) {
  const h = { ...headers };
  if (token) h.Authorization = `Bearer ${token}`;
  if (body !== undefined) h["Content-Type"] = "application/json";
  const url = path.startsWith("/api/") || path.startsWith("/health") || path.startsWith("/ws")
    ? `${ROOT}${path}`
    : `${BASE}${path}`;
  const res = await fetch(url, {
    method,
    headers: h,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  let json = null;
  try {
    json = JSON.parse(text);
  } catch {
    /* respons bukan JSON (404 teks, dsb.) */
  }
  return { status: res.status, json, text, headers: res.headers };
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/**
 * Cek apakah sebuah tipe notifikasi pernah tercatat untuk penerima.
 * Menghapus kebutuhan akan filter tipe di sisi server: cukup scan 4 halaman
 * pertama (per_page maks 50) - cukup untuk akun e2e yang baru dibuat.
 */
async function hasNotifOfType(token, type, maxPages = 4) {
  for (let page = 1; page <= maxPages; page++) {
    const r = await req("GET", `/notifications?page=${page}&per_page=50`, { token });
    const items = r.json?.data?.data ?? [];
    if (!Array.isArray(items) || items.length === 0) return false;
    if (items.some((i) => i?.type === type)) return true;
    if (items.length < 50) return false;
  }
  return false;
}

/** Jumlah badge yang sudah dimiliki user saat ini. */
async function badgeCount(token) {
  const r = await req("GET", "/gamification/badges/me", { token });
  const items = r.json?.data?.badges ?? r.json?.data?.data ?? r.json?.data ?? [];
  return Array.isArray(items) ? items.length : NaN;
}

/** Buka WebSocket dan kumpulkan frame yang masuk. */
function openSocket(query) {
  const ws = new WebSocket(`${ROOT}/ws${query ?? ""}`);
  const messages = [];
  let closed = null;
  ws.addEventListener("message", (e) => messages.push(e.data));
  ws.addEventListener("close", (e) => (closed = { code: e.code ?? -1, reason: e.reason ?? "" }));
  ws.addEventListener("error", () => {
    closed = closed ?? { code: -1, reason: "handshake error" };
  });
  return {
    messages,
    get closed() {
      return closed;
    },
    async waitFor(pred, ms = 5000) {
      const until = Date.now() + ms;
      while (Date.now() < until) {
        for (const m of messages) {
          let parsed = null;
          try {
            parsed = JSON.parse(m);
          } catch {
            continue;
          }
          if (pred(parsed)) return parsed;
        }
        await sleep(100);
      }
      return null;
    },
    close: () => {
      try {
        ws.close();
      } catch {
        /* sudah tertutup */
      }
    },
  };
}

let adminToken = "";

const run = async () => {
  console.log(`E2E ${BASE}  (run ${RUN})`);

  // ── 0. Observability dasar ────────────────────────────────────────────────
  section("0. Health & readiness");
  {
    const health = await req("GET", "/health");
    check("GET /health = 200 {status:ok}", health.status === 200 && health.json?.status === "ok", `HTTP ${health.status} ${health.text.slice(0, 60)}`);

    const ready = await req("GET", "/health/ready");
    const body = ready.json?.data ?? ready.json ?? {};
    const probes = body.checks ?? {};
    check(
      "GET /health/ready = 200 dan probe database+redis hijau",
      ready.status === 200 && String(probes.database).startsWith("ok") && String(probes.redis).startsWith("ok"),
      `HTTP ${ready.status} checks=${JSON.stringify(probes)}`
    );
    check("ready membuka antrean gamifikasi (ran/dropped/pending)", body.gamification_queue !== undefined, JSON.stringify(body.gamification_queue ?? null));
    check("ready melaporkan uptime + goroutines", body.uptime_seconds !== undefined && body.goroutines !== undefined, `uptime=${body.uptime_seconds} goroutines=${body.goroutines}`);
  }

  // ── 1. Register & login ───────────────────────────────────────────────────
  section("1. Register / login");
  const reader = { email: email("reader") };
  const author = { email: email("author") };
  {
    const reg = await req("POST", "/auth/register", {
      body: { name: "E2E Reader", email: reader.email, password: PASSWORD, role: "reader" },
    });
    reader.token = reg.json?.data?.access_token;
    reader.refresh = reg.json?.data?.refresh_token;
    reader.id = reg.json?.data?.user?.id;
    check(
      "register reader = 201 + token pair (auto-login)",
      reg.status === 201 && !!reader.token && !!reader.refresh && reader.id > 0,
      `HTTP ${reg.status} user_id=${reader.id}`
    );
    check("respons register tidak memuat hash password", !reg.text.includes("$2a$") && reg.json?.data?.user?.password === undefined, "cek string $2a$ di body");

    const regA = await req("POST", "/auth/register", {
      body: { name: "E2E Author", email: author.email, password: PASSWORD, role: "author", pen_name: "E2E Pen" },
    });
    author.token = regA.json?.data?.access_token;
    author.refresh = regA.json?.data?.refresh_token;
    author.id = regA.json?.data?.user?.id;
    check("register role=author tersimpan sebagai author", regA.status === 201 && regA.json?.data?.user?.role === "author", `HTTP ${regA.status} role=${regA.json?.data?.user?.role}`);

    const dup = await req("POST", "/auth/register", { body: { name: "E2E Reader", email: reader.email, password: PASSWORD } });
    check("email duplikat = 409 pesan Indonesia", dup.status === 409 && /sudah terdaftar/i.test(JSON.stringify(dup.json)), `HTTP ${dup.status}`);

    const weak = await req("POST", "/auth/register", { body: { name: "E2E Weak", email: email("weak"), password: "short" } });
    check("password < 8 karakter = 422 errors.password", weak.status === 422 && !!weak.json?.errors?.password, `HTTP ${weak.status}`);

    const login = await req("POST", "/auth/login", { body: { email: reader.email, password: PASSWORD } });
    reader.token = login.json?.data?.access_token ?? reader.token;
    reader.refresh = login.json?.data?.refresh_token ?? reader.refresh;
    check("login benar = 200 + user + token pair", login.status === 200 && !!login.json?.data?.access_token, `HTTP ${login.status}`);

    const badPw = await req("POST", "/auth/login", { body: { email: reader.email, password: "SalahSekali1!" } });
    const noUser = await req("POST", "/auth/login", { body: { email: email("ghost"), password: PASSWORD } });
    const msg = (r) => r.json?.message ?? "";
    check("password salah = 401", badPw.status === 401 && /email atau kata sandi/i.test(msg(badPw)), `HTTP ${badPw.status} "${msg(badPw)}"`);
    check("email tak dikenal = 401 pesan IDENTIK (tanpa enumerasi)", noUser.status === 401 && msg(noUser) === msg(badPw), `"${msg(noUser)}"`);

    const admin = await req("POST", "/auth/login", { body: { email: "admin@aureader.com", password: process.env.ADMIN_PASSWORD || "Admin@1234" } });
    adminToken = admin.json?.data?.access_token ?? "";
    check("login admin hasil seeder = 200", admin.status === 200 && !!adminToken, `HTTP ${admin.status}`);
    // total pemakaian bucket auth sampai sini: 9
  }

  // ── 2. Middleware auth & rotasi refresh token ─────────────────────────────
  section("2. Middleware auth & rotasi refresh token");
  {
    const me = await req("GET", "/auth/me", { token: reader.token });
    check("GET /auth/me = 200 dan email milik sendiri", me.status === 200 && me.json?.data?.email === reader.email, `HTTP ${me.status} keys=${Object.keys(me.json?.data ?? {}).join(",")}`);

    const meRefresh = await req("GET", "/auth/me", { token: reader.refresh });
    check("refresh token tidak diterima sebagai access token = 401", meRefresh.status === 401, `HTTP ${meRefresh.status}`);

    const meGarbage = await req("GET", "/auth/me", { token: "ini.bukan.jwt" });
    check("token rusak = 401", meGarbage.status === 401, `HTTP ${meGarbage.status}`);

    const noHeader = await req("GET", "/auth/me");
    check("tanpa header Authorization = 401", noHeader.status === 401, `HTTP ${noHeader.status}`);

    const r1 = await req("POST", "/auth/refresh", { body: { refresh_token: reader.refresh } });
    check("refresh = 200 token pair baru", r1.status === 200 && !!r1.json?.data?.access_token && r1.json?.data?.refresh_token !== reader.refresh, `HTTP ${r1.status}`);
    reader.token = r1.json?.data?.access_token ?? reader.token;
    reader.refreshFresh = r1.json?.data?.refresh_token;

    const reuse = await req("POST", "/auth/refresh", { body: { refresh_token: reader.refresh } });
    check("refresh lama dipakai ulang = 401 (rotasi per JTI)", reuse.status === 401, `HTTP ${reuse.status} "${reuse.json?.message ?? ""}"`);
    // bucket auth sekarang 11 → berikutnya sudah pasti 429, dipakai untuk test ke-3

    const switched = await req("POST", "/auth/switch-role", { token: reader.token, body: { role: "author", pen_name: "E2E Switched" } });
    check("switch-role reader→author = 200 + pair baru", switched.status === 200 && switched.json?.data?.role === "author" && !!switched.json?.data?.access_token, `HTTP ${switched.status} role=${switched.json?.data?.role}`);

    const back = await req("POST", "/auth/switch-role", { token: switched.json?.data?.access_token, body: { role: "reader" } });
    check("switch-role kembali reader = 200", back.status === 200 && back.json?.data?.role === "reader", `HTTP ${back.status} role=${back.json?.data?.role}`);
    if (back.json?.data?.access_token) reader.token = back.json.data.access_token;

    const badRole = await req("POST", "/auth/switch-role", { token: reader.token, body: { role: "admin" } });
    check("switch-role ke admin ditolak (role admin hanya lewat seeder)", badRole.status === 400 || badRole.status === 422, `HTTP ${badRole.status}`);
  }

  // ── 3. Rate limit ─────────────────────────────────────────────────────────
  section("3. Rate limit bucket auth");
  {
    const extra = [];
    for (let i = 0; i < 6; i++) {
      extra.push(await req("POST", "/auth/login", { body: { email: reader.email, password: "SalahSekali1!" } }));
    }
    const codes = extra.map((e) => e.status);
    const hit = extra.find((e) => e.status === 429);
    check("login beruntun melewati kuota 10/menit → 429", !!hit, codes.join(","));
    check("429 membawa Retry-After + X-RateLimit-*", !!hit?.headers.get("retry-after") && !!hit?.headers.get("x-ratelimit-limit"), `Retry-After=${hit?.headers.get("retry-after")} limit=${hit?.headers.get("x-ratelimit-limit")} remaining=${hit?.headers.get("x-ratelimit-remaining")}`);
    check("body 429 memakai envelope {success:false,...}", hit?.json?.success === false, JSON.stringify(hit?.json ?? hit?.text?.slice(0, 90) ?? null));

    const apiCodes = [];
    for (let i = 0; i < 3; i++) apiCodes.push((await req("GET", "/notifications", { token: author.token })).status);
    check("keranjang API reader TIDAK ikut habis (bucket terpisah)", apiCodes.every((s) => s === 200), apiCodes.join(","));
  }

  console.log("\n  … menunggu jendela rate-limit auth reset (65 detik) …");
  await sleep(65000);

  // ── 4. Notifikasi via REST ────────────────────────────────────────────────
  section("4. Notifikasi - kontrak REST");
  {
    const list = await req("GET", "/notifications?role=author", { token: author.token });
    check(
      "GET /notifications = 200 + data/unread_count/total/page/per_page",
      list.status === 200 && Array.isArray(list.json?.data?.data) && typeof list.json?.data?.unread_count === "number",
      `HTTP ${list.status} keys=${Object.keys(list.json?.data ?? {}).join(",")}`
    );

    const unread = await req("GET", "/notifications/unread-count", { token: author.token });
    check("GET /notifications/unread-count = 200 {unread_count}", unread.status === 200 && typeof unread.json?.data?.unread_count === "number", `HTTP ${unread.status}`);

    const prefs = await req("GET", "/notifications/preferences", { token: author.token });
    const prefKeys = Object.keys(prefs.json?.data ?? {});
    const missingCatalog = CANONICAL_NOTIF_TYPES.filter((t) => !prefKeys.includes(t));
    check(
      `GET preferences = ${CANONICAL_NOTIF_TYPES.length} tipe kanonik, peta datar`,
      prefs.status === 200 && missingCatalog.length === 0 && prefKeys.length === CANONICAL_NOTIF_TYPES.length,
      `HTTP ${prefs.status} jumlah=${prefKeys.length} hilang=${missingCatalog.join(",") || "-"}`
    );

    const patch = await req("PATCH", "/notifications/preferences", { token: author.token, body: { new_comment: false } });
    const afterPatch = await req("GET", "/notifications/preferences", { token: author.token });
    check("PATCH peta datar (bentuk klien) = 200 dan tersimpan", patch.status === 200 && afterPatch.json?.data?.new_comment === false, `HTTP ${patch.status} new_comment=${afterPatch.json?.data?.new_comment}`);

    const put = await req("PUT", "/notifications/preferences", {
      token: author.token,
      body: { preferences: [{ type: "new_comment", enabled: true, push_enabled: true }] },
    });
    const afterPut = await req("GET", "/notifications/preferences", { token: author.token });
    check("PUT bentuk terstruktur = 200 dan menimpa kembali", put.status === 200 && afterPut.json?.data?.new_comment === true, `HTTP ${put.status}`);

    const junk = await req("PUT", "/notifications/preferences", { token: author.token, body: { bukan_tipe_asli: true } });
    check("key asing ditolak, tidak jadi preferensi hantu", junk.status === 400 || junk.status === 422, `HTTP ${junk.status} "${junk.json?.message ?? ""}"`);
    const prefsClean = await req("GET", "/notifications/preferences", { token: author.token });
    check(
      "jumlah tipe tetap utuh setelah percobaan key asing",
      Object.keys(prefsClean.json?.data ?? {}).length === CANONICAL_NOTIF_TYPES.length,
      `jumlah=${Object.keys(prefsClean.json?.data ?? {}).length}`
    );

    const alias = await req("DELETE", "/notifications/cleanup", { token: author.token, body: { days: 3650 } });
    check("DELETE /notifications/cleanup (alias klien) terpasang", alias.status === 200, `HTTP ${alias.status}`);
  }

  // ── 5. Produser tip + realtime WebSocket ──────────────────────────────────
  section("5. Tip → simpan → Redis → WebSocket");
  {
    const granted = await req("POST", `/admin/users/${reader.id}/coins`, { token: adminToken, body: { amount: 500, reason: "E2E test credit" } });
    check("admin AdjustCoins = 200 (mesin tip butuh saldo)", granted.status === 200, `HTTP ${granted.status} ${JSON.stringify(granted.json?.message ?? granted.json ?? "")}`);

    const wallet = await req("GET", "/wallet", { token: reader.token });
    check("GET /wallet mengirim saldo hasil penyesuaian", wallet.status === 200 && (wallet.json?.data?.balance ?? wallet.json?.data?.coins) === 500, `HTTP ${wallet.status} balance=${wallet.json?.data?.balance ?? wallet.json?.data?.coins}`);

    const authorSock = openSocket(`?token=${author.token}`);
    const hello = await authorSock.waitFor((m) => m.type === "connected", 8000);
    check("WS /ws?token=<access> → {type:connected,user_id}", !!hello && String(hello.user_id) === String(author.id), JSON.stringify(hello ?? null));

    // Hub instance ini saja yang terlihat; proses :8080 punya hub sendiri.
    const stats = await req("GET", "/ws/stats");
    check("GET /ws/stats menghitung klien yang terhubung ke hub", stats.status === 200 && Number(stats.json?.connected_clients) >= 1, `HTTP ${stats.status} ${JSON.stringify(stats.json ?? {})}`);

    await sleep(500);
    const noToken = openSocket("");
    await sleep(1200);
    check("WS tanpa token ditolak", !!noToken.closed, `close=${JSON.stringify(noToken.closed ?? "koneksi tetap hidup")}`);
    noToken.close();

    const refreshSock = openSocket(`?token=${author.refresh}`);
    await sleep(1200);
    check("WS dengan refresh token ditolak", !!refreshSock.closed, `close=${JSON.stringify(refreshSock.closed ?? "koneksi tetap hidup")}`);
    refreshSock.close();

    const tip = await req("POST", "/wallet/tip", { token: reader.token, body: { author_id: author.id, amount: 40, message: "Karya kamu bagus!" } });
    check("POST /wallet/tip = 200 dan saldo terpotong jadi 460", tip.status === 200 && tip.json?.data?.coins_remaining === 460, `HTTP ${tip.status} sisa=${tip.json?.data?.coins_remaining} msg=${tip.json?.message}`);

    const pushed = await authorSock.waitFor((m) => m.type === "notification" && m.data?.type === "tip_received", 10000);
    check("WS menerima notification tip_received", !!pushed, JSON.stringify(pushed?.data ?? null).slice(0, 200));
    check("body notifikasi memakai bahasa Indonesia + jumlah benar", /mengirimmu 40 koin/.test(pushed?.data?.body ?? ""), `"${pushed?.data?.body ?? ""}"`);

    await sleep(500);
    const listAfter = await req("GET", "/notifications", { token: author.token });
    const row = (listAfter.json?.data?.data ?? []).find((n) => n.type === "tip_received");
    if (row) proven.add("tip_received");
    check("tip_received juga tersimpan di DB (terbaca lewat REST)", !!row, `total=${listAfter.json?.data?.total}`);
    check("unread_count naik setelah tip", listAfter.json?.data?.unread_count >= 1, `unread=${listAfter.json?.data?.unread_count}`);

    if (row?.id) {
      const mark = await req("POST", `/notifications/${row.id}/read`, { token: author.token });
      const unreadAfter = await req("GET", "/notifications/unread-count", { token: author.token });
      // Kontrak proyek: helper.NoContent (helper/response.go:59-65) sengaja
      // membalas 200 + envelope {success:true,message}, BUKAN 204. 28 handler
      // bergantung pada ini dan klien Flutter membaca flag `success`, jadi ini
      // bukan bug - ekspektasi 204 di draf awal test inilah yang salah.
      check(
        "POST /notifications/:id/read = 200 + envelope sukses, unread turun 1",
        mark.status === 200 && mark.json?.success === true &&
          unreadAfter.json?.data?.unread_count === listAfter.json.data.unread_count - 1,
        `HTTP ${mark.status} success=${mark.json?.success} unread=${unreadAfter.json?.data?.unread_count}`
      );
      const foreign = await req("POST", `/notifications/${row.id}/read`, { token: reader.token });
      check("mark-read notifikasi milik orang lain = 404", foreign.status === 404, `HTTP ${foreign.status}`);
    } else {
      check("POST /notifications/:id/read", false, "tidak ada baris tip_received untuk ditandai");
    }

    // Preferensi mati = tidak disimpan DAN tidak didorong realtime.
    await req("PUT", "/notifications/preferences", {
      token: author.token,
      body: { preferences: [{ type: "tip_received", enabled: false, push_enabled: false }] },
    });
    const totalBefore = Number(listAfter.json?.data?.total);
    const tip2 = await req("POST", "/wallet/tip", { token: reader.token, body: { author_id: author.id, amount: 25 } });
    const pushed2 = await authorSock.waitFor((m) => m.type === "notification" && m.data?.type === "tip_received" && m.data?.title?.includes("§§"), 3000);
    await sleep(800);
    const listAfterOff = await req("GET", "/notifications", { token: author.token });
    check("dengan preferensi mati, tip tetap sukses (uang tetap bergerak)", tip2.status === 200, `HTTP ${tip2.status}`);
    check("dengan preferensi mati, TIDAK ada push WS baru", pushed2 === null, pushed2 ? "masih push!" : "senyap (benar)");
    check(
      "dengan preferensi mati, TIDAK ada baris baru",
      Number(listAfterOff.json?.data?.total) === totalBefore,
      `total ${totalBefore} → ${listAfterOff.json?.data?.total}`
    );
    await req("PUT", "/notifications/preferences", {
      token: author.token,
      body: { preferences: [{ type: "tip_received", enabled: true, push_enabled: true }] },
    });

    const allRead = await req("POST", "/notifications/read-all", { token: author.token });
    const unread0 = await req("GET", "/notifications/unread-count", { token: author.token });
    check("POST /notifications/read-all = 200 + envelope sukses dan unread = 0", allRead.status === 200 && allRead.json?.success === true && unread0.json?.data?.unread_count === 0, `HTTP ${allRead.status} success=${allRead.json?.success} unread=${unread0.json?.data?.unread_count}`);

    const cleaned = await req("POST", "/notifications/cleanup", { token: author.token, body: { days: 0 } });
    check("POST /notifications/cleanup = 200 deleted_count", cleaned.status === 200 && typeof cleaned.json?.data?.deleted_count === "number", `HTTP ${cleaned.status} deleted=${cleaned.json?.data?.deleted_count}`);
    if (cleaned.json?.data?.deleted_count === 0) note("cleanup days=0 jatuh ke default 30 hari (services/notification_service.go) - baris hari ini tidak ikut terhapus", `deleted=${cleaned.json?.data?.deleted_count}`);

    const roleAuthor = await req("GET", "/notifications?role=author", { token: author.token });
    const typesSeen = [...new Set((roleAuthor.json?.data?.data ?? []).map((n) => n.type))];
    check("filter ?role=author hanya menampilkan tipe author", typesSeen.every((t) => ["new_follower", "new_comment", "episode_like", "series_like", "episode_unlock", "tip_received"].includes(t)), `types=${typesSeen.join(",") || "(kosong)"}`);

    authorSock.close();
  }

  // ── 6. Broadcast admin ────────────────────────────────────────────────────
  section("6. Broadcast admin → reader (fan-out)");
  {
    const readerSock = openSocket(`?token=${reader.token}`);
    const hello = await readerSock.waitFor((m) => m.type === "connected", 8000);
    check("WS reader terhubung", !!hello, JSON.stringify(hello ?? null));

    const before = await req("GET", "/notifications", { token: reader.token });
    const bc = await req("POST", "/admin/broadcast", {
      token: adminToken,
      body: { title: `E2E ${RUN}`, body: "Tes fan-out notifikasi", target: "reader" },
    });
    check("POST /admin/broadcast target=reader = 200", bc.status === 200, `HTTP ${bc.status} ${JSON.stringify(bc.json?.data ?? bc.json?.message ?? "")}`);

    const live = await readerSock.waitFor((m) => m.type === "notification" && (m.data?.title ?? "").includes(String(RUN)), 12000);
    check("broadcast diterima reader lewat WebSocket", !!live, JSON.stringify(live?.data ?? null).slice(0, 160));

    const after = await req("GET", "/notifications", { token: reader.token });
    check("broadcast juga tersimpan (total bertambah)", Number(after.json?.data?.total) > Number(before.json?.data?.total), `total ${before.json?.data?.total} → ${after.json?.data?.total}`);
    const rowType = (after.json?.data?.data ?? []).find((n) => (n.title ?? "").includes(String(RUN)))?.type;
    if (rowType) proven.add(rowType);
    if (rowType && rowType !== "announcement") note("tipe broadcast tidak kanonik", `type=${rowType}`);

    const badTarget = await req("POST", "/admin/broadcast", { token: adminToken, body: { title: "x", body: "y", target: "semua" } });
    check("target tak dikenal ditolak / tidak meledak", badTarget.status === 200 || badTarget.status === 400 || badTarget.status === 422, `HTTP ${badTarget.status}`);

    readerSock.close();
  }

  // ── 6b. Produser kedua: follow → new_follower ─────────────────────────────
  // Tip dan broadcast cuma membuktikan satu jalur produser. Follow memakai
  // tipe 'new_follower' (keranjang author) supaya gerbang preferensi dan
  // filter ?role=author ikut teruji dari produser yang berbeda.
  section("6b. Follow → notif new_follower");
  {
    const authorSock2 = openSocket(`?token=${author.token}`);
    const hello2 = await authorSock2.waitFor((m) => m.type === "connected", 8000);
    check("WS author siap menerima notif follow", !!hello2, JSON.stringify(hello2 ?? null));

    const before = await req("GET", "/notifications", { token: author.token });
    const follow = await req("POST", `/reader/follow/${author.id}/toggle`, { token: reader.token });
    check("POST /reader/follow/:id/toggle = 200", follow.status === 200, `HTTP ${follow.status} ${JSON.stringify(follow.json?.data ?? follow.json?.message ?? "")}`);

    const pushedFollow = await authorSock2.waitFor(
      (m) => m.type === "notification" && m.data?.type === "new_follower",
      10000
    );
    await sleep(600);
    const after = await req("GET", "/notifications", { token: author.token });
    const roleFilter = await req("GET", "/notifications?role=author", { token: author.token });
    const seen = [...new Set((roleFilter.json?.data?.data ?? []).map((n) => n.type))];

    // new_follower adalah fitur yang sedang dikerjakan; setelah produser masuk,
    // ketiganya harus hijau. Sebelum itu merah - dan itu memang diinginkan.
    check("author menerima push new_follower lewat WS", !!pushedFollow, `push=${JSON.stringify(pushedFollow?.data ?? null).slice(0, 160)}`);
    if (pushedFollow) proven.add("new_follower");
    check(
      "new_follower tersimpan (total bertambah)",
      Number(after.json?.data?.total) > Number(before.json?.data?.total),
      `total ${before.json?.data?.total} → ${after.json?.data?.total}`
    );
    check("?role=author memuat tip_received + new_follower", seen.includes("new_follower") && seen.includes("tip_received"), `types=${seen.join(",")}`);

    // Mekanisme follow sendiri memang bekerja - itu diuji sebagai check biasa.
    const stateOn = await req("GET", `/reader/follow/${author.id}/check`, { token: reader.token });
    const followingOn = stateOn.json?.data?.is_following ?? stateOn.json?.data?.following;
    check("check follow: reader benar-benar mengikuti author", stateOn.status === 200 && followingOn === true, `HTTP ${stateOn.status} is_following=${followingOn}`);

    const off = await req("POST", `/reader/follow/${author.id}/toggle`, { token: reader.token });
    const stateOff = await req("GET", `/reader/follow/${author.id}/check`, { token: reader.token });
    const followingOff = stateOff.json?.data?.is_following ?? stateOff.json?.data?.following;
    check("toggle kedua berhenti mengikuti", off.status === 200 && followingOff === false, `HTTP ${off.status} is_following=${followingOff}`);

    const totalBeforeRefollow = Number(after.json?.data?.total);
    const on2 = await req("POST", `/reader/follow/${author.id}/toggle`, { token: reader.token });
    const stateOn2 = await req("GET", `/reader/follow/${author.id}/check`, { token: reader.token });
    check("follow ulang terjadi", on2.status === 200 && (stateOn2.json?.data?.is_following ?? stateOn2.json?.data?.following) === true, `HTTP ${on2.status}`);

    await sleep(900);
    const stillAlive = await req("GET", "/notifications", { token: author.token });
    check("follow ulang (preferensi hidup) mencatat baris new_follower lagi",
      Number(stillAlive.json?.data?.total) > totalBeforeRefollow,
      `total ${totalBeforeRefollow} → ${stillAlive.json?.data?.total}`);
    authorSock2.close();
  }

  // ── 6c. Produser berbasis konten sungguhan ────────────────────────────────
  // Sections 5/6/6b hanya membuktikan tip, broadcast, dan follow. Di sini kita
  // bikin SERI + EPISODE betulan supaya jalur komentar, like, reply, dan
  // episode_unlock (produser yang ada di kode tapi belum pernah terbukti
  // runtime) ikut teruji sampai WebSocket. Semua objek baru milik akun e2e.
  section("6c. Konten → komentar, like, unlock, episode baru");
  {
    const authorSock3 = openSocket(`?token=${author.token}`);
    const readerSock3 = openSocket(`?token=${reader.token}`);
    await Promise.all([
      authorSock3.waitFor((m) => m.type === "connected", 8000),
      readerSock3.waitFor((m) => m.type === "connected", 8000),
    ]);

    // Helper: satu event → (a) baris DB bertambah, (b) push WS tipe yang benar.
    const rowsBefore = async (token) => Number((await req("GET", "/notifications", { token })).json?.data?.total);
    const rowsAfter = async (token) => Number((await req("GET", "/notifications", { token })).json?.data?.total);
    async function expectNotif(label, recipientSock, recipientToken, type, action) {
      const before = await rowsBefore(recipientToken);
      const res = await action();
      const pushed = await recipientSock.waitFor(
        (m) => m.type === "notification" && m.data?.type === type,
        6000
      );
      await sleep(400);
      const after = await rowsAfter(recipientToken);
      const stored = after > before;
      if (stored) proven.add(type);
      check(
        `${label} → notifikasi ${type} tersimpan`,
        stored,
        `HTTP ${res.status} total ${before} → ${after}`
      );
      check(`${label} → ${type} sampai lewat WebSocket`, !!pushed, pushed ? `"${pushed.data?.title}"` : "tidak ada push");
      return res;
    }

    // 1) Penulis membuat serial + episode premium, lalu menerbitkannya.
    let seriesID;
    let episodeID;
    const badgesBefore = await badgeCount(author.token);
    const series = await req("POST", "/author/series", {
      token: author.token,
      body: { title: `E2E Serial ${RUN}`, type: "webtoon", synopsis: "Dibuat oleh suite e2e." },
    });
    seriesID = series.json?.data?.id ?? series.json?.data?.series?.id;
    check("author POST /author/series = 201", series.status === 201 && !!seriesID, `HTTP ${series.status} series_id=${seriesID}`);

    if (seriesID) {
      await req("POST", `/author/series/${seriesID}/publish`, { token: author.token });

      const episode = await req("POST", `/author/series/${seriesID}/episodes`, {
        token: author.token,
        body: { title: "Episode 1", episode_number: 1, is_premium: true, coin_price: 30 },
      });
      episodeID = episode.json?.data?.id ?? episode.json?.data?.episode?.id;
      check("author POST episode premium = 201", episode.status === 201 && !!episodeID, `HTTP ${episode.status} episode_id=${episodeID}`);

      if (episodeID) {
        // 2) Terbit → pembaca yang mengikuti harus dapat new_episode.
        await expectNotif("publish episode", readerSock3, reader.token, "new_episode", () =>
          req("POST", `/author/episodes/${episodeID}/publish`, { token: author.token })
        );

        // 3) Komentar pembaca → penulis dapat new_comment.
        const comment = await expectNotif("komentar pembaca", authorSock3, author.token, "new_comment", () =>
          req("POST", `/episodes/${episodeID}/comments`, { token: reader.token, body: { content: "Karya yang bagus!" } })
        );
        const commentID = comment.json?.data?.id ?? comment.json?.data?.comment?.id;

        // 4) Balasan penulis → pembaca dapat comment_reply.
        if (commentID) {
          await expectNotif("balasan penulis", readerSock3, reader.token, "comment_reply", () =>
            req("POST", `/episodes/${episodeID}/comments`, { token: author.token, body: { content: "Makasih ya!", parent_id: commentID } })
          );

          // 5) Suka komentar → pemilik komentar (reader) dapat comment_like.
          await expectNotif("suka komentar", readerSock3, reader.token, "comment_like", () =>
            req("POST", `/comments/${commentID}/like`, { token: author.token })
          );
        } else {
          check("POST episode comment mengembalikan id", false, `body=${JSON.stringify(comment.json?.data ?? comment.json).slice(0, 160)}`);
        }

        // 6) Like episode & like serial → penulis dapat episode_like / series_like.
        await expectNotif("like episode", authorSock3, author.token, "episode_like", () =>
          req("POST", `/episodes/${episodeID}/like`, { token: reader.token })
        );
        await expectNotif("like serial", authorSock3, author.token, "series_like", () =>
          req("POST", `/series/${seriesID}/like`, { token: reader.token })
        );

        // 7) Unlock episode premium → penulis dapat episode_unlock.
        //    Ini produser yang SUDAH ada di kode (unlock_service.go:147) tapi
        //    belum pernah dibuktikan runtime pada uji sebelumnya.
        await expectNotif("unlock episode", authorSock3, author.token, "episode_unlock", () =>
          req("POST", `/reader/episodes/${episodeID}/unlock`, { token: reader.token })
        );

        // Guard: tindakan penulis terhadap karyanya sendiri (like + komentar di
        // episode miliknya) tidak boleh menambah baris notifikasi untuknya.
        // Baseline 2 baris = tip_received (bagian 6) + episode_unlock (di atas).
        const selfRows = await rowsBefore(author.token);
        await req("POST", `/episodes/${episodeID}/like`, { token: author.token });
        await req("POST", `/episodes/${episodeID}/comments`, { token: author.token, body: { content: "Catatan penulis" } });
        await sleep(500);
        const selfRowsAfter = await rowsAfter(author.token);
        check("aksi penulis di karyanya sendiri tidak menotifikasi dirinya",
          selfRowsAfter === selfRows,
          `total ${selfRows} → ${selfRowsAfter} (harus tetap)`);

        // badge_earned hanya bisa dibuktikan kalau run ini benar-benar
        // menambahkan badge (serial pertama penulis baru biasanya dapat satu).
        await sleep(600);
        const badgesAfter = await badgeCount(author.token);
        if (Number.isFinite(badgesBefore) && Number.isFinite(badgesAfter) && badgesAfter > badgesBefore) {
          const earned = await hasNotifOfType(author.token, "badge_earned");
          check(`badge baru diperoleh (${badgesBefore} → ${badgesAfter}) → notifikasi badge_earned tercatat`,
            earned, earned ? "ada baris badge_earned" : "badge naik tapi tidak ada notifikasinya");
        } else {
          note("tidak ada badge baru di run ini, badge_earned tidak bisa dibuktikan runtime",
            `badge penulis ${badgesBefore} → ${badgesAfter} - kepastian jalur ini datang dari unit test agen gamifikasi`);
        }
      }
    }

    // Beres-beres: serial uji jangan ditinggal di katalog publik.
    if (episodeID) await req("DELETE", `/author/episodes/${episodeID}`, { token: author.token });
    if (seriesID) {
      const gone = await req("DELETE", `/author/series/${seriesID}`, { token: author.token });
      const publicView = await req("GET", `/series/${seriesID}`);
      note("serial uji dibersihkan dari katalog", `DELETE=${gone.status}, GET publik setelahnya=${publicView.status}`);
    }

    authorSock3.close();
    readerSock3.close();
  }

  // ── 6d. Gamifikasi → mission_complete, badge_earned, level_up, daily_reward
  section("6d. Gamifikasi → notifikasi");
  {
    const readerSock4 = openSocket(`?token=${reader.token}`);
    await readerSock4.waitFor((m) => m.type === "connected", 8000);
    const rowsOf = async () => Number((await req("GET", "/notifications", { token: reader.token })).json?.data?.total);

    // Hadiah harian: status pertama harus memancarkan "available" (sekali).
    const beforeDaily = await rowsOf();
    const daily = await req("GET", "/wallet/daily-status", { token: reader.token });
    const pushedDaily = await readerSock4.waitFor(
      (m) => m.type === "notification" && m.data?.type === "daily_reward",
      5000
    );
    await sleep(400);
    const afterDaily = await rowsOf();
    check("GET /wallet/daily-status = 200", daily.status === 200, `HTTP ${daily.status}`);
    check("daily_reward tersedia → notifikasi tercatat", afterDaily > beforeDaily || !!pushedDaily, `total ${beforeDaily} → ${afterDaily} push=${!!pushedDaily}`);
    if (afterDaily > beforeDaily || pushedDaily) proven.add("daily_reward");

    // Klaim hadiah harian → XP; naik level hanya bila level benar-benar naik.
    const xpBefore = await req("GET", "/gamification/xp", { token: reader.token });
    const lvlBefore = xpBefore.json?.data?.current_level ?? xpBefore.json?.data?.level;
    const claimDaily = await req("POST", "/wallet/daily-reward", { token: reader.token });
    check("POST /wallet/daily-reward = 200", claimDaily.status === 200, `HTTP ${claimDaily.status} ${JSON.stringify(claimDaily.json?.data ?? "").slice(0, 120)}`);
    const xpAfter = await req("GET", "/gamification/xp", { token: reader.token });
    const lvlAfter = xpAfter.json?.data?.current_level ?? xpAfter.json?.data?.level;
    if (typeof lvlBefore === "number" && typeof lvlAfter === "number" && lvlAfter > lvlBefore) {
      const pushedLvl = await readerSock4.waitFor((m) => m.type === "notification" && m.data?.type === "level_up", 5000);
      check("level naik dari klaim harian → notifikasi level_up", !!pushedLvl, `level ${lvlBefore} → ${lvlAfter}`);
    } else {
      note("level tidak naik setelah klaim harian", `level ${lvlBefore} → ${lvlAfter} - level_up memang tidak boleh fired`);
    }

    // Misi: klaim yang berhasil harus memancarkan mission_complete.
    const missions = await req("GET", "/missions", { token: reader.token });
    const list = missions.json?.data?.missions ?? missions.json?.data ?? [];
    const claimable = (Array.isArray(list) ? list : []).find((m) => m?.can_claim === true || m?.is_completed === true);
    if (claimable?.id ?? claimable?.mission_id) {
      const id = claimable.id ?? claimable.mission_id;
      const beforeMission = await rowsOf();
      const claimed = await req("POST", `/missions/${id}/claim`, { token: reader.token });
      const pushedMission = await readerSock4.waitFor(
        (m) => m.type === "notification" && m.data?.type === "mission_complete",
        6000
      );
      await sleep(400);
      const afterMission = await rowsOf();
      const missionProven = claimed.status === 200 && (afterMission > beforeMission || !!pushedMission);
      check("klaim misi yang sah → notifikasi mission_complete",
        missionProven,
        `HTTP ${claimed.status} total ${beforeMission} → ${afterMission} push=${!!pushedMission}`);
      // Klaim yang berhasil WAJIB tercatat di proven; tanpa ini §9 melaporkan
      // mission_complete "mati" padahal produsernya baru saja menyala.
      if (missionProven) proven.add("mission_complete");
    } else {
      note("tidak ada misi yang bisa diklaim untuk akun baru", `missions=${Array.isArray(list) ? list.length : "?"} - mission_complete tidak bisa dibuktikan di run ini`);
    }

    readerSock4.close();
  }

  // ── 7. Logout ─────────────────────────────────────────────────────────────
  section("7. Logout / logout-all");
  {
    const out = await req("POST", "/auth/logout", { token: reader.token, body: { refresh_token: reader.refreshFresh } });
    const refreshAfter = await req("POST", "/auth/refresh", { body: { refresh_token: reader.refreshFresh } });
    check("POST /auth/logout (dengan refresh di body) = 200 + envelope sukses", out.status === 200 && out.json?.success === true, `HTTP ${out.status} success=${out.json?.success}`);
    check("refresh token yang dicabut langsung ditolak = 401", refreshAfter.status === 401, `HTTP ${refreshAfter.status} "${refreshAfter.json?.message ?? ""}"`);

    const relogin = await req("POST", "/auth/login", { body: { email: reader.email, password: PASSWORD } });
    const t2 = relogin.json?.data?.access_token;
    const outAll = await req("POST", "/auth/logout-all", { token: t2 });
    const refreshAll = await req("POST", "/auth/refresh", { body: { refresh_token: relogin.json?.data?.refresh_token } });
    check("POST /auth/logout-all = 200 + envelope sukses", outAll.status === 200 && outAll.json?.success === true, `HTTP ${outAll.status} success=${outAll.json?.success}`);
    check("setelah logout-all, refresh sesi mana pun = 401", refreshAll.status === 401, `HTTP ${refreshAll.status}`);

    const stillAlive = await req("GET", "/auth/me", { token: t2 });
    note("access token lama tetap berlaku sampai kedaluwarsa (tidak ada denylist access) - batasan yang sudah didokumentasikan", `HTTP ${stillAlive.status}`);

    const noBody = await req("POST", "/auth/logout", { token: t2 });
    check("logout tanpa body tetap diterima (cabut semua sesi)", noBody.status === 200 && noBody.json?.success === true, `HTTP ${noBody.status}`);
    note("kontrak helper.NoContent = 200 + envelope, bukan 204 (helper/response.go:59-60); 28 handler memakainya - nama fungsinya menyesatkan, perilakunya konsisten", `${out.status}/${outAll.status}/${noBody.status} semuanya 200`);
  }

  // ── 8. Google: kerangka tanpa kredensial ──────────────────────────────────
  // Fitur sengaja dibangun "menyala sendiri" begitu pemilik mengisi
  // GOOGLE_CLIENT_ID (+ google-services.json). Hari ini yang boleh diharapkan:
  // /config jujur berkata disabled, dan tiga endpoint alur menolak 503 - bukan
  // 404 (rutenya ada) dan bukan 200 (sesi palsu tidak mungkin terjadi).
  section("8. Google: kerangka tanpa kredensial");
  {
    const cfg = await req("GET", "/auth/google/config");
    const data = cfg.json?.data ?? {};
    check("GET /auth/google/config = 200 + envelope (klien tak perlu menebak)", cfg.status === 200 && cfg.json?.success === true, `HTTP ${cfg.status}`);
    check("bentuk respons stabil: enabled + tiga client id selalu ada",
      ["enabled", "client_id", "android_client_id", "ios_client_id"].every((k) => k in data),
      JSON.stringify(data));

    if (data.enabled === false) {
      const flows = [
        ["POST", "/auth/google", { id_token: "token-palsu-untuk-uji-gerbang" }],
        ["GET", "/auth/google/url", undefined],
        ["GET", "/auth/google/callback?code=palsu&state=palsu", undefined],
      ];
      let signIn = null;
      for (const [method, path, body] of flows) {
        const r = await req(method, path, { token: reader.token, body });
        if (method === "POST") signIn = r;
        check(`${method} ${path.split("?")[0]} → 503 saat belum dikonfigurasi`, r.status === 503, `HTTP ${r.status} "${r.json?.message ?? ""}"`);
      }
      // Hanya satu panggilan POST ke /auth/google di atas: keranjang BucketAuth
      // 10/menit sudah dipakai register/login/refresh bagian sebelumnya.
      check("tidak ada jalur yang menerbitkan sesi Google tanpa kredensial",
        signIn !== null && ![200, 201].includes(signIn.status) && !signIn.json?.data?.access_token,
        `HTTP ${signIn?.status} access_token=${!!signIn?.json?.data?.access_token}`);
    } else {
      note("Google sudah dikonfigurasi di server - uji 503 dilewati", "credential sudah diisi, Suite harus dites alur aslinya");
    }
    todo("config melaporkan enabled=true (tripwire: menyala begitu kredensial masuk)",
      data.enabled === true, "isi GOOGLE_CLIENT_ID (+ android/ios client id) di backend .env, lalu restart");

    // ── 8b. Device token: bagian yang SUNGGUH bekerja hari ini ──────────────
    // Firebase belum ada, tapi penyimpanan & gerbang token perangkat sudah nyata.
    // Ini yang membangunkan HP dari background begitu PushSender asli dipasang.
    const DEV = `e2e-device-token-${RUN}-abcdefghijklmn`;
    const reg = await req("POST", "/notifications/device-token", {
      token: reader.token,
      body: { token: DEV, platform: "android", device_name: "HP uji e2e" },
    });
    check("POST /notifications/device-token menerima token android", reg.status === 200 || reg.status === 201, `HTTP ${reg.status} ${JSON.stringify(reg.json?.data ?? reg.json?.message ?? "").slice(0, 140)}`);

    const list = await req("GET", "/notifications/device-token", { token: reader.token });
    const rows = list.json?.data?.data ?? [];
    check("GET daftar perangkat menunjukkan token yang baru terdaftar",
      list.status === 200 && rows.some((d) => d?.platform === "android"),
      `HTTP ${list.status} total=${list.json?.data?.total}`);
    check("token TIDAK pernah keluar utuh dari API (hanya prefix…suffix)",
      !list.text.includes(DEV) && rows.every((d) => typeof d?.token === "string" && d.token !== DEV),
      `sampel=${JSON.stringify(rows[0]?.token ?? null)}`);

    const reReg = await req("POST", "/notifications/device-token", {
      token: reader.token,
      body: { token: DEV, platform: "android", device_name: "HP uji e2e" },
    });
    const list2 = await req("GET", "/notifications/device-token", { token: reader.token });
    check("registrasi ulang idempoten (satu baris, bukan dua)",
      (reReg.status === 200 || reReg.status === 201) &&
        Number(list2.json?.data?.total) === Number(list.json?.data?.total),
      `total ${list.json?.data?.total} → ${list2.json?.data?.total}`);

    const badPlatform = await req("POST", "/notifications/device-token", { token: reader.token, body: { token: DEV, platform: "blackberry" } });
    check("platform di luar android/ios/web ditolak 422", badPlatform.status === 422, `HTTP ${badPlatform.status} "${badPlatform.json?.message ?? ""}"`);
    const emptyToken = await req("POST", "/notifications/device-token", { token: reader.token, body: { token: "   ", platform: "android" } });
    check("token kosong/whitespace ditolak 422", emptyToken.status === 422, `HTTP ${emptyToken.status}`);

    const del = await req("DELETE", "/notifications/device-token", { token: reader.token, body: { token: DEV } });
    const listAfterDel = await req("GET", "/notifications/device-token", { token: reader.token });
    check("DELETE melepas perangkat dan total turun lagi",
      del.status === 200 && Number(listAfterDel.json?.data?.total) < Number(list2.json?.data?.total),
      `HTTP ${del.status} total ${list2.json?.data?.total} → ${listAfterDel.json?.data?.total}`);
  }

  // ── 9. Audit produser vs katalog preferensi ───────────────────────────────
  // Katalog dibaca dari API, bukan daftar hardcoded: kalau backend menambah
  // tipe, bagian ini ikut menyesuaikan. 'proven' diisi otomatis oleh bagian 5–6
  // setiap kali sebuah tipe benar-benar menghasilkan baris notifikasi.
  section("9. Produser vs katalog preferensi");
  {
    // Access token reader masih berlaku (tidak ada denylist access) - jadi
    // preferensi dibaca tanpa login ulang yang bisa kena rate limit BucketAuth.
    let prefToken = reader.token;
    let prefs = await req("GET", "/notifications/preferences", { token: prefToken });
    if (prefs.status === 401) {
      const re = await req("POST", "/auth/login", { body: { email: reader.email, password: PASSWORD } });
      prefToken = re.json?.data?.access_token;
      prefs = await req("GET", "/notifications/preferences", { token: prefToken });
    }
    const flat = prefs.json?.data ?? {};
    const catalog = Object.keys(flat).filter((k) => typeof flat[k] === "boolean");
    const missing = CANONICAL_NOTIF_TYPES.filter((t) => !catalog.includes(t));

    check(
      "GET /notifications/preferences memancarkan katalog tipe kanonik",
      catalog.length === CANONICAL_NOTIF_TYPES.length && missing.length === 0,
      `jumlah=${catalog.length} hilang=${missing.join(",") || "-"}`
    );
    check("announcement ada di katalog sehingga bisa dimatikan user", catalog.includes("announcement"), `katalog=${catalog.join(",")}`);

    // level_up & badge_earned situasional: tidak wajib muncul di run ini
    // (level bisa tidak naik, badge tidak harus diberikan).
    const situational = ["level_up", "badge_earned"];
    const silent = catalog.filter((t) => !situational.includes(t) && !proven.has(t));
    check("setiap tipe katalog punya produser yang benar-benar menyala",
      silent.length === 0,
      silent.length ? `${silent.length} tipe tetap mati: ${silent.join(", ")}` : "semua tipe non-situasional terbukti");
    note("tipe yang terbukti menghasilkan notifikasi di run ini", `${proven.size} tipe - ${[...proven].sort().join(", ")}`);
    for (const s of situational) {
      note(`${s} ${proven.has(s) ? "terbukti di run ini" : "tidak terbukti di run ini"}`,
        proven.has(s) ? "" : "sengaja longgar: bergantung level/badge yang memang berubah");
    }
  }

  console.log(`\n${"=".repeat(68)}`);
  console.log(`LULUS ${pass}   GAGAL ${fail}   BELUM TERPASANG ${todoCount}`);
  if (failures.length) {
    console.log("\nYang gagal:");
    for (const f of failures) console.log(`  - ${f}`);
  }
  if (todos.length) {
    console.log("\nFitur yang belum ada (diekspetasikan gagal, bukan regresi):");
    for (const t of todos) console.log(`  - ${t}`);
  }
  if (xpasses.length) {
    console.log("\nXPASS - fitur ternyata sudah terpasang, promosikan jadi check():");
    for (const x of xpasses) console.log(`  - ${x}`);
  }
  if (notes.length) {
    console.log("\nPengamatan:");
    for (const n of notes) console.log(`  - ${n}`);
  }
  console.log(`\nJejak data uji (email mengandung "e2e-*-…${RUN}"): reader id=${reader.id}, author id=${author.id}`);
  process.exit(fail === 0 ? 0 : 1);
};

run().catch((e) => {
  console.error("SUTENAN RUSAK:", e);
  process.exit(2);
});

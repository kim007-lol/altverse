"""Isolated UI regression for QC-10. Never contacts production or real providers."""
import json
import sys
from pathlib import Path
from urllib.parse import urlsplit
from datetime import datetime, timezone, timedelta
from playwright.sync_api import sync_playwright, expect

base = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:3014"
assert urlsplit(base).hostname in ("127.0.0.1", "localhost")
out = Path(__file__).resolve().parents[2] / "scratch/qc10-fixes-20261121"
out.mkdir(parents=True, exist_ok=True)
results = []

with sync_playwright() as pw:
    browser = pw.chromium.launch()
    for role in ("reader", "author"):
        context = browser.new_context(viewport={"width": 390, "height": 844})
        requests = []
        errors = []
        fail_series = [False]
        deadline = datetime.now(timezone.utc) + timedelta(seconds=90)
        def fixture(route):
            req = route.request
            parsed = urlsplit(req.url)
            path = parsed.path
            if parsed.netloc != urlsplit(base).netloc:
                return route.abort()
            if not path.startswith("/api/"):
                return route.continue_()
            requests.append((req.method, path))
            data = {}
            if path == "/api/auth/session":
                data = {"user": {"id": 901, "name": "QC fixture", "email": "qc@example.test", "role": role}}
            elif path == "/api/proxy/auth/me":
                data = {"id": 901, "name": "QC fixture", "email": "qc@example.test", "role": role}
            elif path == "/api/proxy/author/series":
                if fail_series[0]:
                    return route.fulfill(status=503, json={"success": False, "message": "Karya belum dapat dimuat. Coba lagi."})
                data = [{"id": 801, "title": "Karya fixture tersimpan", "au_type": "classic", "status": "draft"}]
            elif path.endswith("/episodes"):
                data = [{"id": 701, "episode_number": 1, "title": "Episode fixture"}]
            elif path.endswith("/reader/topup/packages"):
                data = [{"id": "pkg_100", "name": "Paket QC", "price_idr": 15000, "coins": 100}]
            elif path.endswith("/reader/topup/history"):
                data = []
            elif path.endswith("/reader/topup/create"):
                data = {"order_id": "QC-TIMER", "amount_idr": 15000, "expires_at": deadline.isoformat(), "server_time": datetime.now(timezone.utc).isoformat()}
            elif path.endswith("/wallet"):
                data = {"balance": 10, "transactions": []}
            elif path.endswith("/proof"):
                data = {"proof_url": "proofs/qc.png"}
            return route.fulfill(json={"success": True, "data": data})
        context.route("**/*", fixture)
        page = context.new_page()
        page.clock.install()
        page.on("pageerror", lambda error: errors.append(str(error)))
        page.goto(base + "/author/builder")
        if role == "reader":
            page.wait_for_url("**/?notice=author-required")
            assert not any("/api/proxy/author/" in path for _, path in requests)
            results.append("reader author role gate")
        else:
            expect(page.get_by_role("button", name="Karya fixture tersimpan", exact=True)).to_be_visible()
            expect(page.get_by_text("#1 - Episode fixture", exact=True)).to_be_visible()
            page.reload()
            expect(page.get_by_role("button", name="Karya fixture tersimpan", exact=True)).to_be_visible()
            results.append("hub direct reload preserves series and episodes")
            fail_series[0] = True
            page.goto(base + "/author/series")
            expect(page.get_by_text("Karya belum dapat dimuat. Coba lagi.", exact=True)).to_be_visible()
            fail_series[0] = False
            page.get_by_role("button", name="Coba lagi", exact=True).click()
            expect(page.get_by_text("Karya fixture tersimpan", exact=True)).to_be_visible()
            results.append("series failed GET explicit retry")
        page.goto(base + "/wallet")
        page.get_by_role("button", name="Rp 15.000").click()
        page.get_by_role("button", name="Lanjut Bayar", exact=False).click()
        expect(page.get_by_role("timer")).to_be_visible()
        expect(page.get_by_text("himstore", exact=True)).to_be_visible()
        expect(page.get_by_text("NMID: ID1026562324149", exact=True)).to_be_visible()
        before = page.get_by_role("timer").inner_text()
        page.clock.fast_forward(10000)
        expect(page.get_by_role("timer")).not_to_have_text(before)
        after = page.get_by_role("timer").inner_text()
        assert before != after, (before, after)
        page.get_by_label("Pilih foto bukti transfer").set_input_files({"name": "proof.png", "mimeType": "image/png", "buffer": bytes.fromhex("89504e470d0a1a0a")})
        expect(page.get_by_text("Foto siap dikirim.", exact=False)).to_be_visible()
        page.get_by_role("button", name="Kirim bukti transfer", exact=True).click()
        expect(page.get_by_role("link", name="Chat WhatsApp Admin", exact=False)).to_be_visible()
        page.clock.fast_forward(120000)
        expect(page.get_by_role("timer")).to_have_text("Waktu pembayaran berakhir")
        expect(page.get_by_alt_text("QRIS pembayaran Altverse")).to_have_count(0)
        expect(page.get_by_role("button", name="Ganti bukti transfer", exact=True)).to_be_enabled()
        page.screenshot(path=str(out / f"qris-expired-{role}.png"), full_page=True)
        results.append(role + " payment countdown/upload/expiry")
        assert not errors, errors
        context.close()
    browser.close()
(out / "workflows-browser.json").write_text(json.dumps({"passed": results}, indent=2), encoding="utf-8")
print(json.dumps({"passed": results}))

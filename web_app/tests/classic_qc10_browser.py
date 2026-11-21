"""Local browser regressions with mutable API fixtures, never production writes."""
import copy
import json
import sys
from pathlib import Path
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright, expect

BASE = (sys.argv[1] if len(sys.argv) > 1 else "http://localhost:3014").rstrip("/")
assert urlparse(BASE).hostname in ("localhost", "127.0.0.1")
OUT = Path(__file__).resolve().parents[2] / "scratch/qc10-fixes-20261121"
USER = {"id": 9100, "name": "Author QC", "role": "author", "is_author_pro": True}
ORIGINAL = {
    "id": 201, "panel_uid": "76b36a92-8eaa-494e-b72a-1572510f9bd0", "client_uid": "original",
    "position": 1, "mode": "chat", "skin": "whatsapp", "theme": "light", "doc_hash": "v1",
    "aspect_ratio": "4:5", "needs_rerender": True, "render_status": "stale",
    "doc_json": {"isGroup": True, "groupName": "Keluarga Cemara", "contactId": "bunda", "statusBar": {"time": "21:15", "battery": 78, "network": "Wi-Fi"},
        "messages": [{"id": str(i), "senderId": ["bunda", "ayah", "dimas", "kirana", "rt"][i % 5], "text": f"Pesan keluarga {i}: percakapan cukup panjang agar beberapa baris memenuhi slide dan pesan terakhir tetap terlihat.", "isMe": False} for i in range(12)]},
}

def main():
    OUT.mkdir(parents=True, exist_ok=True)
    panels = [copy.deepcopy(ORIGINAL)]
    writes, uploads, errors = [], [], []
    next_id = 202
    def fixture(route):
        nonlocal next_id
        req = route.request
        path = urlparse(req.url).path
        if not path.startswith("/api/"): return route.continue_()
        print("REQ", req.method, path, flush=True)
        data = {}
        if path == "/api/auth/session": data = {"user": USER}
        elif path.endswith("/auth/me"): data = USER
        elif path.endswith("/classic-studio"):
            data = {"episode_id": 77, "series_id": 50, "classic_aspect_ratio": "4:5", "classic_settings": {"watermark_text": "Altverse QC"}, "characters": [{"char_key": key, "display_name": key.title()} for key in ["bunda", "ayah", "dimas", "kirana", "rt"]], "panels": panels}
        elif path.endswith("/author/episodes/77"): data = {"episode": {"id": 77, "series_id": 50, "title": "Classic QC10"}}
        elif path.endswith("/classic-templates"): data = {"templates": []}
        elif path.endswith("/notifications/unread-count"): data = {"count": 0}
        elif path.endswith("/render-upload"):
            uid = path.split("/")[-2]
            panel = next(row for row in panels if row["panel_uid"] == uid)
            panel.update(render_status="rendered", rendered_doc_hash=panel["doc_hash"], render_r2_key=f"classic/{uid}.webp", needs_rerender=False)
            uploads.append({"uid": uid, "bytes": len(req.post_data_buffer)})
            data = {"panel": panel}
        elif path.endswith("/panels/reorder"):
            ids = req.post_data_json["panel_uids"]
            assert len(set(ids)) == len(ids), ids
            panels[:] = [next(row for row in panels if row["panel_uid"] == uid) for uid in ids]
        elif "/author/panels/" in path and req.method == "PUT":
            uid = path.split("/")[-1]
            panel = next(row for row in panels if row["panel_uid"] == uid)
            panel.update(req.post_data_json)
            data = {"panel": panel}
            writes.append(["update", uid])
        elif path.endswith("/panels") and req.method == "POST":
            panel_id = next_id
            next_id += 1
            panel = {**req.post_data_json, "id": panel_id, "panel_uid": f"86b36a92-8eaa-494e-b72a-1572510f9bd{panel_id - 201}", "position": len(panels) + 1, "doc_hash": f"v{panel_id - 200}", "render_status": "stale"}
            panels.append(panel)
            data = {"panel": panel}
            writes.append(["create", panel["panel_uid"]])
        route.fulfill(status=200, json={"success": True, "data": data})
    with sync_playwright() as pw:
        browser = pw.chromium.launch()
        ctx = browser.new_context(viewport={"width": 1440, "height": 1000})
        ctx.route("**/api/**", fixture)
        page = ctx.new_page()
        page.on("pageerror", lambda error: errors.append(str(error)))
        page.on("console", lambda message: print("BROWSER", message.type, message.text[:300], flush=True) if message.type == "error" else None)
        page.goto(f"{BASE}/author/episodes/77/classic-studio?seriesId=50")
        try:
            page.get_by_role("heading", name="Classic QC10", exact=True).wait_for(timeout=30000)
        except Exception:
            print("DEBUG", page.locator("body").inner_text()[:4000], errors)
            page.screenshot(path=str(OUT / "classic-debug.png"))
            raise
        expect(page.get_by_text("5 anggota", exact=True)).to_be_visible()
        page.wait_for_function("""() => { const c=document.querySelector('[data-classic-chat-content]'); return c && getComputedStyle(c).transform !== 'none'; }""")
        metrics = page.evaluate("""() => { const a=document.querySelector('[data-classic-chat-area]'), c=a.firstElementChild, last=c.lastElementChild;return {available:a.getBoundingClientRect().bottom,last:last.getBoundingClientRect().bottom,scale:getComputedStyle(c).transform}; }""")
        assert metrics["last"] <= metrics["available"] + 1, metrics
        page.screenshot(path=str(OUT / "classic-dense-chat.png"), full_page=True)
        assert page.get_by_role("button", name="Bagi chat agar mudah dibaca").is_visible()
        scales = []
        for _ in range(4):
            scale = page.evaluate("""() => { const c=document.querySelector('[data-classic-chat-content]'); return new DOMMatrixReadOnly(getComputedStyle(c).transform).a; }""")
            scales.append(scale)
            if scale >= 0.65:
                break
            page.get_by_role("button", name="Bagi chat agar mudah dibaca").click()
        assert scales[-1] >= 0.65, scales
        duplicate = page.get_by_title("Duplikasi slide")
        if not duplicate.first.is_visible():
            page.get_by_role("button", name="Daftar slide", exact=True).click()
        page.get_by_title("Duplikasi slide").first.click()
        assert page.get_by_title("Duplikasi slide").count() >= 3
        page.get_by_role("dialog", name="Daftar slide").get_by_role("button", name="Tutup", exact=True).click()
        page.get_by_role("button", name="Simpan & Render", exact=True).click()
        page.get_by_text("Slide, urutan, dan hasil render sudah dikonfirmasi tersimpan.", exact=True).wait_for(timeout=60000)
        assert len(panels) >= 3 and len(uploads) == len(panels), (panels, uploads)
        assert len({u["uid"] for u in uploads}) == len(uploads)
        assert all(u["bytes"] > 2000 for u in uploads), uploads
        assert not errors, errors
        page.screenshot(path=str(OUT / "classic-duplicate-save-render.png"), full_page=True)
        (OUT / "classic-browser.json").write_text(json.dumps({"dense_chat": metrics, "writes": writes, "uploads": uploads, "page_errors": errors}, indent=2), encoding="utf-8")
        browser.close()
        print(f"PASS dense chat fit/split (scales={scales}), 5 actual members, duplicate separate panel, {len(uploads)} unique render uploads")

if __name__ == "__main__": main()

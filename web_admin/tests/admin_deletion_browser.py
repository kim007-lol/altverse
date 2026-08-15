"""Local Admin deletion UI verification: mocks API routes via Playwright against Next.js build."""
import base64
from datetime import datetime, timezone
import json
import sys
import time
from urllib.parse import urlsplit
from playwright.sync_api import sync_playwright

BASE = (sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:3019").rstrip("/")
assert urlsplit(BASE).hostname in ("localhost", "127.0.0.1")
NOW = datetime.now(timezone.utc).isoformat()

ADMIN = {"id": 1, "name": "Super Admin", "email": "admin@example.invalid", "role": "admin", "coins": 0, "level": 1, "author_pro_until": None, "is_author_pro": False, "status": "active", "created_at": NOW}
TARGET_USER = {"id": 77, "name": "Spam Tester", "email": "spam@example.invalid", "role": "author", "coins": 500, "level": 2, "author_pro_until": None, "is_author_pro": False, "status": "banned", "created_at": NOW}
ERASED_USER = {"id": 78, "name": "Akun dihapus", "email": "deleted+78@deleted.altverse.local", "role": "reader", "coins": 0, "level": 1, "author_pro_until": None, "is_author_pro": False, "status": "banned", "account_erased_at": NOW, "created_at": NOW}

SERIES_ITEM = {
    "id": 91,
    "title": "Tester Series 91",
    "author_id": 77,
    "author_name": "Spam Tester",
    "type": "webtoon",
    "au_type": "modern",
    "cover_url": None,
    "status": "draft",
    "total_views": 12,
    "total_likes": 0,
    "ep_count": 2,
    "created_at": NOW,
    "deleted_at": None,
}
EPISODES = [
    {"id": 901, "episode_number": 1, "title": "Ep Pertama", "status": "published", "coin_price": 0, "total_views": 10, "pages_count": 3, "published_at": NOW, "deleted_at": None},
    {"id": 902, "episode_number": 2, "title": "Ep Kedua", "status": "draft", "coin_price": 5, "total_views": 2, "pages_count": 0, "published_at": None, "deleted_at": None},
]

with sync_playwright() as p:
    browser = p.chromium.launch()
    context = browser.new_context(viewport={"width": 1280, "height": 900})
    claims = {"role": "admin", "iat": int(time.time()), "exp": int(time.time()) + 3600}
    fake_token = "fixture." + base64.urlsafe_b64encode(json.dumps(claims).encode()).decode().rstrip("=") + ".sig"
    context.add_init_script(
        f"localStorage.setItem('admin_user',{json.dumps(json.dumps(ADMIN))});localStorage.setItem('admin_token',{json.dumps(fake_token)});"
    )

    users = [dict(ADMIN), dict(TARGET_USER), dict(ERASED_USER)]
    series_list = [dict(SERIES_ITEM)]
    episodes = [dict(e) for e in EPISODES]
    requests_seen = []
    errors = []

    def handler(route):
        global users, series_list, episodes
        req = route.request
        url = urlsplit(req.url)
        if "/admin/" not in url.path:
            if url.netloc != urlsplit(BASE).netloc:
                return route.abort()
            return route.continue_()

        if req.method == "OPTIONS":
            return route.fulfill(
                status=204,
                headers={
                    "Access-Control-Allow-Origin": "*",
                    "Access-Control-Allow-Headers": "*",
                    "Access-Control-Allow-Methods": "GET,POST,DELETE,OPTIONS",
                },
            )

        api = url.path[url.path.index("/admin/"):]
        if api == "/admin/users" and req.method == "GET":
            return route.fulfill(
                json={"success": True, "data": users, "meta": {"total": len(users), "page": 1, "last_page": 1, "per_page": 20}},
                headers={"Access-Control-Allow-Origin": "*"},
            )
        if api.startswith("/admin/users/") and req.method == "DELETE":
            uid = int(api.rsplit("/", 1)[-1])
            payload = req.post_data_json or {}
            assert payload.get("confirmation") in ("HAPUS", "DELETE"), payload
            requests_seen.append({"method": "DELETE", "api": api, "payload": payload})
            users = [u for u in users if u["id"] != uid]
            return route.fulfill(
                json={"success": True, "message": "User permanently deleted", "data": {"target_id": uid}},
                headers={"Access-Control-Allow-Origin": "*"},
            )
        if api == "/admin/content" and req.method == "GET":
            return route.fulfill(
                json={"success": True, "data": series_list, "meta": {"total": len(series_list), "page": 1, "last_page": 1}},
                headers={"Access-Control-Allow-Origin": "*"},
            )
        if api == "/admin/episodes/external-links" and req.method == "GET":
            return route.fulfill(
                json={"success": True, "data": [], "meta": {"total": 0, "page": 1, "last_page": 1}},
                headers={"Access-Control-Allow-Origin": "*"},
            )
        if api == "/admin/content/series/91" and req.method == "GET":
            s = next((x for x in series_list if x["id"] == 91), None)
            if not s:
                return route.fulfill(status=404, json={"success": False}, headers={"Access-Control-Allow-Origin": "*"})
            detail = {**s, "slug": "tester-series-91", "synopsis": "Sinopsis uji", "author_email": "spam@example.invalid", "age_rating": "all", "updated_at": NOW}
            return route.fulfill(
                json={"success": True, "data": {"series": detail, "episodes": episodes}},
                headers={"Access-Control-Allow-Origin": "*"},
            )
        if api.startswith("/admin/content/episodes/") and req.method == "DELETE":
            eid = int(api.rsplit("/", 1)[-1])
            payload = req.post_data_json or {}
            assert payload.get("confirmation") in ("HAPUS", "DELETE"), payload
            requests_seen.append({"method": "DELETE", "api": api, "payload": payload})
            episodes = [e for e in episodes if e["id"] != eid]
            return route.fulfill(
                json={"success": True, "message": "Episode permanently deleted", "data": {"target_id": eid}},
                headers={"Access-Control-Allow-Origin": "*"},
            )
        if api.startswith("/admin/content/series/") and req.method == "DELETE":
            sid = int(api.rsplit("/", 1)[-1])
            payload = req.post_data_json or {}
            assert payload.get("confirmation") in ("HAPUS", "DELETE"), payload
            requests_seen.append({"method": "DELETE", "api": api, "payload": payload})
            series_list = [s for s in series_list if s["id"] != sid]
            return route.fulfill(
                json={"success": True, "message": "Series permanently deleted", "data": {"target_id": sid}},
                headers={"Access-Control-Allow-Origin": "*"},
            )
        return route.fulfill(json={"success": True, "data": []}, headers={"Access-Control-Allow-Origin": "*"})

    context.route("**/*", handler)
    page = context.new_page()
    page.on("pageerror", lambda err: errors.append(str(err)))

    # 1. Users page: admin row must not have Hapus button; banned and erased rows must have it.
    page.goto(BASE + "/dashboard/users")
    admin_row = page.get_by_role("row").filter(has_text="Super Admin")
    admin_row.wait_for()
    assert admin_row.get_by_role("button", name="Hapus", exact=True).count() == 0

    erased_row = page.get_by_role("row").filter(has_text="deleted+78")
    assert erased_row.get_by_role("button", name="Hapus", exact=True).count() == 1

    spam_row = page.get_by_role("row").filter(has_text="Spam Tester")
    spam_row.get_by_role("button", name="Hapus", exact=True).click()
    dialog = page.get_by_role("dialog")
    submit_btn = dialog.get_by_role("button", name="Ya, Hapus Permanen", exact=True)
    assert submit_btn.is_disabled()
    dialog.get_by_label("Catatan / Alasan Audit Log").fill("Akun spam tester")
    dialog.get_by_label("Ketik HAPUS untuk melanjutkan").fill("SALAH")
    assert submit_btn.is_disabled()
    dialog.get_by_label("Ketik HAPUS untuk melanjutkan").fill("HAPUS")
    assert submit_btn.is_enabled()
    submit_btn.click()
    spam_row.wait_for(state="detached")

    # 2. Content page: delete one episode from detail dialog, then delete the whole series.
    page.goto(BASE + "/dashboard/content")
    series_row = page.get_by_role("row").filter(has_text="Tester Series 91")
    series_row.wait_for()
    series_row.get_by_role("button", name="Detail", exact=True).click()
    ep_row = page.get_by_role("row").filter(has_text="Ep Pertama")
    ep_row.wait_for()
    ep_row.get_by_title("Hapus Episode #1").click()
    ep_confirm = page.get_by_role("dialog").filter(has_text="Hapus Episode Permanen?")
    ep_confirm.get_by_label("Ketik HAPUS untuk melanjutkan").fill("DELETE")
    ep_confirm.get_by_role("button", name="Ya, Hapus Episode", exact=True).click()
    ep_row.wait_for(state="detached")

    page.get_by_role("button", name="Hapus Series Permanen", exact=True).click()
    series_confirm = page.get_by_role("dialog").filter(has_text="Hapus Series Permanen?")
    series_confirm.get_by_label("Ketik HAPUS untuk melanjutkan").fill("HAPUS")
    series_confirm.get_by_role("button", name="Ya, Hapus Permanen", exact=True).click()
    series_row.wait_for(state="detached")

    assert [r["api"] for r in requests_seen] == [
        "/admin/users/77",
        "/admin/content/episodes/901",
        "/admin/content/series/91",
    ], requests_seen
    assert not errors, errors
    context.close()
    browser.close()

print(json.dumps({"passed": True, "deleted": [r["api"] for r in requests_seen], "page_errors": errors}))

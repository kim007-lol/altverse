"""Local Admin fixtures only: no real report, account, token, or ban."""
import base64
from datetime import datetime, timedelta, timezone
import json
from pathlib import Path
import sys
import time
from urllib.parse import urlsplit
from playwright.sync_api import sync_playwright

BASE = (sys.argv[1] if len(sys.argv) > 1 else "http://localhost:3018").rstrip("/")
assert urlsplit(BASE).hostname in ("localhost", "127.0.0.1")
OUT = Path(__file__).resolve().parents[2] / "scratch/qc10-fixes-20261121"
OUT.mkdir(exist_ok=True, parents=True)
NOW = datetime.now(timezone.utc)
USER = {"id": 9601, "name": "Restriction Fixture", "email": "restriction@example.invalid", "role": "author", "avatar_url": None, "coins": 0, "level": 1, "author_pro_until": None, "is_author_pro": False, "status": "active", "created_at": NOW.isoformat()}
ADMIN = {"id": 9600, "name": "Admin Fixture", "email": "admin@example.invalid", "role": "admin"}
REPORT = {"id": 9701, "reporter_id": 9602, "reporter_name": "Reporter Fixture", "target_type": "episode", "target_id": 9702, "target_user_id": 9601, "target_user_name": USER["name"], "target_preview": "Synthetic episode", "reason": "Synthetic QC report", "status": "pending", "created_at": NOW.isoformat()}

with sync_playwright() as p:
    browser = p.chromium.launch()
    context = browser.new_context(viewport={"width": 390, "height": 844})
    claims = {"role": "admin", "iat": int(time.time()), "exp": int(time.time()) + 3600}
    fake = "fixture." + base64.urlsafe_b64encode(json.dumps(claims).encode()).decode().rstrip("=") + ".not-a-token"
    context.add_init_script("localStorage.setItem('admin_user'," + json.dumps(json.dumps(ADMIN)) + ");localStorage.setItem('admin_token'," + json.dumps(fake) + ");")
    errors, actions = [], []
    state = dict(USER)
    report = dict(REPORT)
    failed_users_refresh = False
    failed_reports_refresh = False
    def fixture(route):
        global failed_users_refresh, failed_reports_refresh
        request = route.request
        url = urlsplit(request.url)
        api = url.path[url.path.index("/admin/"):] if "/admin/" in url.path else ""
        if api:
            if request.method == "OPTIONS":
                return route.fulfill(status=204, headers={"Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "*", "Access-Control-Allow-Methods": "GET,POST,OPTIONS"})
            body = {"success": True, "data": []}
            if api == "/admin/users" and request.method == "GET":
                if failed_users_refresh: return route.abort()
                erased = {**USER, "id": 9603, "name": "Erased Fixture", "status": "banned", "account_erased_at": NOW.isoformat()}
                body.update(data=[state, erased], meta={"total": 2, "page": 1, "last_page": 1, "per_page": 20})
            elif api == "/admin/users/9601/status":
                value = request.post_data_json
                assert value["status"] in ("active", "suspended", "banned")
                if value["status"] == "suspended": assert datetime.fromisoformat(value["banned_until"].replace("Z", "+00:00")) > NOW
                else: assert "banned_until" not in value
                actions.append({"target": "user", **value})
                state.update(value)
                failed_users_refresh = True
            elif api == "/admin/reports":
                if failed_reports_refresh: return route.abort()
                body.update(data=[report], meta={"total": 1, "page": 1, "last_page": 1, "per_page": 20})
            elif api == "/admin/reports/9701/resolve":
                value = request.post_data_json
                assert value == {"status": "resolved", "action": "none"}
                actions.append({"target": "report", **value})
                report.update(status="resolved")
                failed_reports_refresh = True
            elif api == "/admin/reports/9701": body["data"] = {"report": report}
            return route.fulfill(json=body, headers={"Access-Control-Allow-Origin": "*"})
        if url.netloc != urlsplit(BASE).netloc: return route.abort()
        return route.continue_()
    context.route("**/*", fixture)
    page = context.new_page()
    page.on("pageerror", lambda error: errors.append(str(error)))
    page.goto(BASE + "/dashboard/users")
    row = page.get_by_role("row").filter(has_text="Restriction Fixture")
    row.get_by_role("button", name="Ban", exact=True).click()
    dialog = page.get_by_role("dialog")
    assert dialog.get_by_label("Masa pemblokiran").input_value() == "week"
    dialog.get_by_label("Masa pemblokiran").select_option("custom")
    dialog.get_by_label("Tanggal dan waktu berakhir").fill("2020-01-01T12:00")
    dialog.get_by_role("button", name="Blokir sementara", exact=True).click()
    dialog.get_by_role("alert").filter(has_text="masih akan datang").wait_for()
    assert not actions
    future = (datetime.now() + timedelta(days=3)).strftime("%Y-%m-%dT%H:%M")
    dialog.get_by_label("Tanggal dan waktu berakhir").fill(future)
    page.screenshot(path=str(OUT / "admin-temporary-ban-390.png"), full_page=True)
    dialog.get_by_role("button", name="Blokir sementara", exact=True).click()
    row.get_by_text("Ban sementara", exact=True).wait_for()
    assert row.get_by_text("Hingga", exact=False).is_visible()
    row.get_by_role("button", name="Pulihkan", exact=True).click()
    page.get_by_role("dialog").get_by_role("button", name="Ya, Pulihkan", exact=True).click()
    row.get_by_text("Aktif", exact=True).wait_for()
    assert page.get_by_role("row").filter(has_text="Erased Fixture").get_by_role("button", name="Pulihkan").count() == 0
    row.get_by_role("button", name="Ban", exact=True).click()
    page.get_by_label("Masa pemblokiran").select_option("permanent")
    page.get_by_role("dialog").get_by_role("button", name="Blokir permanen", exact=True).click()
    row.get_by_text("Ban permanen", exact=True).wait_for()
    page.goto(BASE + "/dashboard/reports")
    page.get_by_role("button", name="Resolve Saja", exact=True).click()
    dialog = page.get_by_role("dialog")
    assert dialog.get_by_text("Aksi ini tidak menghapus konten atau memblokir akun.", exact=False).is_visible()
    dialog.get_by_role("button", name="Ya, Resolve", exact=True).click()
    report_row = page.get_by_role("row").filter(has_text="Synthetic QC report")
    report_row.get_by_text("resolved", exact=True).wait_for()
    assert report_row.get_by_role("button", name="Resolve Saja", exact=True).count() == 0
    assert [a["status"] for a in actions[:3]] == ["suspended", "active", "banned"]
    assert not errors, errors
    context.close()
    browser.close()
(OUT / "moderation-admin-browser.json").write_text(json.dumps({"local_fixtures_only": True, "actions": actions, "page_errors": errors, "cache_updates_survive_failed_refetch": True}, indent=2))
print(json.dumps({"passed": True, "actions": actions, "page_errors": errors}))

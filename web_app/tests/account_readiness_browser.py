"""Run with Playwright/Chromium against a local Next production build."""

import json
import sys
from urllib.parse import parse_qs, urlsplit
from playwright.sync_api import sync_playwright

BASE = (sys.argv[1] if len(sys.argv) == 2 else "http://127.0.0.1:3001").rstrip("/")
if urlsplit(BASE).hostname not in ("localhost", "127.0.0.1"):
    raise SystemExit("Run this test against a local fixture build only.")

USER = {"id": 9100, "role": "reader", "email": "fixture@example.invalid", "name": "QC fixture"}


def run(browser, user=None):
    context = browser.new_context(viewport={"width": 390, "height": 844})
    seen = []
    page_errors = []
    active_user = user

    def fixture(route):
        nonlocal active_user
        request = route.request
        url = urlsplit(request.url)
        path = url.path
        if url.netloc != urlsplit(BASE).netloc:
            return route.abort()
        if not path.startswith("/api/"):
            return route.continue_()
        seen.append((request.method, path, request.post_data))
        data = {}
        if path == "/api/auth/session":
            data = {"user": active_user}
        elif path == "/api/proxy/auth/account" and request.method == "GET":
            data = {"password_required": True}
        elif path == "/api/proxy/auth/account" and request.method == "DELETE":
            assert json.loads(request.post_data) == {"password": "fixture-only"}
            active_user = None
        return route.fulfill(json={"success": True, "data": data})

    context.route("**/*", fixture)
    page = context.new_page()
    page.on("pageerror", lambda error: page_errors.append(str(error)))
    if not user:
        page.goto(BASE + "/author/analytics?range=30")
        page.wait_for_url("**/login?next=*")
        assert parse_qs(urlsplit(page.url).query)["next"] == ["/author/analytics?range=30"]
        assert not any("/api/proxy/author/" in call[1] for call in seen)

        page.goto(BASE + "/register")
        submit = page.get_by_role("button", name="Daftar sebagai Reader")
        assert submit.is_disabled()
        page.get_by_role("checkbox", name="Saya berusia minimal 13 tahun", exact=False).check()
        assert submit.is_enabled()
        assert page.get_by_role("link", name="Syarat Layanan", exact=True).count() == 1
        assert page.get_by_role("link", name="EULA", exact=True).count() == 1

        page.goto(BASE + "/delete-account")
        assert page.get_by_role("heading", name="Hapus Akun dan Data Altverse").is_visible()
        page.get_by_role("link", name="Masuk untuk menghapus akun").click()
        page.wait_for_url("**/login?next=*")
        assert parse_qs(urlsplit(page.url).query)["next"] == ["/delete-account"]
    else:
        page.goto(BASE + "/login?next=%2Fdelete-account")
        page.wait_for_url("**/delete-account")
        page.get_by_label("Kata sandi akun").fill("fixture-only")
        delete = page.get_by_role("button", name="Hapus akun permanen")
        assert delete.is_disabled()
        page.get_by_role("checkbox", name="Saya ingin menghapus akun ini secara permanen.").check()
        delete.click()
        page.wait_for_url(BASE + "/")
        assert [call[:2] for call in seen if call[0] == "DELETE"] == [("DELETE", "/api/proxy/auth/account")]
        assert not any(call[:2] == ("POST", "/api/auth/logout") for call in seen)
    assert not page_errors, page_errors
    context.close()


with sync_playwright() as playwright:
    chromium = playwright.chromium.launch()
    for path in ("/terms", "/eula", "/delete-account", "/robots.txt", "/.well-known/assetlinks.json"):
        response = chromium.new_context().request.get(BASE + path)
        assert response.status == 200, (path, response.status)
        if path.endswith("assetlinks.json"):
            assert response.json()[0]["target"]["package_name"] == "com.altverse.app"
    run(chromium)
    run(chromium, USER)
    chromium.close()
    print("Legal routes, guest gate, registration consent, and account deletion passed.")

"""Owned local browser fixtures; never sends Google credentials or live requests."""
import json
from pathlib import Path
import sys
from urllib.parse import urlsplit
from playwright.sync_api import sync_playwright

BASE = (sys.argv[1] if len(sys.argv) > 1 else "http://localhost:3017").rstrip("/")
assert urlsplit(BASE).hostname in ("localhost", "127.0.0.1")
OUT = Path(__file__).resolve().parents[2] / "scratch/qc10-fixes-20261121"
USER = {"id": 9501, "role": "reader", "name": "Consent Fixture", "email": "consent@example.invalid"}

def run(browser, method):
    context = browser.new_context(viewport={"width": 390, "height": 844})
    context.add_init_script("""window.google={accounts:{id:{initialize(c){window.__fixtureGis=c;},renderButton(p){const b=document.createElement('button');b.type='button';b.textContent='Daftar dengan Google fixture';b.onclick=()=>window.__fixtureGis.callback({credential:'fixture-not-a-real-google-token'});p.appendChild(b);}}}};""")
    calls, errors = [], []
    active_user = None
    def fixture(route):
        nonlocal active_user
        request = route.request
        url = urlsplit(request.url)
        if url.netloc != urlsplit(BASE).netloc:
            return route.abort()
        if not url.path.startswith("/api/"):
            return route.continue_()
        data = {}
        if url.path == "/api/auth/session": data = {"user": active_user}
        elif url.path.endswith("/auth/google/config"):
            data = {"enabled": True, "web_enabled": True, "client_id": "fixture.apps.googleusercontent.com"}
        elif url.path in ("/api/auth/register", "/api/auth/login"):
            body = request.post_data_json
            assert body["tos_accepted"] is True and body["age_confirmed"] is True
            if method == "Google": assert body["signup"] is True
            calls.append({"path": url.path, "tos_accepted": body["tos_accepted"], "age_confirmed": body["age_confirmed"]})
            active_user = USER
            data = {"user": USER, "new_account": True}
        return route.fulfill(json={"success": True, "data": data})
    context.route("**/*", fixture)
    page = context.new_page()
    page.on("pageerror", lambda error: errors.append(str(error)))
    page.goto(BASE + "/register")
    page.get_by_text("Wajib dicentang sebelum mendaftar dengan email atau Google.", exact=False).wait_for()
    submit = page.get_by_role("button", name="Daftar sebagai Reader")
    assert submit.is_disabled()
    assert page.get_by_role("button", name="Daftar dengan Google fixture").count() == 0
    assert not calls
    page.screenshot(path=str(OUT / f"registration-required-{method.lower()}-390.png"), full_page=True)
    page.get_by_role("checkbox", name="Saya berusia minimal 13 tahun", exact=False).check()
    assert submit.is_enabled()
    google = page.get_by_role("button", name="Daftar dengan Google fixture")
    google.wait_for()
    page.get_by_role("checkbox", name="Saya berusia minimal 13 tahun", exact=False).uncheck()
    assert submit.is_disabled()
    assert google.count() == 0
    assert not calls
    page.get_by_role("checkbox", name="Saya berusia minimal 13 tahun", exact=False).check()
    if method == "Google": google.click()
    else:
        page.get_by_placeholder("Nama lengkap / pena").fill("Consent Fixture")
        page.get_by_placeholder("username_unik").fill("consent_fixture")
        page.get_by_placeholder("nama@email.com").fill(USER["email"])
        page.get_by_placeholder("Minimal 8 karakter").fill("fixture-only-password")
        submit.click()
    page.wait_for_url("**/onboarding")
    assert len(calls) == 1
    assert not errors, errors
    page.screenshot(path=str(OUT / f"registration-{method.lower()}-390.png"), full_page=True)
    context.close()
    return {"method": method, "consent_gates_both_paths": True, "request": calls[0], "page_errors": errors}

def unavailable_content(browser):
    context = browser.new_context(viewport={"width": 390, "height": 844})
    errors = []
    def fixture(route):
        url = urlsplit(route.request.url)
        if url.netloc != urlsplit(BASE).netloc: return route.abort()
        if not url.path.startswith("/api/"): return route.continue_()
        if url.path == "/api/auth/session": return route.fulfill(json={"success": True, "data": {"user": None}})
        return route.fulfill(status=404, json={"success": False, "message": "Konten tidak tersedia."})
    context.route("**/*", fixture)
    page = context.new_page()
    page.on("pageerror", lambda error: errors.append(str(error)))
    page.goto(BASE + "/series/9500")
    page.get_by_text("Karya tidak ditemukan", exact=True).wait_for()
    assert page.get_by_role("link", name="Kembali ke Beranda", exact=True).is_visible()
    page.goto(BASE + "/read/9500/9501")
    page.get_by_text("Konten tidak tersedia.", exact=True).wait_for()
    assert not errors, errors
    context.close()
    return {"missing_series_and_episode_show_message": True, "page_errors": errors}

with sync_playwright() as p:
    browser = p.chromium.launch()
    results = [run(browser, method) for method in ("email", "Google")]
    results.append(unavailable_content(browser))
    browser.close()
OUT.mkdir(exist_ok=True, parents=True)
(OUT / "registration-consent-browser.json").write_text(json.dumps({"local_fixtures_only": True, "results": results}, indent=2))
print(json.dumps(results))

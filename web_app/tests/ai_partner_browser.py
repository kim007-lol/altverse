"""Local-only AI component acceptance fixtures; blocks every external request."""
import copy
import json
from pathlib import Path
import sys
from urllib.parse import urlsplit
from playwright.sync_api import sync_playwright, expect

BASE=(sys.argv[1] if len(sys.argv)>1 else "http://localhost:3027").rstrip("/")
assert urlsplit(BASE).hostname in ("localhost","127.0.0.1")
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/"scratch/qc10-fixes-20261121/ai-web-ux"
OUT.mkdir(parents=True,exist_ok=True)
FIXTURE=json.loads((ROOT/"contracts/ai-studio-fixture.json").read_text(encoding="utf-8"))
USER={"id":9501,"role":"author","name":"AI Fixture","email":"ai-fixture@example.invalid","language_preference":"en"}

def setup(browser,width=390,scenario="ready"):
    context=browser.new_context(viewport={"width":width,"height":900})
    state=copy.deepcopy(FIXTURE)
    state["context"]["greeting"]="The author supplied this story context."
    calls,errors=[],[]
    jobs={}
    if scenario=="unavailable":
        state["capabilities"].update(available=False,reason="JANGAN tampilkan pesan provider mentah ini")
    if scenario=="capacity":
        state["canvas"]["max_new_units"]=0
        state["session"]["blueprint"]=copy.deepcopy(FIXTURE["blueprint"])
    def route_request(route):
        request=route.request
        url=urlsplit(request.url)
        if url.netloc!=urlsplit(BASE).netloc: return route.abort()
        if not url.path.startswith("/api/"):return route.continue_()
        data={}
        if url.path=="/api/auth/session":data={"user":USER}
        elif url.path.endswith("/ai/state"):data=state
        elif "/ai/jobs/" in url.path:
            job=jobs[url.path.rsplit("/",1)[1]]
            data={"job":{**job,"status":"succeeded"}}
        elif url.path.endswith("/ai/blueprint"):
            body=request.post_data_json
            calls.append({"action":"approve","body":body})
            state["session"]["blueprint"]=body["blueprint"]
            state["session"]["revision"]+=1
        elif any(url.path.endswith("/ai/"+action) for action in ("chat","prepare","inline-assist")):
            action=url.path.rsplit("/",1)[1]
            body=request.post_data_json
            calls.append({"action":action,"body":body})
            if scenario=="error":return route.fulfill(status=429,json={"success":False,"data":{"code":"quota_exhausted"},"message":"provider-secret-canary"})
            job={"id":"fixture-"+str(len(calls)),"status":"queued","action":action,"result":{"clarifying_questions":["Should the caller reveal a name?"],"quick_chips":[]}}
            if action=="chat" and body.get("intent")=="blueprint":
                state["session"]["blueprint"]={**copy.deepcopy(FIXTURE["blueprint"]),"approved":False}
            if action in ("prepare","inline-assist"):
                state["session"]["proposal"]={"id":"proposal","kind":"modern","summary":"A complete call with its media and next connection.","insert_mode":"replace_empty","content":{"scenes":[{"id":"call","type":"call","title":"Laras answers","transcript":[{"sender":"laras","text":f"Line {index+1}"} for index in range(65)],"audio_url":"owned/call.mp3","next":"end"},{"id":"end","type":"ending","title":"At the library","text":"Laras decides to visit the library."}]}}
            state["session"]["revision"]+=1
            jobs[job["id"]]=job
            data={"job":job}
        return route.fulfill(json={"success":True,"data":data})
    context.route("**/*",route_request)
    page=context.new_page()
    page.on("pageerror",lambda error:errors.append(str(error)))
    page.goto(BASE+"/qc-ai-partner-fixture")
    page.get_by_role("button",name="AI partner",exact=True).click()
    page.get_by_role("dialog",name="AI Story Partner",exact=True).wait_for()
    page.get_by_role("button",name="Find ideas",exact=True).wait_for()
    return context,page,calls,errors

def guided_flow(browser,width):
    context,page,calls,errors=setup(browser,width)
    dialog=page.get_by_role("dialog")
    brief=page.get_by_label("Your idea or instructions",exact=True)
    brief.fill("Continue from the last call; keep every established character fact.")
    for goal in ("Continue the story","Plan an episode","Polish this scene","Find ideas"):
        page.get_by_role("button",name=goal,exact=True).click()
        expect(brief).to_have_value("Continue from the last call; keep every established character fact.")
    assert not calls
    assert not page.get_by_text("Story continuity",exact=True).is_visible()
    page.screenshot(path=str(OUT/f"guided-en-{width}.png"),full_page=True)
    page.evaluate("window.setFixtureLocale('id')")
    page.get_by_role("button",name="Rencanakan episode",exact=True).click()
    assert not calls
    page.get_by_role("button",name="Susun rencana episode",exact=True).click()
    page.get_by_role("button",name="Setujui rencana",exact=True).wait_for()
    assert calls[0]["body"]["message"]=="Continue from the last call; keep every established character fact."
    assert calls[0]["body"]["intent"]=="blueprint"
    page.get_by_role("button",name="Setujui rencana",exact=True).click()
    page.get_by_role("button",name="Buat draf untuk ditinjau",exact=True).click()
    page.get_by_role("heading",name="Tinjau sebelum menerapkan",exact=True).wait_for()
    last=page.get_by_text("Laras: Line 65",exact=True)
    assert not last.is_visible()
    assert page.get_by_text("Media 1: owned/call.mp3",exact=True).is_visible()
    page.get_by_text("Tampilkan 57 baris lainnya",exact=True).click()
    assert last.is_visible()
    assert page.get_by_text("Pilihan / sambungan 1: → At the library",exact=True).is_visible()
    apply=page.get_by_role("button",name="Terapkan usulan ke draf",exact=True)
    assert apply.is_disabled()
    page.get_by_role("checkbox",name="Saya sudah memeriksa usulan dan sambungannya.",exact=True).check()
    assert apply.is_enabled()
    page.screenshot(path=str(OUT/f"preview-id-{width}.png"),full_page=True)
    assert len(calls)==3
    assert dialog.evaluate("el=>el.scrollWidth<=el.clientWidth+1")
    assert not errors,errors
    context.close()
    return {"viewport":width,"explicit_only":True,"brief_exact":True,"full_65_line_preview":True,"review_gate":True,"page_errors":errors}

def state_views(browser,scenario):
    context,page,calls,errors=setup(browser,390,scenario)
    if scenario=="capacity":
        page.get_by_role("button",name="Episode plan",exact=True).click()
        expect(page.get_by_text("More parts cannot be added because of scene or plan limits.",exact=False)).to_be_visible()
        assert page.get_by_role("button",name="Create draft for review",exact=True).is_disabled()
        page.evaluate("window.setFixtureLocale('id')")
        expect(page.get_by_text("Belum bisa menambah bagian karena batas adegan atau fitur paket akun.",exact=False)).to_be_visible()
    elif scenario=="unavailable":
        expect(page.get_by_text("AI is busy or waiting for usage limits to reset.",exact=False)).to_be_visible()
        assert "JANGAN" not in page.get_by_role("dialog").inner_text()
        page.evaluate("window.setFixtureLocale('id')")
        expect(page.get_by_text("Layanan AI sedang sibuk",exact=False)).to_be_visible()
    else:
        brief=page.get_by_label("Your idea or instructions",exact=True)
        brief.fill("Keep this brief after a quota error.")
        page.get_by_role("button",name="Send idea",exact=True).click()
        expect(page.get_by_text("Today's AI quota is used up.",exact=False).first).to_be_visible()
        expect(brief).to_have_value("Keep this brief after a quota error.")
        assert "provider-secret" not in page.get_by_role("dialog").inner_text()
        page.evaluate("window.setFixtureLocale('id')")
        expect(page.get_by_text("Kuota AI hari ini sudah habis.",exact=False).first).to_be_visible()
    page.screenshot(path=str(OUT/f"state-{scenario}-id-390.png"),full_page=True)
    assert not errors,errors
    context.close()
    return {"state":scenario,"en_and_id_verified":True,"no_provider_details":True,"requests":len(calls),"page_errors":errors}

fixture_route=ROOT/"web_app/app/qc-ai-partner-fixture/page.tsx"
assert not fixture_route.exists(), "Do not overwrite an application route"
fixture_route.parent.mkdir(exist_ok=True)
fixture_route.write_text((Path(__file__).parent/"fixtures/ai_partner_page.tsx").read_text(encoding="utf-8"),encoding="utf-8")
try:
    with sync_playwright() as p:
        browser=p.chromium.launch()
        results=[guided_flow(browser,width) for width in (390,1280)]
        results.extend(state_views(browser,scenario) for scenario in ("unavailable","capacity","error"))
        browser.close()
finally:
    fixture_route.unlink()
    fixture_route.parent.rmdir()
(OUT/"browser-results.json").write_text(json.dumps({"local_fixtures_only":True,"results":results},indent=2),encoding="utf-8")
print(json.dumps(results))

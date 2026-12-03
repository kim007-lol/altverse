"""Real Classic workspace + AI save-barrier fixtures; local requests only."""
import copy
import hashlib
import json
from pathlib import Path
import sys
from urllib.parse import urlsplit
from playwright.sync_api import sync_playwright, expect
from classic_qc10_browser import ORIGINAL

BASE=(sys.argv[1] if len(sys.argv)>1 else "http://localhost:3027").rstrip("/")
assert urlsplit(BASE).hostname in ("localhost","127.0.0.1")
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/"scratch/qc10-fixes-20261121/ai-web-ux"
OUT.mkdir(parents=True,exist_ok=True)
USER={"id":9501,"name":"Classic AI Fixture","role":"author","is_author_pro":True,"language_preference":"en"}

def run(browser,fail_save=False):
    panels=[copy.deepcopy(ORIGINAL)]
    panels[0]["doc_json"]["messages"]=panels[0]["doc_json"]["messages"][:1]
    settings={"watermark_text":"Altverse QC"}
    writes,uploads,starts,errors=[],[],[],[]
    reads=0
    state=json.loads((ROOT/"contracts/ai-studio-fixture.json").read_text(encoding="utf-8"))
    state["series"].update(id=50,au_type="classic")
    state["episode"].update(id=77,modern_source_type="studio")
    state["memory"]["episodes"]=[]
    state["context"].update(greeting="The author supplied this context.",previous_episode_id=0,current_source=None)
    def fixture(route):
        nonlocal reads,settings
        req=route.request
        url=urlsplit(req.url)
        if url.netloc!=urlsplit(BASE).netloc:return route.abort()
        path=url.path
        if not path.startswith("/api/"):return route.continue_()
        data={}
        if path=="/api/auth/session":data={"user":USER}
        elif path.endswith("/auth/me"):data=USER
        elif path.endswith("/classic-studio"):
            data={"episode_id":77,"series_id":50,"classic_aspect_ratio":"4:5","classic_settings":settings,"characters":[{"char_key":"bunda","display_name":"Bunda"}],"panels":panels}
        elif path.endswith("/author/episodes/77"):data={"episode":{"id":77,"series_id":50,"title":"Classic AI Native"}}
        elif path.endswith("/classic-templates"):data={"templates":[]}
        elif path.endswith("/classic-settings"):
            writes.append("settings")
            if fail_save:return route.fulfill(status=422,json={"success":False,"data":{},"message":"fixture-save-failed"})
            settings=req.post_data_json["classic_settings"]
        elif path.endswith("/panels/reorder"):
            writes.append("reorder")
            panels[:]=[next(p for p in panels if p["panel_uid"]==uid) for uid in req.post_data_json["panel_uids"]]
        elif "/author/panels/" in path and req.method=="PUT":
            writes.append("panel-update")
            panel=next(p for p in panels if p["panel_uid"]==path.rsplit("/",1)[1])
            panel.update(req.post_data_json)
            panel["doc_hash"]=hashlib.sha256(json.dumps(panel["doc_json"],sort_keys=True).encode()).hexdigest()
            data={"panel":panel}
        elif path.endswith("/panels") and req.method=="POST":
            writes.append("panel-create")
            panel={**req.post_data_json,"id":202,"panel_uid":"86b36a92-8eaa-494e-b72a-1572510f9bd1","position":len(panels)+1,"aspect_ratio":"4:5","render_status":"stale","needs_rerender":True}
            panel["doc_hash"]=hashlib.sha256(json.dumps(panel["doc_json"],sort_keys=True).encode()).hexdigest()
            panels.append(panel)
            data={"panel":panel}
        elif path.endswith("/render-upload"):
            uid=path.split("/")[-2]
            panel=next(p for p in panels if p["panel_uid"]==uid)
            panel.update(render_status="rendered",rendered_doc_hash=panel["doc_hash"],render_r2_key="owned/"+uid+".webp",needs_rerender=False)
            uploads.append({"uid":uid,"bytes":len(req.post_data_buffer)})
            data={"panel":panel}
        elif path.endswith("/ai/state"):
            reads+=1
            state["canvas"].update(is_empty=False,anchors=[{"id":p["panel_uid"],"title":"Slide "+str(index+1)} for index,p in enumerate(panels)])
            data=state
        elif path.endswith("/ai/inline-assist"):
            body=req.post_data_json
            starts.append(body)
            selected=next(p for p in panels if p["panel_uid"]==body["target_id"])
            state["session"]["proposal"]={"id":"inline","kind":"classic","summary":"Review this whole slide.","target_id":body["target_id"],"insert_mode":"","content":{"panels":[selected]}}
            data={"job":{"id":"inline","action":"inline-assist","status":"succeeded","result":{}}}
        return route.fulfill(json={"success":True,"data":data})
    context=browser.new_context(viewport={"width":1440,"height":1000})
    context.route("**/*",fixture)
    page=context.new_page()
    page.on("pageerror",lambda error:errors.append(str(error)))
    page.goto(BASE+"/author/episodes/77/classic-studio?seriesId=50")
    page.get_by_role("heading",name="Classic AI Native",exact=True).wait_for()
    page.get_by_role("button",name="AI partner",exact=True).click()
    page.get_by_role("button",name="Find ideas",exact=True).wait_for()
    assert reads==1 and not writes and not uploads and not starts
    page.get_by_role("button",name="Close AI",exact=True).click()
    add=page.get_by_title("Tambah Slide Chat",exact=True)
    if not add.is_visible():page.get_by_role("button",name="Daftar slide",exact=True).click()
    add.click()
    drawer=page.get_by_role("dialog",name="Daftar slide",exact=True)
    if drawer.is_visible():drawer.get_by_role("button",name="Tutup",exact=True).click()
    page.get_by_role("button",name="AI partner",exact=True).click()
    if fail_save:
        expect(page.get_by_text("The draft is not saved yet.",exact=False)).to_be_visible()
        assert reads==1 and not uploads and not starts
    else:
        expect(page.get_by_role("button",name="Polish this slide",exact=True)).to_be_enabled()
        assert reads==2 and writes.count("panel-create")==1 and not uploads,(reads,writes,uploads,page.get_by_role("dialog").inner_text())
        dirty_writes=len(writes)
        page.get_by_role("button",name="Polish this slide",exact=True).click()
        page.get_by_label("Your idea or instructions",exact=True).fill("Polish the saved new slide.")
        page.get_by_role("button",name="Prepare polish",exact=True).click()
        page.get_by_role("heading",name="Review before applying",exact=True).wait_for()
        assert starts[0]["target_id"]==panels[1]["panel_uid"]
        assert len(writes)==dirty_writes and not uploads
        page.get_by_role("button",name="Close AI",exact=True).click()
        page.get_by_role("button",name="Simpan & Render",exact=True).click()
        page.get_by_text("Slide, urutan, dan hasil render sudah dikonfirmasi tersimpan.",exact=True).wait_for(timeout=60000)
        assert len(uploads)==2 and all(item["bytes"]>0 for item in uploads)
    page.screenshot(path=str(OUT/("classic-state-save-failure.png" if fail_save else "classic-docs-only-then-render.png")),full_page=True)
    assert not errors,errors
    context.close()
    return {"save_failure":fail_save,"clean_open_zero_writes":True,"state_reads":reads,"native_writes":writes,"uploads":uploads,"explicit_inline_requests":len(starts),"new_uid_used":not fail_save,"page_errors":errors}

with sync_playwright() as p:
    browser=p.chromium.launch()
    results=[run(browser),run(browser,True)]
    browser.close()
(OUT/"classic-native-browser.json").write_text(json.dumps({"local_fixtures_only":True,"results":results},indent=2),encoding="utf-8")
print(json.dumps(results))

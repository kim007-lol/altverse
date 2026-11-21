"""Run with Python Playwright and Chromium against a local production Web build.

Usage: python tests/studio_ui_browser.py http://127.0.0.1:3001
The browser uses local HTTP fixtures and never writes episodes.
"""

import json
import sys
from urllib.parse import urlparse

from playwright.sync_api import sync_playwright

BASE = sys.argv[1] if len(sys.argv) == 2 else "http://127.0.0.1:3001"
if urlparse(BASE).hostname not in ("127.0.0.1", "localhost"):
    raise SystemExit("Run this fixture test against a local Web build.")
USER = {"id": 9100, "name": "Author QC", "role": "author", "is_author_pro": True}
DOCUMENT = {
    "format_version": 2,
    "phone": {
        "format_version": 2,
        "meta": {"title": "Pulang Sebelum Hujan", "description": "QC lokal dengan API mock"},
        "device": {
            "owner": "Nara", "chat_app": "imessage", "start_minute": 1110,
            "start_date": "Kamis, 19 November", "appearance": "light", "allow_reader_name": True,
            "home_screen": {"apps": ["chat", "notes", "photos", "social"], "dock": ["phone", "browser", "music"], "widgets": ["weather"], "hidden": []},
        },
        "characters": {
            "owner": {"id": "nara", "name": "Nara", "role": "owner"},
            "companion": {"id": "juno", "name": "Juno", "role": "companion"},
        },
        "apps": {"notes": [{"id": "n1", "title": "Janji sore ini", "body": "Sampai di stasiun sebelum hujan."}], "weather": {"city": "Jakarta", "temperature": 28}, "photos": {"sections": []}},
        "app_status": {"social": "locked"},
    },
    "script": {
        "format_version": 2, "revision": 4,
        "flow": {
            "start": "opening", "playback": "manual",
            "scenes": [
                {"id": "opening", "type": "chat", "title": "Sebelum hujan", "contact": "juno", "messages": [{"sender": "them", "text": "Aku sudah sampai stasiun."}, {"sender": "me", "text": "Tunggu aku, lima menit lagi."}], "next": "choice"},
                {"id": "choice", "type": "choice", "title": "Pilih arah pulang", "contact": "juno", "text": "Kita pulang lewat mana?", "choices": [{"text": "Lewat taman", "to": "good", "point": 1}, {"text": "Naik kereta", "to": "good"}]},
            ],
            "endings": {"good": {"title": "Sampai rumah", "summary": "Kalian pulang sebelum hujan."}},
        },
    },
}
TITLE = "Episode SebelumHujanDiStasiunYangTidakPernahSepiSekalipun"
DOCUMENT["phone"]["meta"]["title"] = TITLE
CLASSIC = {
    "episode_id": 77, "series_id": 50, "classic_aspect_ratio": "4:5",
    "classic_settings": {"watermark_text": "Altverse QC"},
    "characters": [{"char_key": "nara", "display_name": "Nara"}],
    "panels": [{
        "id": 201, "panel_uid": "76b36a92-8eaa-494e-b72a-1572510f9bd0",
        "position": 1, "mode": "image", "skin": "upload_image", "theme": "light",
        "aspect_ratio": "4:5", "needs_rerender": True,
        "doc_json": {"contactId": "nara", "statusBar": {
            "time": "21:15", "signal": 4, "batteryPct": 78, "operator": "Operator",
        }},
    }],
}

def route_fixture(route, requests):
    request = route.request
    url = urlparse(request.url)
    if url.scheme not in ("http", "https"):
        return route.continue_()
    if url.netloc != urlparse(BASE).netloc:
        return route.abort()
    path = url.path
    if not path.startswith("/api/"):
        return route.continue_()
    requests.append([request.method, path])
    data = {}
    if path == "/api/auth/session":
        data = {"user": USER}
    elif path.endswith("/auth/me"):
        data = USER
    elif path.endswith("/modern-studio"):
        data = {"document": DOCUMENT, "revision": 4, "published_revision": 0, "series_id": 50}
    elif path.endswith("/classic-studio"):
        data = CLASSIC
    elif path.endswith("/author/episodes/77"):
        data = {"episode": {"id": 77, "series_id": 50, "title": TITLE}}
    elif path.endswith("/classic-templates"):
        data = {"templates": []}
    elif path.endswith("/notifications/unread-count"):
        data = {"count": 0}
    route.fulfill(status=200, json={"success": True, "data": data})

def snapshot(page, area, phase):
    return page.evaluate(r"""([area,phase]) => {
      const panel = document.querySelector(area);
      const ctx = document.createElement('canvas').getContext('2d', {willReadFrequently:true});
      const rgb = (value) => {
        ctx.clearRect(0,0,1,1);
        ctx.fillStyle = value;
        ctx.fillRect(0,0,1,1);
        const [r,g,b,a] = ctx.getImageData(0,0,1,1).data;
        return [r,g,b,a/255];
      };
      const over = (fg,bg) => fg.slice(0,3).map((n,k)=>n*(fg[3]??1)+bg[k]*(1-(fg[3]??1)));
      const lum = (v) => v.map(x => x/255).map(x => x <= .04045 ? x/12.92 : ((x+.055)/1.055)**2.4)
        .reduce((t,x,i) => t+x*[.2126,.7152,.0722][i],0);
      const contrast = (fg,bg) => {
        const a = lum(over(fg,bg)), b = lum(bg);
        return +( (Math.max(a,b)+.05)/(Math.min(a,b)+.05) ).toFixed(2);
      };
      const bg = (e) => {
        const layers = [];
        for (let n=e;n;n=n.parentElement) layers.push(rgb(getComputedStyle(n).backgroundColor));
        return layers.reverse().reduce((base,c)=>over(c,base),[255,255,255]);
      };
      const left = (e) => e.getBoundingClientRect().left;
      const right = (e) => e.getBoundingClientRect().right;
      const shown = (e) => e.checkVisibility({visibilityProperty:true,contentVisibilityAuto:true}) &&
        (!e.closest('details:not([open])') || e.closest('summary'));
      const tag = (e) => (e.getAttribute('aria-label') || e.getAttribute('title') ||
        e.getAttribute('placeholder') || e.closest('label')?.innerText || e.innerText || e.tagName).trim().slice(0,100);
      const fields = [...panel.querySelectorAll('input:not([type=hidden],[type=file],[type=checkbox],[type=radio],[type=range],[type=color]), select, textarea')]
        .filter(shown).map(e => ({type:e.tagName,label:tag(e),contrast:contrast(rgb(getComputedStyle(e).color),bg(e)),right:Math.round(right(e)),left:Math.round(left(e)),scheme:getComputedStyle(e).colorScheme}));
      const actions = [...panel.querySelectorAll('header button,header summary,button[class*="__primary"]')].filter(shown)
        .map(e=>({label:tag(e),left:Math.round(left(e)),right:Math.round(right(e)),width:Math.round(right(e)-left(e)),contrast:e.disabled?null:contrast(rgb(getComputedStyle(e).color),bg(e))}));
      return {phase, width:innerWidth, scrollWidth:document.documentElement.scrollWidth,
        fields, actions, overflow:[...panel.querySelectorAll('*')].filter(e=>shown(e) &&
           right(e)>innerWidth+5 && getComputedStyle(e).position!=='fixed' &&
           !e.closest('nav,[aria-label="Pratinjau HP"],[class*=mapViewport],[class*=sceneRail]'))
           .sort((a,b)=>right(b)-right(a)).slice(0,15)
           .map(e=>({tag:e.tagName,label:tag(e),right:Math.round(right(e)),cl:typeof e.className==='string'?e.className.slice(0,100):''}))};
    }""", [area, phase])

def main():
    report = []
    with sync_playwright() as pw:
        browser = pw.chromium.launch()
        for mode in ("classic", "modern"):
            for width, theme, zoom in [(320,"light",1),(390,"light",1),(320,"dark",1),
                                       (390,"dark",1),(390,"light",1.25),(1024,"dark",1),(1440,"light",1)]:
                ctx = browser.new_context(viewport={"width":width,"height":844},
                                          color_scheme=theme, reduced_motion="reduce")
                ctx.add_init_script(
                    f"localStorage.setItem('altverse_theme_preset','popPanel');"
                    f"localStorage.setItem('altverse_theme_brightness','{theme}');"
                    "localStorage.setItem('altverse_theme_beige_v2','1');")
                requests, errors = [], []
                ctx.route("**/*", lambda route: route_fixture(route, requests))
                page = ctx.new_page()
                page.on("pageerror", lambda error: errors.append(str(error)))
                page.goto(f"{BASE}/author/episodes/77/{mode}-studio?seriesId=50", wait_until="domcontentloaded")
                page.get_by_role("heading", name=TITLE, exact=True).wait_for(timeout=30000)
                if zoom != 1:
                    page.evaluate("(zoom) => {document.body.style.zoom = zoom}", zoom)
                if mode == "classic":
                    area = "div.min-h-screen:has(>header [aria-label='Kembali'])"
                    page.get_by_role("button", name="Gaya & pengaturan").click()
                    page.get_by_text("Pengaturan Status Bar & Area Pesan", exact=True).wait_for()
                    phases = [snapshot(page, area, "properties")]
                else:
                    area = "div[class*='modern-studio-module'][class*='studio']:has(>nav[aria-label='Langkah penulisan'])"
                    steps = page.get_by_role("navigation", name="Langkah penulisan").get_by_role("button")
                    phases = [snapshot(page, area, "details")]
                    steps.nth(1).click()
                    phases.append(snapshot(page, area, "device"))
                    steps.nth(2).click()
                    phases.append(snapshot(page, area, "scenes"))
                    steps.nth(4).click()
                    publish = page.get_by_role("button", name="Terbitkan episode", exact=True)
                    phases.append(snapshot(page, area, "publish"))
                    if publish.is_enabled():
                        publish.click()
                        dialog = page.get_by_role("dialog", name="Konfirmasi terbitkan")
                        dialog.wait_for()
                        assert dialog.evaluate("e => e.matches(':modal')")
                        page.keyboard.press("Escape")
                        dialog.wait_for(state="hidden")
                assert all(method == "GET" for method, _ in requests), requests
                result = {"mode":mode,"viewport":width,"theme":theme,"zoom":zoom,
                          "phases":phases,"page_errors":errors}
                report.append(result)
                print(json.dumps({"mode":mode,"width":width,"theme":theme,"zoom":zoom,
                    "states":[{"phase":p["phase"],"page_width":p["scrollWidth"],
                               "low_contrast":[x for x in p["fields"]+p["actions"] if x["contrast"] is not None and x["contrast"]<4.5],
                               "field_count":len(p["fields"]),
                               "offscreen_actions":[x for x in p["actions"] if x["left"]<0 or x["right"]>width],
                               "overflow_examples":p["overflow"][:4]} for p in phases],
                    "errors":errors}), flush=True)
                ctx.close()
        browser.close()
    failures = []
    for result in report:
        context = (result['mode'], result['viewport'], result['theme'], result['zoom'])
        if result['page_errors']:
            failures.append((context, result['page_errors']))
        for phase in result['phases']:
            if phase['scrollWidth'] > phase['width']:
                failures.append((context, phase['phase'], 'horizontal overflow', phase['scrollWidth']))
            for control in phase['fields'] + phase['actions']:
                if control['contrast'] is not None and control['contrast'] < 4.5:
                    failures.append((context, phase['phase'], 'contrast under 4.5', control))
                if control['left'] < -1 or control['right'] > phase['width'] + 1:
                    failures.append((context, phase['phase'], 'control outside viewport', control))
    assert not failures, json.dumps(failures, indent=2)
    print(f'{len(report)} Studio viewport and theme cases passed.')

if __name__ == "__main__":
    main()

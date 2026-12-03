"""Local HTTP fixtures only; no network requests or content writes to production."""
import copy
import json
import sys
from pathlib import Path
from urllib.parse import urlsplit
from playwright.sync_api import sync_playwright, expect

BASE = (sys.argv[1] if len(sys.argv) > 1 else 'http://127.0.0.1:3014').rstrip('/')
assert urlsplit(BASE).hostname in ('localhost', '127.0.0.1')
OUT = Path(__file__).resolve().parents[2] / 'scratch/qc10-fixes-20261121'
OUT.mkdir(parents=True, exist_ok=True)
DOCUMENT = {
    'format_version': 2,
    'phone': {'format_version': 2, 'has_passcode': True, 'passcode_length': 4,
        'device': {'has_passcode': True, 'passcode_length': 4, 'owner': 'Arka', 'appearance': 'dark', 'chat_app': 'imessage', 'start_minute': 1245,
            'home_screen': {'widgets': ['weather', 'calendar', 'clock'], 'apps': ['chat'], 'dock': [], 'hidden': []}},
        'apps': {'weather': {'temperature': 0}},
        'characters': {'owner': {'id':'arka','name':'Arka'}, 'companion': {'id':'rani','name':'Rani'}}},
    'script': {'format_version': 2, 'revision': 7,
        'flow': {'start':'choice', 'playback':'guided', 'scenes': [
            {'id':'choice','type':'choice','contact':'rani','choices':[{'text':'Aku sudah siap.','to':'call'}]},
            {'id':'call','type':'call','contact':'rani','transcript':'Tunggu di stasiun.','next':'end'},
            {'id':'end','type':'blackout','text':'Sampai jumpa.'}]}}
}

def run(browser, width):
    context = browser.new_context(viewport={'width':width,'height':900}, reduced_motion='reduce')
    page = context.new_page()
    errors, calls = [], []
    page.on('pageerror', lambda error: errors.append(str(error)))
    doc = copy.deepcopy(DOCUMENT)

    def fixture(route):
        request = route.request
        url = urlsplit(request.url)
        if url.netloc != urlsplit(BASE).netloc: return route.abort()
        if not url.path.startswith('/api/'): return route.continue_()
        calls.append([request.method,url.path])
        data = {}
        if url.path == '/api/auth/session': data = {'user':None}
        elif url.path.endswith('/verify-passcode'):
            assert json.loads(request.post_data)['passcode']=='1234'
            data = {'valid':True, 'reader_document':doc}
        elif url.path.endswith('/episodes/1'):
            phone = copy.deepcopy(doc['phone'])
            phone.pop('apps', None)
            data = {'episode':{'id':7,'title':'QC10 lokal','series_id':9,'episode_number':1},'au_type':'modern','modern_passcode_required':True,'phone_config':phone,'au_script':{},'pages':[]}
        elif url.path.endswith('/episodes'): data = {'episodes':[{'id':7,'episode_number':1,'title':'QC10 lokal'}]}
        route.fulfill(status=200,json={'success':True,'data':data})

    context.route('**/*', fixture)
    page.goto(BASE+'/series/9/1',wait_until='domcontentloaded')
    expect(page.get_by_role('button',name='Buka ponsel ↑',exact=True)).to_be_visible(timeout=60000)
    assert page.get_by_text('Tanggal cerita',exact=True).count()==0
    expect(page.get_by_text('Cerita menunggu',exact=True).first).to_be_visible()
    page.get_by_role('button',name='Buka ponsel ↑',exact=True).click()
    expect(page.get_by_text('Progres tersimpan di perangkat ini.',exact=False)).to_be_visible()
    for digit in '1234': page.get_by_role('button',name=digit,exact=True).click()
    expect(page.get_by_role('button',name='Jam cerita',exact=False)).to_be_visible()
    expect(page.get_by_text('0°',exact=True)).to_be_visible()
    assert page.locator('button').filter(has_text='Kalender').count()==1
    assert page.evaluate('document.documentElement.scrollWidth <= innerWidth')
    page.screenshot(path=str(OUT/f'modern-widgets-{width}.png'),full_page=True)
    page.get_by_role('button',name='Lanjutkan cerita',exact=True).click()
    page.get_by_role('button',name='Aku sudah siap.',exact=True).click()
    page.get_by_role('textbox',name='Balasan pilihan',exact=True).fill('Aku menuju stasiun.')
    expect(page.get_by_role('button',name='Kirim balasan',exact=True)).to_be_enabled()
    page.get_by_role('button',name='Kirim balasan',exact=True).click()
    expect(page.get_by_text('Aku menuju stasiun.',exact=False)).to_be_visible()
    page.screenshot(path=str(OUT/f'modern-keyboard-{width}.png'),full_page=True)
    page.get_by_role('button',name='Lanjutkan setelah balasan',exact=True).click()
    page.wait_for_function("() => JSON.parse(localStorage.getItem('altverse_modern_graph_guest_9_7')||'{}').flow_state?.scene_id === 'call'")
    page.reload(wait_until='domcontentloaded')
    page.get_by_role('button',name='Buka ponsel ↑',exact=True).click()
    for digit in '1234': page.get_by_role('button',name=digit,exact=True).click()
    expect(page.get_by_text('Aku menuju stasiun.',exact=False)).to_be_visible()
    assert page.evaluate("JSON.parse(localStorage.getItem('altverse_modern_graph_guest_9_7')).flow_state.scene_id")=='call'
    assert not any('/au-progress' in path for _,path in calls),calls
    page.screenshot(path=str(OUT/f'modern-progress-{width}.png'),full_page=True)
    assert not errors,errors
    context.close()
    return {'width':width,'physical_keyboard':'pass','guest_resume_after_pin':'pass','three_widgets':'pass','missing_date_placeholder':'pass','zero_temperature':'pass','page_errors':errors}

def run_external_entry(browser):
    context = browser.new_context(viewport={'width':390,'height':900}, reduced_motion='reduce')
    doc = copy.deepcopy(DOCUMENT)
    doc['phone']['meta'] = {'title':'Studio QC10'}
    user = {'id':901,'name':'Author QC','role':'author','is_author_pro':True}
    errors, submitted = [], []
    page=context.new_page()
    page.on('pageerror',lambda error:errors.append(str(error)))
    def fixture(route):
        request=route.request
        parsed=urlsplit(request.url)
        path=parsed.path
        if parsed.netloc != urlsplit(BASE).netloc: return route.abort()
        if not path.startswith('/api/'): return route.continue_()
        data={}
        if path=='/api/auth/session': data={'user':user}
        elif path.endswith('/auth/me'): data=user
        elif path.endswith('/modern-studio'): data={'document':doc,'revision':7,'series_id':9}
        elif path.endswith('/author/episodes/7'): data={'episode':{'id':7,'series_id':9,'title':'Studio QC10'}}
        elif path.endswith('/author/series/9'): data={'id':9,'title':'Seri QC10','au_type':'modern'}
        elif path.endswith('/check-external-url'): data={'normalized_url':'https://example.com/story','external_url':'https://example.com/story#chapter-3','domain':'example.com','embeddable':False,'review_status':'pending_review'}
        elif path.endswith('/episodes'):
            if request.method=='POST':
                payload=json.loads(request.post_data)
                assert payload['modern_source_type']=='external_link'
                assert payload['external_url']=='https://example.com/story#chapter-3'
                submitted.append(payload)
                data={'id':8,**payload,'external_review_status':'pending_review'}
            else: data=[]
        route.fulfill(json={'success':True,'data':data})
    context.route('**/*',fixture)
    page.goto(BASE+'/author/episodes/7/modern-studio?seriesId=9',wait_until='domcontentloaded')
    expect(page.get_by_role('heading',name='Studio QC10',exact=True)).to_be_visible(timeout=30000)
    page.get_by_role('button',name='Buat episode tautan eksternal',exact=True).click()
    dialog=page.get_by_role('dialog',name='Tambah episode',exact=True)
    expect(dialog).to_be_visible()
    expect(page.get_by_label('Tautan cerita publik',exact=True)).to_be_visible()
    page.get_by_label('Judul episode',exact=True).fill('Episode sumber eksternal QC10')
    page.get_by_label('Tautan cerita publik',exact=True).fill('https://example.com/story#chapter-3')
    page.get_by_role('button',name='Cek tautan',exact=True).click()
    expect(page.get_by_text('Tautan baru dan perubahan alamat menunggu peninjauan',exact=False)).to_be_visible()
    page.screenshot(path=str(OUT/'modern-external-entry-390.png'),full_page=True)
    page.get_by_role('button',name='Buat episode',exact=True).click()
    expect(dialog).to_be_hidden()
    assert len(submitted)==1,submitted
    assert not errors,errors
    context.close()
    return {'external_story_studio_entry':'pass','external_submission_pending_review':'pass','fragment_preserved':'pass','page_errors':errors}

with sync_playwright() as pw:
    browser=pw.chromium.launch()
    results=[run(browser,width) for width in (390,1440)]
    results.append(run_external_entry(browser))
    browser.close()
(OUT/'modern-browser.json').write_text(json.dumps(results,indent=2),encoding='utf-8')
print(json.dumps(results,indent=2))

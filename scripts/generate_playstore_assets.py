import os
from playwright.sync_api import sync_playwright
from PIL import Image

BASE_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUTPUT_DIR = os.path.join(BASE_DIR, "docs", "playstore-assets")
os.makedirs(OUTPUT_DIR, exist_ok=True)

print("Mempersiapkan pembuatan aset visual Google Play Store...")

# 1. Play Store Icon (512x512 Full Bleed)
# Google Play automatically applies a 20% corner radius, so the art must be full bleed without pre-clipped corners.
icon_svg = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">
  <defs>
    <filter id="shadow-play" x="-20%" y="-20%" width="140%" height="140%">
      <feDropShadow dx="10" dy="14" stdDeviation="0" flood-color="#1D1611" flood-opacity="1"/>
    </filter>
  </defs>

  <!-- Full Bleed Background #FF5A3C -->
  <rect width="512" height="512" fill="#FF5A3C"/>

  <!-- Subtle Inner Border Frame -->
  <rect x="24" y="24" width="464" height="464" rx="80" ry="80"
        fill="none" stroke="#FFFFFF" stroke-width="4" opacity="0.25"/>
RE
  <!-- Dual-Cards inside Coral Container -->
  <g transform="translate(0, 16)">
    <!-- CARD 2: 'U' (Alternate Universe - Sunny Amber #FFC837, tilted +5.5 deg) -->
    <g transform="rotate(5.5 350 250)" filter="url(#shadow-play)">
      <rect x="235" y="105" width="205" height="285" rx="36" ry="36"
            fill="#FFC837" stroke="#1D1611" stroke-width="12"/>
      <rect x="247" y="117" width="181" height="8" rx="4" ry="4"
            fill="#FFFFFF" opacity="0.4"/>
      <!-- 'U' in Crisp Cream Linen #FFF5EB -->
      <path d="M 275 160 L 315 160 C 321 160, 325 164, 325 170 L 325 248 C 325 272, 337 284, 355 284 C 373 284, 385 272, 385 248 L 385 170 C 385 164, 389 160, 395 160 L 435 160 C 441 160, 445 164, 445 170 L 445 250 C 445 304, 409 336, 355 336 C 301 336, 265 304, 265 250 L 265 170 C 265 164, 269 160, 275 160 Z"
            fill="#FFF5EB" stroke="#1D1611" stroke-width="10" stroke-linejoin="round"/>
    </g>

    <!-- CARD 1: 'A' (Primary - Crisp Cream Linen #FFF5EB, tilted -5.5 deg) -->
    <g transform="rotate(-5.5 160 250)" filter="url(#shadow-play)">
      <rect x="70" y="105" width="205" height="285" rx="36" ry="36"
            fill="#FFF5EB" stroke="#1D1611" stroke-width="12"/>
      <rect x="82" y="117" width="181" height="8" rx="4" ry="4"
            fill="#FFFFFF" opacity="0.6"/>

      <!-- PILL TAG: ALTVERSE (Signature Jet Black with Sunny Amber text) -->
      <rect x="92" y="125" width="105" height="26" rx="13" ry="13"
            fill="#1D1611" stroke="#1D1611" stroke-width="2"/>
      <text x="144" y="142" font-family="-apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif"
            font-size="11" font-weight="900" fill="#FFC837" letter-spacing="1.2" text-anchor="middle">
        ALTVERSE
      </text>

      <!-- 'A' in Signature Comic Coral #FF5A3C -->
      <path d="M 160 160 C 167 160, 173 164, 176 170 L 230 330 C 233 336, 229 342, 222 342 L 188 342 C 183 342, 178 338, 176 333 L 165 304 L 140 304 L 129 333 C 127 338, 122 342, 117 342 L 83 342 C 76 342, 72 336, 75 330 L 129 170 C 132 164, 138 160, 145 160 Z M 152 225 L 144 265 L 161 265 Z"
            fill="#FF5A3C" stroke="#1D1611" stroke-width="10" stroke-linejoin="round"/>

      <!-- Chat Bubble AU Indicator in 'A' -->
      <circle cx="152" cy="245" r="4.5" fill="#FFF5EB"/>
      <circle cx="152" cy="256" r="3" fill="#FFF5EB"/>
    </g>

    <!-- Star portal symbol at crossing corner -->
    <path d="M 235 155 Q 247 155 247 143 Q 247 155 259 155 Q 247 155 247 167 Q 247 155 235 155 Z"
          fill="#FFFFFF" stroke="#1D1611" stroke-width="4"/>
  </g>
</svg>"""

with open(os.path.join(OUTPUT_DIR, "playstore_icon_512.svg"), "w", encoding="utf-8") as f:
    f.write(icon_svg)

print("SVG Icon Play Store disimpan.")

# 2. Render Play Store Icon (512x512 PNG)
icon_html = f"""<!DOCTYPE html>
<html>
<body style="margin:0;padding:0;background:transparent;overflow:hidden;width:512px;height:512px;">
  {icon_svg}
</body>
</html>"""

# 3. Feature Graphic (1024x500 HTML)
feature_html = """<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8">
  <style>
    * { margin: 0; padding: 0; box-sizing: border-box; }
    body {
      width: 1024px;
      height: 500px;
      background: #101017;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", sans-serif;
      overflow: hidden;
      display: flex;
      position: relative;
    }
    /* Dynamic background graphic */
    .bg-shape-1 {
      position: absolute;
      top: -120px;
      right: -80px;
      width: 620px;
      height: 620px;
      border-radius: 50%;
      background: radial-gradient(circle, rgba(255,90,60,0.35) 0%, rgba(255,90,60,0) 70%);
      pointer-events: none;
    }
    .bg-shape-2 {
      position: absolute;
      bottom: -150px;
      left: 100px;
      width: 500px;
      height: 500px;
      border-radius: 50%;
      background: radial-gradient(circle, rgba(255,200,55,0.2) 0%, rgba(255,200,55,0) 70%);
      pointer-events: none;
    }

    .left-content {
      width: 580px;
      padding: 60px 48px;
      display: flex;
      flex-direction: column;
      justify-content: center;
      z-index: 10;
    }
    .badge-tag {
      display: inline-flex;
      align-items: center;
      gap: 8px;
      padding: 6px 14px;
      background: #FF5A3C;
      color: #FFF;
      font-weight: 900;
      font-size: 11px;
      letter-spacing: 0.1em;
      text-transform: uppercase;
      border-radius: 999px;
      border: 2px solid #1D1611;
      box-shadow: 2px 2px 0px #1D1611;
      margin-bottom: 20px;
      width: fit-content;
    }
    h1 {
      font-size: 44px;
      font-weight: 900;
      color: #FFFFFF;
      letter-spacing: -0.02em;
      line-height: 1.15;
      margin-bottom: 14px;
    }
    h1 span.alt { color: #FFFFFF; }
    h1 span.verse { color: #FFC837; }
    p.lead {
      font-size: 15px;
      color: #C0C0D4;
      line-height: 1.5;
      margin-bottom: 24px;
      max-width: 480px;
    }
    .pills-row {
      display: flex;
      gap: 10px;
    }
    .pill {
      background: #181824;
      border: 1.5px solid #2E2E44;
      color: #F0EFF8;
      padding: 8px 14px;
      border-radius: 12px;
      font-size: 12px;
      font-weight: 800;
      box-shadow: 2px 2px 0px #1D1611;
    }

    /* Right visual mockup */
    .right-visual {
      width: 444px;
      position: relative;
      display: flex;
      align-items: center;
      justify-content: center;
      z-index: 10;
    }
    .phone-mockup {
      width: 250px;
      height: 440px;
      background: #09090D;
      border: 6px solid #2B2B3E;
      border-radius: 36px;
      box-shadow: 0 20px 50px rgba(0,0,0,0.8), 0 0 0 2px #1D1611;
      padding: 16px 14px;
      display: flex;
      flex-direction: column;
      transform: rotate(3deg) translateY(10px);
    }
    .phone-notch {
      width: 80px;
      height: 14px;
      background: #181824;
      border-radius: 0 0 10px 10px;
      margin: -16px auto 16px;
    }
    .chat-bubble-received {
      background: #20202F;
      color: #E6E6F5;
      padding: 10px 12px;
      border-radius: 14px 14px 14px 4px;
      font-size: 11px;
      margin-bottom: 10px;
      border: 1px solid #33334A;
      max-width: 85%;
    }
    .chat-bubble-sent {
      background: #FF5A3C;
      color: #FFF;
      padding: 10px 12px;
      border-radius: 14px 14px 4px 14px;
      font-size: 11px;
      margin-bottom: 10px;
      align-self: flex-end;
      font-weight: 600;
      max-width: 85%;
      box-shadow: 2px 2px 0px #1D1611;
    }
    .chat-time {
      font-size: 9px;
      color: rgba(255,255,255,0.6);
      margin-top: 4px;
      text-align: right;
    }

    /* Floating AU Badges */
    .floating-badge {
      position: absolute;
      top: 60px;
      left: 10px;
      background: #FFC837;
      color: #1D1611;
      border: 2px solid #1D1611;
      padding: 8px 14px;
      border-radius: 14px;
      font-weight: 900;
      font-size: 12px;
      box-shadow: 3px 3px 0px #1D1611;
      transform: rotate(-8deg);
      z-index: 20;
    }
    .floating-star {
      position: absolute;
      bottom: 60px;
      right: 25px;
      background: #181824;
      color: #FF5A3C;
      border: 2px solid #FF5A3C;
      padding: 8px 14px;
      border-radius: 14px;
      font-weight: 900;
      font-size: 12px;
      box-shadow: 3px 3px 0px #1D1611;
      transform: rotate(6deg);
      z-index: 20;
    }
  </style>
</head>
<body>
  <div class="bg-shape-1"></div>
  <div class="bg-shape-2"></div>

  <div class="left-content">
    <div class="badge-tag">Platform Cerita AU No. 1</div>
    <h1>Baca & Tulis <span class="alt">Cerita</span> <span class="verse">AU</span></h1>
    <p class="lead">Sensasi membaca Alternative Universe interaktif: simulator chat HP modern, panel webtoon klasik, dan studio kreator.</p>
    <div class="pills-row">
      <div class="pill">Modern Phone AU</div>
      <div class="pill">Webtoon Classic</div>
      <div class="pill">Author Studio</div>
    </div>
  </div>

  <div class="right-visual">
    <div class="floating-badge">Alternative Universe</div>
    <div class="phone-mockup">
      <div class="phone-notch"></div>
      <div style="font-size: 10px; font-weight: 800; color: #FFC837; margin-bottom: 10px; text-transform: uppercase;">Episode 1: Room Chat</div>
      <div class="chat-bubble-received">
        <div>Kak, tau kan universe kita ini bukan realitas yang dulu lagi?</div>
        <div class="chat-time">19:42</div>
      </div>
      <div class="chat-bubble-sent">
        <div>Iya, ini Alternative Universe kita. Semesta baru di mana kita mulai lagi.</div>
        <div class="chat-time">19:43</div>
      </div>
      <div class="chat-bubble-received">
        <div>Bakal seru banget alur cerita kali ini!</div>
        <div class="chat-time">19:44</div>
      </div>
    </div>
    <div class="floating-star">Interaktif & Populer</div>
  </div>
</body>
</html>"""

# 4. Five Play Store Screenshots (1080x1920 each)
def make_screenshot_html(title, subtitle, badge_text, screen_inner_html):
    return f"""<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8">
  <style>
    * {{ margin: 0; padding: 0; box-sizing: border-box; }}
    body {{
      width: 1080px;
      height: 1920px;
      background: #0E0E14;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", sans-serif;
      overflow: hidden;
      display: flex;
      flex-direction: column;
      align-items: center;
      justify-content: flex-start;
      position: relative;
    }}
    .glow-bg {{
      position: absolute;
      top: 100px;
      width: 800px;
      height: 800px;
      border-radius: 50%;
      background: radial-gradient(circle, rgba(255,90,60,0.25) 0%, rgba(255,90,60,0) 70%);
      pointer-events: none;
    }}
    .header-area {{
      margin-top: 100px;
      text-align: center;
      padding: 0 60px;
      z-index: 10;
    }}
    .badge-pill {{
      display: inline-block;
      padding: 10px 24px;
      background: #FF5A3C;
      color: #FFF;
      font-weight: 900;
      font-size: 20px;
      letter-spacing: 0.1em;
      text-transform: uppercase;
      border-radius: 999px;
      border: 3px solid #1D1611;
      box-shadow: 4px 4px 0px #1D1611;
      margin-bottom: 24px;
    }}
    h1 {{
      font-size: 56px;
      font-weight: 900;
      color: #FFFFFF;
      letter-spacing: -0.02em;
      line-height: 1.2;
      margin-bottom: 16px;
    }}
    p.sub {{
      font-size: 26px;
      color: #A2A2BC;
      font-weight: 500;
      max-width: 840px;
      margin: 0 auto;
      line-height: 1.4;
    }}

    /* Phone Frame */
    .phone-container {{
      margin-top: 60px;
      width: 780px;
      height: 1350px;
      background: #000;
      border: 14px solid #222230;
      border-bottom: none;
      border-radius: 64px 64px 0 0;
      box-shadow: 0 -20px 80px rgba(0,0,0,0.9), 0 0 0 3px #1D1611;
      padding: 28px 24px 0;
      display: flex;
      flex-direction: column;
      z-index: 10;
      overflow: hidden;
    }}
    .dynamic-island {{
      width: 220px;
      height: 38px;
      background: #14141E;
      border-radius: 20px;
      margin: 0 auto 30px;
    }}
  </style>
</head>
<body>
  <div class="glow-bg"></div>
  <div class="header-area">
    <div class="badge-pill">{badge_text}</div>
    <h1>{title}</h1>
    <p class="sub">{subtitle}</p>
  </div>
  <div class="phone-container">
    <div class="dynamic-island"></div>
    {screen_inner_html}
  </div>
</body>
</html>"""

# Screenshot 1 Content: Discover AU
s1_inner = """
<div style="color:#FFF; padding: 10px 14px;">
  <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:28px;">
    <div>
      <div style="font-size:16px; color:#FFC837; font-weight:800; text-transform:uppercase;">Selamat Datang di AltVerse</div>
      <div style="font-size:28px; font-weight:900;">Jelajahi Universe</div>
    </div>
    <div style="width:48px; height:48px; border-radius:16px; background:#FF5A3C; border:2px solid #1D1611; display:flex; align-items:center; justify-content:center; font-weight:900; font-size:18px;">AU</div>
  </div>

  <div style="font-size:20px; font-weight:900; margin-bottom:16px;">Trending AU Minggu Ini</div>

  <div style="background:#1A1A28; border:2.5px solid #2F2F44; border-radius:24px; padding:20px; margin-bottom:20px; box-shadow:4px 4px 0px #1D1611;">
    <div style="display:flex; gap:18px;">
      <div style="width:110px; height:150px; background:linear-gradient(135deg, #FF5A3C, #FFC837); border-radius:16px; border:2px solid #1D1611; display:flex; align-items:center; justify-content:center; font-weight:900; font-size:22px; color:#FFF;">AU #1</div>
      <div style="flex:1;">
        <div style="display:inline-block; padding:4px 10px; background:#FF5A3C; font-size:12px; font-weight:800; border-radius:6px; margin-bottom:8px;">MODERN PHONE</div>
        <div style="font-size:22px; font-weight:900; line-height:1.2; margin-bottom:8px;">Parallel Secret: Pesan Tak Dikenal</div>
        <div style="font-size:15px; color:#A2A2BC; margin-bottom:12px;">oleh @aurora_pen • 12 Episode</div>
        <div style="font-size:14px; color:#FFC837; font-weight:700;">★ 4.9 (1.2k ulasan) • 45k Dibaca</div>
      </div>
    </div>
  </div>

  <div style="background:#1A1A28; border:2.5px solid #2F2F44; border-radius:24px; padding:20px; margin-bottom:20px; box-shadow:4px 4px 0px #1D1611;">
    <div style="display:flex; gap:18px;">
      <div style="width:110px; height:150px; background:linear-gradient(135deg, #3B82F6, #10B981); border-radius:16px; border:2px solid #1D1611; display:flex; align-items:center; justify-content:center; font-weight:900; font-size:22px; color:#FFF;">AU #2</div>
      <div style="flex:1;">
        <div style="display:inline-block; padding:4px 10px; background:#10B981; font-size:12px; font-weight:800; border-radius:6px; margin-bottom:8px;">CLASSIC WEBTOON</div>
        <div style="font-size:22px; font-weight:900; line-height:1.2; margin-bottom:8px;">Di Antara Dua Garis Waktu</div>
        <div style="font-size:15px; color:#A2A2BC; margin-bottom:12px;">oleh @dimensi_studio • 24 Episode</div>
        <div style="font-size:14px; color:#FFC837; font-weight:700;">★ 4.8 (890 ulasan) • 32k Dibaca</div>
      </div>
    </div>
  </div>
</div>
"""

# Screenshot 2 Content: Modern Phone AU Simulator
s2_inner = """
<div style="color:#FFF; padding: 10px 14px; display:flex; flex-direction:column; height:100%;">
  <div style="background:#181826; border:2px solid #2C2C40; border-radius:20px; padding:16px 20px; display:flex; align-items:center; gap:14px; margin-bottom:28px;">
    <div style="width:44px; height:44px; border-radius:50%; background:#FF5A3C; display:flex; align-items:center; justify-content:center; font-weight:900; font-size:18px;">R</div>
    <div style="flex:1;">
      <div style="font-size:18px; font-weight:900;">Renata (Universe 02)</div>
      <div style="font-size:13px; color:#10B981;">Online • Sedang Mengetik...</div>
    </div>
    <div style="font-size:20px;">⋮</div>
  </div>

  <div style="display:flex; flex-direction:column; gap:18px;">
    <div style="align-self:flex-start; background:#222234; border:1.5px solid #363650; padding:18px 22px; border-radius:22px 22px 22px 6px; max-width:85%; font-size:18px; line-height:1.4;">
      Halo? Kamu beneran orang dari semesta sebelah yang kirim foto itu?
      <div style="font-size:12px; color:#8E8EA6; margin-top:6px; text-align:right;">14:32</div>
    </div>

    <div style="align-self:flex-end; background:#FF5A3C; color:#FFF; padding:18px 22px; border-radius:22px 22px 6px 22px; max-width:85%; font-size:18px; font-weight:600; line-height:1.4; box-shadow:3px 3px 0px #1D1611;">
      Iya Renata. Jam 3 nanti jangan lewat jalan Diponegoro ya. Percaya sama aku.
      <div style="font-size:12px; color:rgba(255,255,255,0.7); margin-top:6px; text-align:right;">14:33</div>
    </div>

    <div style="align-self:flex-start; background:#222234; border:1.5px solid #363650; padding:18px 22px; border-radius:22px 22px 22px 6px; max-width:85%; font-size:18px; line-height:1.4;">
      Tunggu... kok kamu bisa tau aku mau ke sana?! Siapa kamu sebenarnya?!
      <div style="font-size:12px; color:#8E8EA6; margin-top:6px; text-align:right;">14:34</div>
    </div>
  </div>

  <div style="margin-top:auto; background:#181826; border:2px solid #2C2C40; border-radius:24px; padding:14px 20px; display:flex; justify-content:space-between; align-items:center; margin-bottom:40px;">
    <div style="font-size:16px; color:#7E7E98;">Ketik pilihan tindakanmu...</div>
    <div style="width:40px; height:40px; border-radius:12px; background:#FF5A3C; display:flex; align-items:center; justify-content:center; font-weight:900;">➤</div>
  </div>
</div>
"""

# Screenshot 3 Content: Classic Webtoon & Comic Reader
s3_inner = """
<div style="color:#FFF; padding: 10px 14px;">
  <div style="background:#181826; border-radius:18px; padding:14px 20px; display:flex; justify-content:space-between; align-items:center; margin-bottom:20px;">
    <div style="font-size:16px; font-weight:800;">Episode 4: Pertemuan di Gerbang</div>
    <div style="font-size:14px; color:#FFC837; font-weight:700;">Halaman 12 / 38</div>
  </div>

  <div style="width:100%; height:320px; background:linear-gradient(180deg, #181828, #2A1A28); border:3px solid #1D1611; border-radius:22px; display:flex; align-items:center; justify-content:center; margin-bottom:20px; box-shadow:4px 4px 0px #1D1611;">
    <div style="text-align:center;">
      <div style="font-size:32px; font-weight:900; color:#FFC837; margin-bottom:10px;">PANEL KOMIK HD</div>
      <div style="font-size:16px; color:#C0C0D4;">Scroll vertikal ultra-mulus tanpa lag</div>
    </div>
  </div>

  <div style="width:100%; height:320px; background:linear-gradient(180deg, #2A1A28, #181828); border:3px solid #1D1611; border-radius:22px; display:flex; align-items:center; justify-content:center; margin-bottom:20px; box-shadow:4px 4px 0px #1D1611;">
    <div style="text-align:center;">
      <div style="font-size:24px; font-weight:800; color:#FFF; margin-bottom:10px;">“Kita tidak pernah ditakdirkan kalah.”</div>
      <div style="font-size:15px; color:#FF5A3C; font-weight:700;">Dialog & Visual Effect Webtoon Nyata</div>
    </div>
  </div>
</div>
"""

# Screenshot 4 Content: Gamification & Rewards
s4_inner = """
<div style="color:#FFF; padding: 10px 14px;">
  <div style="background:linear-gradient(135deg, #FF5A3C, #FFC837); border:3px solid #1D1611; border-radius:26px; padding:24px; margin-bottom:24px; box-shadow:4px 4px 0px #1D1611; color:#1D1611;">
    <div style="font-size:14px; font-weight:900; text-transform:uppercase; letter-spacing:0.08em;">Dompet Pembaca AltVerse</div>
    <div style="font-size:42px; font-weight:900; margin:6px 0;">350 Koin AU</div>
    <div style="font-size:14px; font-weight:700;">Level 12 • Universe Voyager (+2,450 XP)</div>
  </div>

  <div style="font-size:20px; font-weight:900; margin-bottom:16px;">Misi Harian & Lencana</div>

  <div style="background:#1A1A28; border:2px solid #2F2F44; border-radius:20px; padding:18px; margin-bottom:16px; display:flex; align-items:center; justify-content:space-between;">
    <div>
      <div style="font-size:18px; font-weight:800;">Baca 3 Episode Hari Ini</div>
      <div style="font-size:14px; color:#A2A2BC;">Progress: 3 / 3 (Selesai!)</div>
    </div>
    <div style="padding:8px 16px; background:#10B981; color:#FFF; font-weight:900; font-size:14px; border-radius:12px; border:2px solid #1D1611;">KLAIM +20 KOIN</div>
  </div>

  <div style="background:#1A1A28; border:2px solid #2F2F44; border-radius:20px; padding:18px; margin-bottom:16px; display:flex; align-items:center; justify-content:space-between;">
    <div>
      <div style="font-size:18px; font-weight:800;">Komentari Cerita Favorit</div>
      <div style="font-size:14px; color:#A2A2BC;">Progress: 1 / 1 (Selesai!)</div>
    </div>
    <div style="padding:8px 16px; background:#10B981; color:#FFF; font-weight:900; font-size:14px; border-radius:12px; border:2px solid #1D1611;">KLAIM +10 XP</div>
  </div>
</div>
"""

# Screenshot 5 Content: AltVerse Author Studio
s5_inner = """
<div style="color:#FFF; padding: 10px 14px;">
  <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:24px;">
    <div>
      <div style="font-size:14px; color:#FFC837; font-weight:800; text-transform:uppercase;">Creator Workspace</div>
      <div style="font-size:26px; font-weight:900;">AltVerse Studio</div>
    </div>
    <div style="padding:8px 16px; background:#FF5A3C; color:#FFF; font-weight:900; font-size:14px; border-radius:12px; border:2px solid #1D1611;">+ BUAT EPISODE</div>
  </div>

  <div style="background:#1A1A28; border:2.5px solid #2F2F44; border-radius:24px; padding:22px; margin-bottom:20px; box-shadow:4px 4px 0px #1D1611;">
    <div style="font-size:14px; color:#10B981; font-weight:800; margin-bottom:6px;">STATUS: TERBIT (PUBLISHED)</div>
    <div style="font-size:22px; font-weight:900; margin-bottom:8px;">Semesta Paralel: Bab 1-12</div>
    <div style="font-size:14px; color:#A2A2BC; margin-bottom:16px;">Format: Modern AU Phone Simulator</div>
    <div style="display:flex; justify-content:space-between; font-size:14px; font-weight:700; border-top:1px solid #2F2F44; pt:12px; padding-top:12px;">
      <span>Total Royalti: Rp 1.450.000</span>
      <span style="color:#FFC837;">Tarik Penghasilan →</span>
    </div>
  </div>

  <div style="background:#181824; border:2px dashed #3D3D56; border-radius:22px; padding:30px; text-align:center;">
    <div style="display:inline-flex; align-items:center; gap:8px; padding:6px 16px; background:#2B2B42; border-radius:12px; margin-bottom:12px; font-weight:800; font-size:13px; color:#FFC837; letter-spacing:0.05em;">SMARTPHONE + CANVAS</div>
    <div style="font-size:20px; font-weight:800; margin-bottom:6px;">Visual Studio Drag & Drop</div>
    <div style="font-size:14px; color:#A2A2BC;">Tulis cerita AU semudah chatting di ponselmu</div>
  </div>
</div>
"""

screenshots = [
    ("screenshot_1_discover.png", "TEMUKAN RIBUAN CERITA AU", "Jelajahi Berbagai Fandom & Realitas Alternatif Favoritmu", "Koleksi Terlengkap", s1_inner),
    ("screenshot_2_modern_chat.png", "MODERN PHONE AU SIMULATOR", "Sensasi Membaca Chat & Layar Smartphone Seperti Asli", "Format Populer", s2_inner),
    ("screenshot_3_classic_comic.png", "WEBTOON & KOMIK KLASIK", "Scroll Vertikal Mulus dengan Panel Gambar Kualitas Tinggi", "Visual Terbaik", s3_inner),
    ("screenshot_4_gamification.png", "MISI HARIAN & HADIAH", "Selesaikan Quest Membaca, Raih Lencana, & Koin", "Seru & Menguntungkan", s4_inner),
    ("screenshot_5_studio.png", "ALTVERSE AUTHOR STUDIO", "Tulis & Publikasikan Cerita AU Karyamu Sendiri", "Dukung Kreator", s5_inner),
]

print("Mulai merender seluruh aset Play Store dengan Playwright...")

with sync_playwright() as p:
    browser = p.chromium.launch()

    # 1. Play Store Icon (512x512)
    icon_page = browser.new_page(viewport={"width": 512, "height": 512})
    icon_page.set_content(icon_html)
    icon_path = os.path.join(OUTPUT_DIR, "playstore_icon_512.png")
    icon_page.screenshot(path=icon_path)
    icon_page.close()
    print(f"Icon 512x512 disimpan: {icon_path}")

    # 2. Feature Graphic (1024x500)
    feat_page = browser.new_page(viewport={"width": 1024, "height": 500})
    feat_page.set_content(feature_html)
    feat_path = os.path.join(OUTPUT_DIR, "feature_graphic_1024x500.png")
    feat_page.screenshot(path=feat_path)
    feat_page.close()
    print(f"Feature Graphic 1024x500 disimpan: {feat_path}")

    # 3. Five Screenshots (1080x1920)
    for fname, title, sub, badge, inner in screenshots:
        s_html = make_screenshot_html(title, sub, badge, inner)
        s_page = browser.new_page(viewport={"width": 1080, "height": 1920})
        s_page.set_content(s_html)
        out_s_path = os.path.join(OUTPUT_DIR, fname)
        s_page.screenshot(path=out_s_path)
        s_page.close()
        print(f"Screenshot disimpan: {fname} (1080x1920)")

    browser.close()

print("\nSELURUH ASET PLAY STORE TELAH SELESAI DIGENERASIKAN!")

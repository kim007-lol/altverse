import os
import shutil
from PIL import Image
from playwright.sync_api import sync_playwright

BASE_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SVG_PATH = os.path.join(BASE_DIR, "web_app", "public", "brand", "mix_2_app.svg")
MASTER_1024 = os.path.join(BASE_DIR, "scripts", "master_1024.png")

print(f"Rendering 1024x1024 master icon from {SVG_PATH}...")

html_wrapper = os.path.join(BASE_DIR, "scripts", "temp_icon_1024.html")
svg_url = "file:///" + SVG_PATH.replace("\\", "/")

html_content = f"""<!DOCTYPE html>
<html>
<head>
  <style>
    * {{ margin: 0; padding: 0; box-sizing: border-box; }}
    body {{ background: transparent; overflow: hidden; width: 1024px; height: 1024px; }}
    img {{ width: 1024px; height: 1024px; display: block; }}
  </style>
</head>
<body>
  <img src="{svg_url}" />
</body>
</html>"""

with open(html_wrapper, "w", encoding="utf-8") as f:
    f.write(html_content)

html_url = "file:///" + html_wrapper.replace("\\", "/")

with sync_playwright() as p:
    browser = p.chromium.launch()
    page = browser.new_page(viewport={"width": 1024, "height": 1024})
    page.goto(html_url)
    page.wait_for_timeout(800)
    page.screenshot(path=MASTER_1024, omit_background=True)
    browser.close()

if os.path.exists(html_wrapper):
    os.remove(html_wrapper)

print(f"Master 1024x1024 saved to {MASTER_1024}")
master_img = Image.open(MASTER_1024)

# 1. Web App Assets
web_public = os.path.join(BASE_DIR, "web_app", "public")
os.makedirs(web_public, exist_ok=True)

# Favicon .ico with 16, 32, 48
favicon_path = os.path.join(web_public, "favicon.ico")
master_img.save(favicon_path, format="ICO", sizes=[(16, 16), (32, 32), (48, 48)])
print(f"Created {favicon_path}")

# Apple touch icon 180x180
apple_touch_path = os.path.join(web_public, "apple-touch-icon.png")
master_img.resize((180, 180), Image.Resampling.LANCZOS).save(apple_touch_path, format="PNG")
print(f"Created {apple_touch_path}")

# Web manifest icons
icon_192_path = os.path.join(web_public, "icon-192.png")
master_img.resize((192, 192), Image.Resampling.LANCZOS).save(icon_192_path, format="PNG")
print(f"Created {icon_192_path}")

icon_512_path = os.path.join(web_public, "icon-512.png")
master_img.resize((512, 512), Image.Resampling.LANCZOS).save(icon_512_path, format="PNG")
print(f"Created {icon_512_path}")

# Also copy svg to public
shutil.copy(SVG_PATH, os.path.join(web_public, "favicon.svg"))

# 2. Android Mipmap Icons
android_res = os.path.join(BASE_DIR, "frontend", "android", "app", "src", "main", "res")
android_densities = {
    "mipmap-mdpi": (48, 48),
    "mipmap-hdpi": (72, 72),
    "mipmap-xhdpi": (96, 96),
    "mipmap-xxhdpi": (144, 144),
    "mipmap-xxxhdpi": (192, 192)
}

for folder, size in android_densities.items():
    dest_dir = os.path.join(android_res, folder)
    os.makedirs(dest_dir, exist_ok=True)
    dest_path = os.path.join(dest_dir, "ic_launcher.png")
    master_img.resize(size, Image.Resampling.LANCZOS).save(dest_path, format="PNG")
    print(f"Created Android icon: {dest_path} ({size[0]}x{size[1]})")

# 3. iOS AppIcon.appiconset
ios_iconset = os.path.join(BASE_DIR, "frontend", "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
os.makedirs(ios_iconset, exist_ok=True)

ios_icons = {
    "Icon-App-1024x1024@1x.png": (1024, 1024),
    "Icon-App-83.5x83.5@2x.png": (167, 167),
    "Icon-App-76x76@2x.png": (152, 152),
    "Icon-App-76x76@1x.png": (76, 76),
    "Icon-App-60x60@3x.png": (180, 180),
    "Icon-App-60x60@2x.png": (120, 120),
    "Icon-App-40x40@3x.png": (120, 120),
    "Icon-App-40x40@2x.png": (80, 80),
    "Icon-App-40x40@1x.png": (40, 40),
    "Icon-App-29x29@3x.png": (87, 87),
    "Icon-App-29x29@2x.png": (58, 58),
    "Icon-App-29x29@1x.png": (29, 29),
    "Icon-App-20x20@3x.png": (60, 60),
    "Icon-App-20x20@2x.png": (40, 40),
    "Icon-App-20x20@1x.png": (20, 20)
}

for filename, size in ios_icons.items():
    dest_path = os.path.join(ios_iconset, filename)
    master_img.resize(size, Image.Resampling.LANCZOS).save(dest_path, format="PNG")
    print(f"Created iOS icon: {dest_path} ({size[0]}x{size[1]})")

# 4. Flutter assets icons
flutter_assets = os.path.join(BASE_DIR, "frontend", "assets", "icons")
os.makedirs(flutter_assets, exist_ok=True)
master_img.resize((512, 512), Image.Resampling.LANCZOS).save(os.path.join(flutter_assets, "app_icon_512.png"), format="PNG")
master_img.resize((192, 192), Image.Resampling.LANCZOS).save(os.path.join(flutter_assets, "app_icon_192.png"), format="PNG")
master_img.save(os.path.join(flutter_assets, "app_icon_1024.png"), format="PNG")
print("Flutter assets icons saved!")

print("\nALL ICONS SUCCESSFULLY DEPLOYED!")


#!/usr/bin/env python3
"""بيطلّع كل مقاسات أيقونة التطبيق من icon.html (أندرويد والأيفون والويب).

محتاج Pillow ومتصفح Chromium أو Chrome:
    CHROME=/path/to/chrome python3 tool/app_icon/generate.py
"""
import json
import os
import pathlib
import subprocess
import tempfile

from PIL import Image, ImageDraw

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent.parent
CHROME = os.environ.get('CHROME', 'google-chrome')


def shot(mode, size):
    with tempfile.TemporaryDirectory() as tmp:
        out = pathlib.Path(tmp, 'icon.png')
        subprocess.run(
            [CHROME, '--headless', '--no-sandbox', '--hide-scrollbars', '--force-device-scale-factor=1',
             '--default-background-color=00000000', f'--window-size={size},{size}',
             f'--screenshot={out}', f'{(HERE / "icon.html").as_uri()}#{mode}'],
            check=True, capture_output=True)
        return Image.open(out).convert('RGBA')


def save(img, path, size):
    path = ROOT / path
    path.parent.mkdir(parents=True, exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(path, optimize=True)


full = shot('full', 1024).convert('RGB')
bg = shot('bg', 1536).convert('RGB')
fg = shot('fg', 1536)

# الأيفون: مربعات من غير شفافية، والنظام بيدوّر الحواف.
ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
for item in json.loads((ROOT / ios / 'Contents.json').read_text())['images']:
    size = float(item['size'].split('x')[0]) * int(item['scale'][0])
    save(full, f'{ios}/{item["filename"]}', round(size))

# الويب. نسخة maskable فيها هامش أكبر عشان القص الدائري ميلمسش الحرف.
save(full, 'web/icons/Icon-192.png', 192)
save(full, 'web/icons/Icon-512.png', 512)
save(full, 'web/icons/apple-touch-icon.png', 180)
save(full, 'web/favicon.png', 32)
layers = Image.alpha_composite(bg.convert('RGBA'), fg).convert('RGB')
save(layers.crop((168, 168, 1368, 1368)), 'web/icons/Icon-maskable-512.png', 512)

# أندرويد 8 وأحدث: طبقتين 108dp. الأقدم: صورة واحدة 48dp بحواف مدوّرة.
mask = Image.new('L', full.size)
ImageDraw.Draw(mask).rounded_rectangle((0, 0, 1023, 1023), 225, fill=255)
legacy = full.copy()
legacy.putalpha(mask)
for name, scale in {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}.items():
    res = f'android/app/src/main/res/mipmap-{name}'
    save(legacy, f'{res}/ic_launcher.png', round(48 * scale))
    save(bg, f'{res}/ic_launcher_background.png', round(108 * scale))
    save(fg, f'{res}/ic_launcher_foreground.png', round(108 * scale))

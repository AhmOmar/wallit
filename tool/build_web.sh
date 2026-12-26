#!/usr/bin/env bash
# بناء نسخة الويب (PWA) في build/web.
#   tool/build_web.sh [مسار الموقع]      مثال: tool/build_web.sh /wallit/
set -euo pipefail
cd "$(dirname "$0")/.."

# ملفات SQLite للويب لازم تكون من نفس إصدار الحزمة، فبتتولد كل بناء ومش محفوظة في المستودع.
dart run sqflite_common_ffi_web:setup --force

# --no-web-resources-cdn: محرك الرسم ييجي من موقعنا مش من CDN جوجل، عشان يشتغل من غير نت.
# WEB_TRIAL: نسخة تجريبية كل المميزات فيها مفتوحة. من غيرها النسخة بتطلع مقفولة.
flutter build web --release --no-web-resources-cdn --base-href "${1:-/}" --dart-define=WEB_TRIAL=true

python3 - <<'PY'
import hashlib, json, pathlib
root = pathlib.Path('build/web')
(root / 'flutter_service_worker.js').unlink(missing_ok=True)
skip = ('.symbols', '.map', '.md', 'LICENSE')
files = []
for f in sorted(p for p in root.rglob('*') if p.is_file()):
    rel = f.relative_to(root).as_posix()
    # NOTICES مش محتاجينه أوفلاين. ومن محرك الرسم بنخزن نسخة سفاري وفايرفوكس (canvaskit) ونسخة كروم (chromium) بس.
    if rel in ('sw.js', 'index.html', 'assets/NOTICES') or rel.startswith('.') or rel.endswith(skip):
        continue
    if rel.startswith('canvaskit/') and rel not in (
        'canvaskit/canvaskit.js', 'canvaskit/canvaskit.wasm',
        'canvaskit/chromium/canvaskit.js', 'canvaskit/chromium/canvaskit.wasm'):
        continue
    files.append(rel)
h = hashlib.sha256()
for rel in ['index.html', *files]:
    h.update(rel.encode())
    h.update((root / rel).read_bytes())
sw = root / 'sw.js'
text = sw.read_text()
assert '__VERSION__' in text and '/*__FILES__*/' in text
sw.write_text(text.replace('__VERSION__', h.hexdigest()[:12])
              .replace('/*__FILES__*/', ', '.join(json.dumps(x) for x in ['./', *files])))
print(f'sw.js: {len(files) + 1} files, {sum((root / f).stat().st_size for f in files) / 1e6:.1f} MB')
PY

"""Gera admin/index.html a partir de index.html.

O site de administração usa o mesmo código do site público, mas define
window.COACHUP_ADMIN = true antes de arrancar. Correr sempre que index.html mudar:

    python3 scripts/build-admin.py
"""
import pathlib, re

root = pathlib.Path(__file__).resolve().parent.parent
html = (root / 'index.html').read_text(encoding='utf-8')
flag = '<script>window.COACHUP_ADMIN = true;</script>'
assert html.count('<script>') >= 1 and flag not in html
html = html.replace('<script>', flag + '<script>', 1)
html = re.sub(r'<title>[^<]*</title>', '<title>CoachUp · Administração</title>', html, count=1)
html = html.replace('<head>', '<head><meta name="robots" content="noindex, nofollow">', 1)
out = root / 'admin' / 'index.html'
out.parent.mkdir(exist_ok=True)
out.write_text(html, encoding='utf-8')
print('admin/index.html gerado,', len(html) // 1024, 'KB')

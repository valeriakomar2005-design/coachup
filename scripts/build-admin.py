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
# o site de administração usa ícones da pasta de cima e um manifesto próprio
html = re.sub(r'<link rel="canonical"[^>]*>', '', html)
html = html.replace('href="icons/apple-touch-icon.png"', 'href="../icons/apple-touch-icon.png"').replace('href="icons/favicon-48.png"', 'href="../icons/favicon-48.png"')
html = html.replace('<meta name="apple-mobile-web-app-title" content="CoachUp">', '<meta name="apple-mobile-web-app-title" content="CoachUp Admin">')
out = root / 'admin' / 'index.html'
import json
man = json.loads((root / 'manifest.webmanifest').read_text(encoding='utf-8'))
man.update(name='CoachUp · Administração', short_name='CoachUp Admin', start_url='./', scope='./',
           icons=[dict(i, src='../' + i['src']) for i in man['icons']])
(root / 'admin').mkdir(exist_ok=True)
(root / 'admin' / 'manifest.webmanifest').write_text(json.dumps(man, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
out.parent.mkdir(exist_ok=True)
out.write_text(html, encoding='utf-8')
print('admin/index.html gerado,', len(html) // 1024, 'KB')

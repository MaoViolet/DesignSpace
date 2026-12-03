"""Build and check DesignSpec's self-contained starter element library."""
import argparse
import base64
from collections import Counter
from html import escape
from io import BytesIO
import json
import math
from pathlib import Path
import sys
from textwrap import dedent
import wave

sys.dont_write_bytecode = True
import components
import materials
import motion

HERE = Path(__file__).resolve().parent
SEED = HERE.parents[1] / 'Sources/DesignLibrary/Seed'
ELEMENTS = SEED / 'library/elements'


def chime():
    data = BytesIO()
    with wave.open(data, 'wb') as wav:
        wav.setparams((1, 1, 8000, 0, 'NONE', 'not compressed'))
        wav.writeframes(bytes(128 + int(52 * math.sin(2 * math.pi * (440 if i < 1000 else 660) * i / 8000)
                                        * math.sin(math.pi * (i % 1000) / 1000)) for i in range(2000)))
    return 'data:audio/wav;base64,' + base64.b64encode(data.getvalue()).decode()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    rows = [row.split('\t') for row in (HERE/'catalog.tsv').read_text().splitlines()]
    names = dict(rows)
    assert len(names) == len(rows) == 78
    assert Counter(slug.split('-')[0] for slug in names) == dict(motion=23,comp=24,icon=9,palette=12,font=10)
    common = (HERE/'preview.css').read_text()
    rendered = {}

    def add(slug, summary, guidance, body, css, js, *, palette=None, source=materials.REPO,
            license='DesignSpec 项目原创，自用示例', notice=None):
        title = names[slug]
        kind = slug.split('-')[0]
        meta = dict(name=title,slug=slug,kind='component' if kind=='comp' else kind,
                    subtitle=summary,isBuiltIn=True,sourceURL=source,license=license)
        if palette:
            meta['palette'] = palette
        folder = ELEMENTS/slug
        assert folder/'meta.json' not in rendered, slug
        rendered[folder/'meta.json'] = json.dumps(meta,ensure_ascii=False,indent=2)+'\n'
        rendered[folder/'ELEMENT.md'] = f'# {title}\n\n{summary}\n\n{guidance}\n\n来源：{source}\n\n许可：{license}\n'
        if notice:
            assert len(notice) > 450
            rendered[folder/'source/LICENSE'] = notice
        if '@AUDIO@' in body:
            body = body.replace('@AUDIO@',chime())
        js = dedent(js).strip()
        action = motion.GALLERY_ACTIONS.get(slug)
        if action:
            js += f"\nif (document.body.dataset.gallery === 'playing') setTimeout(() => {{ {action} }}, 350);"
        script = f"<script>\nconst $ = selector => document.querySelector(selector);\n{js}\n</script>" if js else ''
        rendered[folder/'preview.html'] = f"""<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{escape(title)}</title>
<style>
{common}
{css}
</style></head><body data-gallery="still">
<main class="stack">{body}</main>
{script}
</body></html>
"""
    for module in (motion, components, materials):
        module.demos(add)
    assert all(ELEMENTS/slug/'meta.json' in rendered for slug in names)
    rendered[SEED/'element-order.json'] = json.dumps(list(names),indent=2)+'\n'
    extra = {p for p in ELEMENTS.rglob('*') if p.is_file() and not p.name.startswith('.')} - rendered.keys()
    if extra:
        sys.exit('Unexpected seed files: '+' '.join(str(p) for p in sorted(extra)))
    for path, content in rendered.items():
        if args.check:
            if not path.exists() or path.read_bytes() != content.encode():
                sys.exit(f'Out of date: {path}')
        else:
            path.parent.mkdir(parents=True,exist_ok=True)
            path.write_bytes(content.encode())
    print(f'{len(names)} elements, {len(rendered)} files')


if __name__ == '__main__':
    main()

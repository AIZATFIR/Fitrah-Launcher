#!/usr/bin/env python3
"""Set app-specific web identity on a shared Flutter bundle."""

import json
import re
import sys
from pathlib import Path


def replace_meta(html: str, name: str, content: str) -> str:
    pattern = re.compile(
        rf'(<meta\s+name=["\']{re.escape(name)}["\']\s+content=["\'])'
        r'[^"\']*(["\'])',
        re.IGNORECASE,
    )
    updated, count = pattern.subn(rf'\g<1>{content}\g<2>', html, count=1)
    if count != 1:
        raise ValueError(f'Expected one {name} meta tag in web/index.html')
    return updated


def prepare(variant: str, bundle: Path) -> None:
    metadata_path = Path(__file__).resolve().parents[1] / 'config' / 'web_variants' / f'{variant}.json'
    if not metadata_path.is_file():
        raise ValueError(f'Unknown web variant: {variant}')
    metadata = json.loads(metadata_path.read_text(encoding='utf-8'))

    html_path = bundle / 'index.html'
    html = html_path.read_text(encoding='utf-8')
    title_pattern = re.compile(r'<title>.*?</title>', re.IGNORECASE | re.DOTALL)
    html, count = title_pattern.subn(f'<title>{metadata["title"]}</title>', html, count=1)
    if count != 1:
        raise ValueError('Expected one title element in web/index.html')
    html = replace_meta(html, 'description', metadata['description'])
    html = replace_meta(html, 'apple-mobile-web-app-title', metadata['title'])
    html_path.write_text(html, encoding='utf-8')

    manifest_path = bundle / 'manifest.json'
    manifest = json.loads(manifest_path.read_text(encoding='utf-8'))
    manifest.update(
        {
            'name': metadata['title'],
            'short_name': metadata['short_name'],
            'description': metadata['description'],
            'background_color': metadata['background_color'],
            'theme_color': metadata['theme_color'],
        }
    )
    manifest_path.write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + '\n',
        encoding='utf-8',
    )

    version = {
        key: metadata[key]
        for key in ('app_name', 'version', 'build_number', 'package_name')
    }
    (bundle / 'version.json').write_text(
        json.dumps(version, separators=(',', ':')) + '\n',
        encoding='utf-8',
    )


if __name__ == '__main__':
    if len(sys.argv) != 3:
        raise SystemExit('Usage: prepare_web_variant.py <variant> <bundle-dir>')
    prepare(sys.argv[1], Path(sys.argv[2]))

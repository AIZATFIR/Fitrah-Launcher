import json
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / 'scripts' / 'prepare_web_variant.py'


class FocusClockWebVariantTest(unittest.TestCase):
    def test_focus_clock_bundle_has_its_own_brand_and_release_metadata(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            output = Path(temporary_directory)
            (output / 'index.html').write_text(
                '<html><head><meta name="description" content="old">'
                '<meta name="apple-mobile-web-app-title" content="old">'
                '<title>old</title></head></html>',
                encoding='utf-8',
            )
            (output / 'manifest.json').write_text(
                json.dumps({'name': 'old', 'short_name': 'old'}),
                encoding='utf-8',
            )

            subprocess.run(
                ['python3', str(SCRIPT), 'focus_clock', str(output)],
                check=True,
                cwd=ROOT,
            )

            version = json.loads((output / 'version.json').read_text())
            manifest = json.loads((output / 'manifest.json').read_text())
            html = (output / 'index.html').read_text()
            self.assertEqual(version['app_name'], 'focus_clock')
            self.assertEqual(version['version'], '0.4.31')
            self.assertEqual(version['build_number'], '44')
            self.assertEqual(manifest['name'], 'Focus Clock')
            self.assertEqual(manifest['short_name'], 'Focus Clock')
            self.assertIn('<title>Focus Clock</title>', html)
            self.assertIn('apple-mobile-web-app-title" content="Focus Clock"', html)


if __name__ == '__main__':
    unittest.main()

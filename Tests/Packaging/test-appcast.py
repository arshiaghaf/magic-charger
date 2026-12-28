"""Distribution feed fixture tests; these never access Keychain or notarization."""
from importlib.util import module_from_spec, spec_from_file_location
import base64
from pathlib import Path
import tempfile
import unittest
import xml.etree.ElementTree as ET

mod = spec_from_file_location("appcast", Path(__file__).resolve().parents[2] / "scripts/validate-appcast.py")
validator = module_from_spec(mod)
mod.loader.exec_module(validator)
NS = "http://www.andymatuschak.org/xml-namespaces/sparkle"
URL = "https://github.com/arshiaghaf/magic-charger/releases/download/v0.1.0/Magic-Charger-0.1.0.dmg"

class FeedTests(unittest.TestCase):
    def test_contract(self):
        sig = base64.b64encode(bytes(64)).decode()
        with tempfile.TemporaryDirectory() as work:
            feed, archive = (Path(work) / name for name in ("appcast.xml", "archive"))
            archive.write_bytes(b"app")
            sample = f'<rss xmlns:s="{NS}"><channel><item><s:version>1</s:version><s:shortVersionString>0.1.0</s:shortVersionString><s:minimumSystemVersion>14.0</s:minimumSystemVersion><enclosure url="{URL}" length="3" s:edSignature="{sig}"/></item></channel></rss>'
            feed.write_text(sample)
            self.assertEqual(validator.validate(feed, archive, "0.1.0", "1"), sig)
            for bad in [sample.replace(URL, URL.replace("/download/v0.1.0/", "/latest/download/")),
                        sample.replace('length="3"', 'length="4"'), sample.replace(sig, "bad="),
                        sample.replace(">1<", ">0<"), sample.replace(">14.0<", ">10.14<"),
                        sample.replace("</channel>", "<item/></channel>")]:
                with self.subTest(bad=bad):
                    feed.write_text(bad)
                    with self.assertRaises(ValueError):
                        validator.validate(feed, archive, "0.1.0", "1")

if __name__ == "__main__":
    unittest.main()

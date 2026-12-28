"""Distribution feed fixture tests; these never access Keychain or notarization."""
from importlib.util import module_from_spec, spec_from_file_location
import base64
from pathlib import Path
import tempfile
import unittest

mod = spec_from_file_location("appcast", Path(__file__).resolve().parents[2] / "scripts/validate-appcast.py")
validator = module_from_spec(mod)
mod.loader.exec_module(validator)
NS = "http://www.andymatuschak.org/xml-namespaces/sparkle"
URL = "https://github.com/arshiaghaf/magic-charger/releases/download/v2026.1228.2/Magic-Charger-2026.1228.2.dmg"

class FeedTests(unittest.TestCase):
    def test_contract(self):
        sig = base64.b64encode(bytes(64)).decode()
        with tempfile.TemporaryDirectory() as work:
            feed, archive = (Path(work) / name for name in ("appcast.xml", "archive"))
            archive.write_bytes(b"app")
            sample = f'<rss xmlns:s="{NS}"><channel><s:bundleIdentifier>co.arshia.magiccharger</s:bundleIdentifier><item><s:hardwareRequirements>arm64</s:hardwareRequirements><s:version>1036102</s:version><s:shortVersionString>2026.1228.2</s:shortVersionString><s:minimumSystemVersion>14.0</s:minimumSystemVersion><enclosure url="{URL}" length="3" s:edSignature="{sig}"/></item></channel></rss>'
            feed.write_text(sample)
            self.assertEqual(validator.validate(feed, archive, "2026.1228.2", "1036102"), sig)
            for bad in [sample.replace(URL, URL.replace("/download/v2026.1228.2/", "/latest/download/")),
                        sample.replace('length="3"', 'length="4"'), sample.replace(sig, "bad="),
                        sample.replace("co.arshia.magiccharger", "org.example.other"),
                        sample.replace(">arm64<", ">x86_64<"), sample.replace(">1036102<", ">1036101<"), sample.replace(">14.0<", ">10.14<"),
                        sample.replace("</channel>", "<item/></channel>")]:
                with self.subTest(bad=bad):
                    feed.write_text(bad)
                    with self.assertRaises(ValueError):
                        validator.validate(feed, archive, "2026.1228.2", "1036102")

if __name__ == "__main__":
    unittest.main()

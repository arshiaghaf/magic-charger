"""Keep the version mapping and its chronological ordering stable."""
from datetime import date, timedelta
from importlib.util import spec_from_file_location, module_from_spec
from pathlib import Path
import unittest

spec = spec_from_file_location("release_version", Path(__file__).resolve().parents[2] / "scripts/release-version.py")
module = module_from_spec(spec)
spec.loader.exec_module(module)

class VersionTests(unittest.TestCase):
    def test_examples(self):
        self.assertEqual(module.build_number("2026.101.1"), 1_000_001)
        self.assertEqual(module.build_number("2026.1228.2"), 1_036_102)
        self.assertGreater(module.build_number("2026.101.1"), 130300)

    def test_validity(self):
        for invalid in ("0.1.0", "2026.0101.1", "2026.100.1", "2026.1320.1",
                        "2026.431.2", "2026.229.1", "2026.101.0", "2026.101.01",
                        "2026.101.100", "2025.1231.99", "2026.101.1beta", "2026.101.1\n"):
            with self.subTest(version=invalid), self.assertRaises(ValueError):
                module.build_number(invalid)
        self.assertIsInstance(module.build_number("2028.229.1"), int)
        with self.assertRaises(ValueError):
            module.build_number("2100.229.1")

    def test_contiguous_dates(self):
        start = date(2026, 1, 1)
        preceding = 0
        for i in range(3660):
            day = start + timedelta(days=i)
            prefix = f"{day.year}.{day.month*100 + day.day}"
            first = module.build_number(prefix + ".1")
            last = module.build_number(prefix + ".99")
            self.assertGreater(first, preceding)
            self.assertEqual(last - first, 98)
            preceding = last

if __name__ == "__main__":
    unittest.main()

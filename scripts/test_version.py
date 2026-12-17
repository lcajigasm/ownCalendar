# SPDX-License-Identifier: MPL-2.0
import plistlib
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from scripts.check_version import check


class ReleaseVersionTests(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        (self.root / "Extensions").mkdir()
        self.info = {"CFBundleShortVersionString": "1.2.3", "CFBundleVersion": "42"}
        for path in ("Info.plist", "Extensions/Widgets.plist", "Extensions/Share.plist"):
            (self.root / path).write_bytes(plistlib.dumps(self.info))

        self.project = self.root / "ownCalendar.xcodeproj/project.pbxproj"
        self.project.parent.mkdir()
        self.project.write_text("\n".join(
            f"isa = XCBuildConfiguration; name = {mode}; buildSettings = {{"
            f"PRODUCT_NAME = {name}; MARKETING_VERSION = 1.2.3; CURRENT_PROJECT_VERSION = 42; }};"
            for name in ("OwnCalendarMobile", "OwnCalendarTV") for mode in ("Debug", "Release")))

    def test_device_mismatch(self):
        original = self.project.read_text()
        for target in ("OwnCalendarMobile", "OwnCalendarTV"):
            for key in ("MARKETING_VERSION", "CURRENT_PROJECT_VERSION"):
                with self.subTest(target=target, key=key):
                    self.project.write_text("\n".join(
                        line.replace(key, "MISSING") if target in line and "Release" in line else line
                        for line in original.splitlines()))
                    with self.assertRaisesRegex(ValueError, target + " Release " + key):
                        check(self.root, "")

    def test_preview_and_matching_release(self):
        for ref in ("refs/heads/main", "refs/pull/42/merge", "refs/tags/v1.2.3"):
            check(self.root, ref)

    def test_wrong_release(self):
        with self.assertRaisesRegex(ValueError, "does not match"):
            check(self.root, "refs/tags/v1.2.4")

    def test_extension_mismatch(self):
        for extension, key in (("Share", "CFBundleVersion"), ("Widgets", "CFBundleShortVersionString")):
            path = self.root / "Extensions" / (extension + ".plist")
            path.write_bytes(plistlib.dumps({**self.info, key: "9"}))
            with self.assertRaisesRegex(ValueError, extension + " " + key):
                check(self.root, "refs/heads/main")
            path.write_bytes(plistlib.dumps(self.info))

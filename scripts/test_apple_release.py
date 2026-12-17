# SPDX-License-Identifier: MPL-2.0
import plistlib
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from scripts.apple_release import parse, plan, public_action, verify


class AppleReleaseTests(unittest.TestCase):
    def test_build(self):
        train = {"platform": "MAC_OS", "version": "1.2.3"}
        attrs = {"processingState": "VALID", "version": "42"}
        payload = {
            "data": [{"attributes": attrs, "relationships": {"preReleaseVersion": {"data": {"id": "m"}}}}],
            "included": [{"id": "m", "type": "preReleaseVersions", "attributes": train}],
        }
        self.assertEqual(parse(payload), ("1.2.3", "42"))
        for key, value in (("platform", "IOS"), ("version", "1\ntag=x")):
            with self.subTest(key=key), self.assertRaises(ValueError):
                old = train[key]
                train[key] = value
                try:
                    parse(payload)
                finally:
                    train[key] = old
        attrs["processingState"] = "PROCESSING"
        with self.assertRaises(ValueError):
            parse(payload)

    def test_idempotence_and_conflicts(self):
        apple = ("1.2.3", "42")
        other = ("1.2.3", "43")
        self.assertEqual(plan(apple, apple, None), "publish")
        self.assertEqual(plan(apple, other, apple), "verify")
        with self.assertRaises(ValueError):
            plan(apple, other, None)
        with self.assertRaises(ValueError):
            plan(apple, apple, other)

    def test_newer_github_release(self):
        self.assertEqual(public_action("verify", "0.3.0", "v0.3.1"), "superseded")
        self.assertEqual(public_action("verify", "0.3.1", "v0.3.1"), "verify")
        self.assertEqual(public_action("publish", "0.3.10", "v0.3.9"), "publish")
        for tag in ("v0.3.1", "v0.3.2", "invalid"):
            with self.assertRaises(ValueError):
                public_action("publish", "0.3.1", tag)

    def test_extension_build(self):
        with TemporaryDirectory() as folder:
            root = Path(folder)
            for name in ("", "Widgets", "Share"):
                bundle = root / "Contents/PlugIns" / (name + ".appex") if name else root
                path = bundle / "Contents/Info.plist"
                path.parent.mkdir(parents=True)
                info = dict(CFBundleIdentifier="dev.owncalendar.mac" + ("." + name if name else ""),
                            CFBundleVersion="42", CFBundleShortVersionString="1.2.3")
                path.write_bytes(plistlib.dumps(info))
            verify(root, ("1.2.3", "42"))
            path.write_bytes(plistlib.dumps({**info, "CFBundleVersion": "41"}))
            with self.assertRaisesRegex(ValueError, "Share"):
                verify(root, ("1.2.3", "42"))

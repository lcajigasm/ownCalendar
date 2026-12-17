# SPDX-License-Identifier: MPL-2.0
import datetime
import unittest

from scripts.check_profiles import APP_ID, GROUP, GROUPS, TEAM, check_profile


class Provisioning(unittest.TestCase):
    def setUp(self):
        self.now = datetime.datetime(2026, 1, 1)
        self.bundle = "dev.owncalendar.mac.Widgets"
        self.signed = {TEAM: "TEAM", APP_ID: "PREFIX." + self.bundle, GROUPS: [GROUP],
                       "com.apple.security.app-sandbox": True}
        self.profile = {"TeamIdentifier": ["TEAM"], "ApplicationIdentifierPrefix": ["PREFIX"],
                        "ExpirationDate": self.now + datetime.timedelta(days=1),
                        "DeveloperCertificates": [b"leaf"], "Entitlements": dict(self.signed)}

    def check(self):
        check_profile(self.profile, self.signed, self.bundle, "TEAM", b"leaf", self.now)

    def test_explicit_identifier_with_separate_prefix(self):
        self.check()

    def test_invalid_profiles(self):
        for key, invalid in [("TeamIdentifier", ["OTHER"]), ("ExpirationDate", self.now),
                             ("ApplicationIdentifierPrefix", ["OTHER"]),
                             ("DeveloperCertificates", [b"other"])]:
            with self.subTest(key=key), self.assertRaises(ValueError):
                check_profile({**self.profile, key: invalid}, self.signed,
                              self.bundle, "TEAM", b"leaf", self.now)

    def test_wrong_extension_or_group(self):
        for mapping in (self.signed, self.profile["Entitlements"]):
            for key, invalid in [(APP_ID, "PREFIX.dev.owncalendar.mac.Share"),
                                 (GROUPS, []), (GROUPS, ["other"]), (GROUPS, GROUP)]:
                old = mapping[key]
                mapping[key] = invalid
                with self.subTest(key=key), self.assertRaises(ValueError):
                    self.check()
                mapping[key] = old

    def test_sandbox_missing(self):
        del self.signed["com.apple.security.app-sandbox"]
        with self.assertRaises(ValueError):
            self.check()

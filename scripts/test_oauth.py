# SPDX-License-Identifier: MPL-2.0
import unittest
from scripts.oauth import settings


class DesktopSettings(unittest.TestCase):
    google = dict(OWNCAL_GOOGLE_ID="123-demo.apps.googleusercontent.com",
                  OWNCAL_GOOGLE_DESKTOP_SECRET="example")
    microsoft = dict(OWNCAL_MICROSOFT_ID="11111111-2222-3333-4444-555555555555")

    def test_development(self):
        self.assertEqual(settings({}), {})
        self.assertEqual(len(settings(self.google)), 2)
        self.assertEqual(len(settings(self.microsoft)), 1)

    def test_distribution(self):
        for env in ({}, self.google, self.microsoft):
            with self.assertRaises(ValueError):
                settings(dict(env, OWNCAL_REQUIRE_OAUTH="1"))
        self.assertEqual(len(settings(dict(self.google, **self.microsoft, OWNCAL_REQUIRE_OAUTH="1"))), 3)

    def test_invalid(self):
        for env in (dict(OWNCAL_GOOGLE_ID="invalid", OWNCAL_GOOGLE_DESKTOP_SECRET="example"),
                    dict(OWNCAL_GOOGLE_ID=self.google["OWNCAL_GOOGLE_ID"]),
                    dict(OWNCAL_MICROSOFT_ID="invalid")):
            with self.assertRaises(ValueError):
                settings(env)

import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location('signing', Path(__file__).resolve().parents[1] / 'sign_apk.py')
signing = importlib.util.module_from_spec(spec)
spec.loader.exec_module(signing)


class SigningUpgradeTests(unittest.TestCase):
    old = "package: name='com.lifemanager.app' versionCode='4' versionName='0.0.4'"
    new = "package: name='com.lifemanager.app' versionCode='5' versionName='0.0.5'"
    fingerprint = 'a' * 64
    report = 'Signer #1 certificate SHA-256 digest: ' + fingerprint

    def test_same_identity_with_higher_version_is_accepted(self):
        signing.assert_upgrade_compatible(self.new, self.old, self.report, self.fingerprint)

    def test_same_or_lower_version_is_rejected(self):
        for current in (self.old, self.old.replace("versionCode='4'", "versionCode='3'")):
            with self.assertRaisesRegex(ValueError, 'versionCode'):
                signing.assert_upgrade_compatible(current, self.old, self.report, self.fingerprint)

    def test_different_package_or_certificate_is_rejected(self):
        for old, report in ((self.old.replace('com.lifemanager.app', 'old.package'), self.report),
                            (self.old, self.report.replace('a' * 64, 'b' * 64))):
            with self.assertRaisesRegex(ValueError, 'incompatible'):
                signing.assert_upgrade_compatible(self.new, old, report, self.fingerprint)


if __name__ == '__main__':
    unittest.main()

"""Sign only with the project's pinned identity; never generate a replacement key."""
import argparse
import hashlib
from pathlib import Path
import re
import subprocess
import tempfile


def sign(apk, output, key, password, tools, expected):
    apk, output, key, password, tools = map(Path, (apk, output, key, password, tools))
    if output.exists():
        raise ValueError('Output already exists; choose a fresh output path')
    expected = Path(expected).read_text().strip().lower()
    if not re.fullmatch(r'[0-9a-f]{64}', expected):
        raise ValueError('Invalid pinned certificate fingerprint')
    # Check the private key identity before signing any APK.
    cert = subprocess.check_output(['keytool', '-exportcert', '-keystore', str(key),
        '-storepass:file', str(password), '-alias', 'life_manager'], stderr=subprocess.DEVNULL)
    if hashlib.sha256(cert).hexdigest() != expected:
        raise ValueError('Wrong signing key: refusing an incompatible release')
    metadata = subprocess.check_output([str(tools / 'aapt2'), 'dump', 'badging', str(apk)], text=True)
    if "package: name='com.lifemanager.app'" not in metadata or 'application-debuggable' in metadata:
        raise ValueError('Expected the non-debuggable stable package com.lifemanager.app')
    with tempfile.TemporaryDirectory(prefix='life_manager_sign_') as tmp:
        aligned = Path(tmp) / 'aligned.apk'
        signed = Path(tmp) / 'signed.apk'
        subprocess.run([str(tools / 'zipalign'), '-P', '16', '-f', '4', str(apk), str(aligned)], check=True)
        subprocess.run([str(tools / 'apksigner'), 'sign', '--ks', str(key),
            '--ks-key-alias', 'life_manager', '--ks-pass', 'file:' + str(password),
            '--key-pass', 'file:' + str(password), '--out', str(signed), str(aligned)], check=True)
        report = subprocess.check_output([str(tools / 'apksigner'), 'verify', '--verbose',
            '--print-certs', str(signed)], text=True)
        fingerprints = re.findall(r'Signer #\d+ certificate SHA-256 digest: ([0-9a-f]+)', report)
        if fingerprints != [expected]:
            raise ValueError('APK certificate does not match the project identity')
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_bytes(signed.read_bytes())
        output.with_suffix('.sha256').write_text(hashlib.sha256(output.read_bytes()).hexdigest() + '  ' + output.name + '\n')
        output.with_suffix('.verification.txt').write_text(report)
        print('APK signed and verified:', output)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ['apk', 'output', 'key', 'password', 'tools']:
        parser.add_argument('--' + name, required=True)
    parser.add_argument('--expected', default=str(Path(__file__).resolve().parents[1] / 'docs/signing-certificate.sha256'))
    sign(**vars(parser.parse_args()))

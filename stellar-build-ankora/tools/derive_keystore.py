#!/usr/bin/env python3
"""Ankora — make the same Android signing key every time from one secret phrase.

Why: the APK fingerprint must stay the same (passkeys + assetlinks.json), but
this repo's CI cannot receive a keystore file from us. So the owner keeps ONE
secret phrase in GitHub Secrets (ANKORA_SIGNING_SEED); this script turns it into
an EC P-256 key + a self-signed certificate. Everything is deterministic
(scrypt key, fixed dates and serial, RFC 6979 signature), so the same phrase
always gives the same certificate fingerprint — and the phrase is also the
backup: lose the runner, keep the phrase, get the same key back.

TESTNET key only. Mainnet / Play Store gets its own key.
Usage: ANKORA_SIGNING_SEED=... derive_keystore.py android/app/upload.p12  (also writes android/key.properties)
"""
import datetime, hashlib, os, sys
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.serialization import pkcs12
from cryptography.x509.oid import NameOID

ORDER = 0xFFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551  # P-256 n


def derive(seed: str):
    if len(seed) < 24:
        raise SystemExit("ANKORA_SIGNING_SEED is too short (need 24+ characters)")
    raw = hashlib.scrypt(seed.encode(), salt=b"ankora-testnet-signing-v1", n=2**15, r=8, p=1, dklen=48, maxmem=64 * 2**20)
    d = int.from_bytes(raw[:40], "big") % (ORDER - 1) + 1
    key = ec.derive_private_key(d, ec.SECP256R1())
    password = hashlib.sha256(b"ankora-p12|" + raw).hexdigest()[:32]
    name = x509.Name([
        x509.NameAttribute(NameOID.COMMON_NAME, "Ankora Testnet"),
        x509.NameAttribute(NameOID.ORGANIZATION_NAME, "Infinora Labs"),
        x509.NameAttribute(NameOID.COUNTRY_NAME, "IN"),
    ])
    cert = (
        x509.CertificateBuilder()
        .subject_name(name).issuer_name(name)
        .public_key(key.public_key())
        .serial_number(1)
        .not_valid_before(datetime.datetime(2026, 1, 1, tzinfo=datetime.timezone.utc))
        .not_valid_after(datetime.datetime(2076, 1, 1, tzinfo=datetime.timezone.utc))
        .sign(key, hashes.SHA256(), ecdsa_deterministic=True)
    )
    return key, cert, password


def main():
    out = sys.argv[1]
    key, cert, password = derive(os.environ.get("ANKORA_SIGNING_SEED", ""))
    blob = pkcs12.serialize_key_and_certificates(
        b"ankora", key, cert, None, serialization.BestAvailableEncryption(password.encode()))
    with open(out, "wb") as f:
        f.write(blob)
    props = os.path.join(os.path.dirname(os.path.abspath(out)), "..", "key.properties")
    with open(props, "w") as f:
        f.write(f"storeFile={os.path.basename(out)}\nstorePassword={password}\nkeyAlias=ankora\nkeyPassword={password}\n")
    fp = cert.fingerprint(hashes.SHA256()).hex().upper()
    print("Certificate SHA-256:", ":".join(fp[i:i + 2] for i in range(0, 64, 2)))


if __name__ == "__main__":
    main()

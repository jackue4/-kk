"""只供本机 iPhone 试玩。生成站点证书和带随机口令的二维码，不向系统导入证书。"""
from datetime import datetime, timedelta, timezone
from ipaddress import IPv4Address
import json
from pathlib import Path
import secrets
import sys

OUT = Path(__file__).resolve().parents[3] / "artifacts" / "iphone-lan"
sys.path.insert(0, str(OUT / "lib"))
import qrcode
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.x509.oid import ExtendedKeyUsageOID, NameOID


def issue(ip, now):
    # 临时 CA 仅在内存里签出一张服务器证书，私钥不保留。
    def name(text):
        return x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, text)])

    def base(subject, key):
        return (x509.CertificateBuilder().subject_name(name(subject)).issuer_name(issuer)
                .serial_number(x509.random_serial_number()).public_key(key.public_key())
                .not_valid_before(now - timedelta(days=1)).not_valid_after(now + timedelta(days=60)))

    issuer = name("Academy LAN Playtest")
    ca_key = ec.generate_private_key(ec.SECP256R1())
    ca = (base("Academy LAN Playtest", ca_key)
          .add_extension(x509.BasicConstraints(True, 0), True)
          .add_extension(x509.KeyUsage(False, False, False, False, False, True, True, False, False), True)
          .add_extension(x509.SubjectKeyIdentifier.from_public_key(ca_key.public_key()), False)
          .sign(ca_key, hashes.SHA256()))
    key = ec.generate_private_key(ec.SECP256R1())
    cert = (base(str(ip), key)
            .add_extension(x509.SubjectAlternativeName([x509.IPAddress(ip)]), False)
            .add_extension(x509.BasicConstraints(False, None), True)
            .add_extension(x509.AuthorityKeyIdentifier.from_issuer_public_key(ca_key.public_key()), False)
            .add_extension(x509.ExtendedKeyUsage([ExtendedKeyUsageOID.SERVER_AUTH]), False)
            .add_extension(x509.KeyUsage(True, False, False, False, False, False, False, False, False), True)
            .sign(ca_key, hashes.SHA256()))
    pem = serialization.Encoding.PEM
    (OUT / "server.key").write_bytes(key.private_bytes(pem, serialization.PrivateFormat.PKCS8,
                                                       serialization.NoEncryption()))
    (OUT / "chain.pem").write_bytes(cert.public_bytes(pem) + ca.public_bytes(pem))
    (OUT / "issuer.pem").write_bytes(ca.public_bytes(pem))
    return cert


if __name__ == "__main__":
    ip = IPv4Address(sys.argv[1])
    if not ip.is_private or ip.is_loopback or ip.is_link_local:
        raise SystemExit("仅支持本地局域网 IPv4 地址")
    OUT.mkdir(parents=True, exist_ok=True)
    config = OUT / "access.json"
    settings = json.loads(config.read_text("utf-8")) if config.exists() else {}
    now = datetime.now(timezone.utc)
    cert = None
    if settings.get("host") == str(ip) and (OUT / "chain.pem").exists() and (OUT / "server.key").exists():
        cert = x509.load_pem_x509_certificate((OUT / "chain.pem").read_bytes())
    if not cert or cert.not_valid_after_utc <= now + timedelta(hours=6):
        cert = issue(ip, now)
    token = settings.get("token") or secrets.token_urlsafe(18)
    url = f"https://{ip}:8181/?k={token}"
    config.write_text(json.dumps(dict(host=str(ip), token=token, url=url,
                                      fingerprint=cert.fingerprint(hashes.SHA256()).hex())), "utf-8")
    qr = qrcode.QRCode(box_size=9, border=4, error_correction=qrcode.constants.ERROR_CORRECT_M)
    qr.add_data(url)
    qr.make_image().save(OUT / "iPhone.png")

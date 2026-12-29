"""Pruebas de fiuufirma: python firmas.py [vectores|algoritmos|cadenas|alterados|cambios|trampas|raros|firmar|reales|firmar_reales|mutar|mutar_firma] [--n N] [--exe RUTA]

vectores   La aritmetica por separado (bin/firma_prueba): ejemplos de FIPS 180, RFC 4231 y RFC 6979, y sorteados contra hashlib, los
           enteros de Python y cryptography.
algoritmos PDF firmados aqui mismo con openssl y con cryptography, con cada formato, resumen y clase de clave.
cadenas    Certificados de tres pisos contra raices buenas y malas, caducados, y con condiciones que no se cumplen. Se coteja con openssl.
alterados  Un PDF firmado, con un byte cambiado en cada sitio: ninguno puede salir como integro. Y /ByteRange mal puestos.
cambios    Lo que se anade detras: otra firma, datos de comprobacion, o cosas que cambian lo que se ve.
trampas    Lo anadido detras para enganar: campos que dicen estar firmados y no lo estan, tablas y trailers que cada lector lee a su manera, y
           cambios donde quien certifico el documento no los dejaba. Y lo que se parece y es corriente. Con los dos binarios de comprobaciones.
raros      DER con largos falsos, anidado sin fin y demas, con el binario de comprobaciones.
firmar     La orden firma: PDF escritos de muchas maneras, .p12 de openssl y de cryptography con todos los cifrados y contrasenas, y lo que no
           se firma. Cada firma la miran comprueba y openssl, y el dibujo, el lector (bin/fiuuboom, o el de LECTOR) y PDFium si esta pypdfium2.
reales     PDF firmados de verdad: los que llevan /ByteRange en las carpetas de FIRMADOS (separadas por ;), contra openssl cms -verify.
firmar_reales  Firma PDF de verdad, hasta 200 de las carpetas de REALES, dos veces cada uno.
mutar      PDF firmados con bytes cambiados, con los binarios de comprobaciones. Guarda los que fallan en salida/malos.

mutar_firma    Lo mismo con la orden firma: el PDF, el .p12 o lo de dentro del .p12, con su MAC rehecho.

Sin decir cual, todas menos las de mutar. Los certificados y las claves se generan al momento, en una carpeta temporal que se borra al acabar:
ninguna clave entra en el repositorio. Hace falta openssl (1.1.1 o posterior) y el paquete cryptography.
"""
import argparse
import base64
import datetime
import hashlib
import hmac
import json
import os
import random
import re
import shutil
import subprocess
import sys
import tempfile
import zlib
from concurrent.futures import ThreadPoolExecutor

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec, padding, rsa, utils
from cryptography.hazmat.primitives.serialization import pkcs12, pkcs7
from cryptography.x509.oid import ExtendedKeyUsageOID, NameOID

AQUI = os.path.dirname(os.path.abspath(__file__))
SUF = ".exe" if os.name == "nt" else ""
BIN = os.path.join(AQUI, "bin")
UB = os.path.join(BIN, "fiuufirma_ub" + SUF)
ASAN = os.path.join(BIN, "fiuufirma_asan" + SUF)
PRUEBA = os.path.join(BIN, "firma_prueba" + SUF)
MALOS = os.path.join(AQUI, "salida", "malos")
EXE = UB
TMP = None
PEM = serialization.Encoding.PEM
DER = serialization.Encoding.DER
AHORA = datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0)
DIA = datetime.timedelta(days=1)
fallos = []
hechas = 0


def mira(bien, que, detalle=""):
    global hechas
    hechas += 1
    if not bien:
        fallos.append(que)
        print(f"  MAL {que}: {str(detalle)[:700]}")
    return bien


def fich(nombre, datos=None):
    r = os.path.join(TMP, nombre)
    if datos is not None:
        with open(r, "wb") as f:
            f.write(datos)
    return r


def comprueba(ruta, raices=None, exe=None):
    o = [exe or EXE, "comprueba", ruta] + (["--raices", raices] if raices else [])
    r = subprocess.run(o, capture_output=True, timeout=120)
    try:
        return r.returncode, [json.loads(x) for x in r.stdout.decode("utf-8").splitlines()]
    except ValueError:
        return r.returncode, [{"error": "salida que no es JSON", "salida": r.stdout[-300:], "mal": r.stderr[-300:]}]


def openssl(*o, entrada=None):
    return subprocess.run(["openssl", *o], capture_output=True, input=entrada)


# ------------------------------------------------------------------ vectores
def vectores():
    r = random.Random(20261229)
    casos = []

    def caso(orden, *datos, sale="", si=True):
        t = " ".join([orden] + [(d.hex() or "-") if isinstance(d, bytes) else "%04x" % d for d in datos])
        casos.append((t, (("si " if si else "no ") + sale).strip().lower()))

    h = {1: "sha1", 256: "sha256", 384: "sha384", 512: "sha512"}
    # FIPS 180-4: los ejemplos del NIST
    abc = {1: "a9993e364706816aba3e25717850c26c9cd0d89d",
           256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
           384: "cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed8086072ba1e7cc2358baeca134c825a7",
           512: "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd"
                "454d4423643ce80e2a9ac94fa54ca49f"}
    for c, s in abc.items():
        caso("resumen", c, b"abc", sale=s)
    caso("resumen", 1, b"a" * 1000000, sale="34aa973cd4c4daa4f61eeb2bdbad27316534016f")
    caso("resumen", 256, b"a" * 1000000, sale="cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0")
    # RFC 4231, casos 1, 2 y 6
    caso("hmac", 256, b"\x0b" * 20, b"Hi There", sale="b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7")
    caso("hmac", 256, b"Jefe", b"what do ya want for nothing?", sale="5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843")
    caso("hmac", 256, b"\xaa" * 131, b"Test Using Larger Than Block-Size Key - Hash Key First",
         sale="60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54")
    # RFC 6979, A.2.5 y A.2.6: claves y firmas publicadas
    q256 = bytes.fromhex("0460FED4BA255A9D31C961EB74C6356D68C049B8923B61FA6CE669622E60F29FB6"
                         "7903FE1008B8BC99A41AE9E95628BC64F2F1B20C2D7E9F5177A3C294D4462299")
    q384 = bytes.fromhex("04EC3A4E415B4E19A4568618029F427FA5DA9A8BC4AE92E02E06AAE5286B300C64DEF8F0EA9055866064A254515480BC13"
                         "8015D9B72D7D57244EA8EF9AC0C621896708A59367F9DFB9F54CA84B3F1C9DB1288B231C3AE0D4FE7344FD2533264720")
    for c, q, m, f, a, b in (
            (1, q256, b"sample", "sha256", "EFD48B2AACB6A8FD1140DD9CD45E81D69D2C877B56AAF991C34D0EA84EAF3716",
             "F7CB1C942D657C41D436C7A1B6E29F65F3E900DBB9AFF4064DC4AB2F843ACDA8"),
            (1, q256, b"test", "sha256", "F1ABB023518351CD71D881567B1EA663ED3EFCF6C5132B354F28D3B0B7D38367",
             "019F4113742A2B14BD25926B49C649155F267E60D3814B4C0CC84250E46F0083"),
            (2, q384, b"sample", "sha384", "94EDBB92A5ECB8AAD4736E56C691916B3F88140666CE9FA73D64C4EA95AD133C81A648152E44ACF96E36DD1E80FABE46",
             "99EF4AEB15F178CEA1FE40DB2603138F130E740A19624526203B6351D0A3A94FA329C145786E679E7B82C71A38628AC8")):
        a, b = bytes.fromhex(a), bytes.fromhex(b)
        caso("ecdsa", c, q, hashlib.new(f, m).digest(), a, b)
        caso("ecdsa", c, q, hashlib.new(f, m + b".").digest(), a, b, si=False)
    # sorteados
    for c in h:
        for n in list(range(0, 300, 7)) + [55, 56, 63, 64, 65, 111, 112, 119, 120, 127, 128, 129, 5000]:
            d, k = r.randbytes(n), r.randbytes(n % 150)
            caso("resumen", c, d, sale=hashlib.new(h[c], d).hexdigest())
            caso("hmac", c, k, d, sale=hmac.new(k, d, h[c]).hexdigest())
    for bits in (64, 96, 256, 512, 1024, 2048, 4096):
        n = bits // 8
        for v in range(4):
            m = r.getrandbits(bits) | 1 | (1 << (bits - 1))
            if v == 3:
                m = (1 << bits) - 1
            a, e, b = r.getrandbits(bits) % m, r.getrandbits(bits), r.getrandbits(3 * bits)
            if bits <= 2048:
                caso("eleva", a.to_bytes(n, "big"), e.to_bytes(n, "big"), m.to_bytes(n, "big"), sale=pow(a, e, m).to_bytes(n, "big").hex())
            caso("resto", b.to_bytes(3 * n, "big"), m.to_bytes(n, "big"), sale=(b % m).to_bytes(n, "big").hex())
    caso("eleva", b"\1", b"\1", b"\x10" * 8, si=False)                # modulo par
    orden = [0xFFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551,
             0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFC7634D81F4372DDF581A0DB248B0A77AECEC196ACCC52973]
    for c, cv in ((1, ec.SECP256R1()), (2, ec.SECP384R1())):
        n, l = orden[c - 1], cv.key_size // 8
        de = lambda x: x.to_bytes(l, "big")
        for _ in range(3):
            a = r.randrange(1, n)
            caso("inverso", de(a), de(n), sale=de(pow(a, -1, n)).hex())
        for k in [1, 2, 3, 15, 16, n - 1, n - 2] + [r.randrange(1, n) for _ in range(5)]:
            caso("veces", c, de(k), b"", sale=de(ec.derive_private_key(k, cv).public_key().public_numbers().x).hex())
        campo = {1: 2 ** 256 - 2 ** 224 + 2 ** 192 + 2 ** 96 - 1, 2: 2 ** 384 - 2 ** 128 - 2 ** 96 + 2 ** 32 - 1}[c]
        cb = {1: 0x5AC635D8AA3A93E7B3EBBD55769886BC651D06B0CC53B0F63BCE3C3E27D2604B,
              2: 0xB3312FA7E23EE7E4988E056BE3F82D19181D9C6EFE8141120314088F5013875AC656398D8A2ED19D2A85C8EDD3EC2AEF}[c]
        for x in [0, 1, 2, 3, 4, 5, campo - 1, campo, campo + 1] + [r.randrange(campo) for _ in range(12)]:       # x con punto y sin el
            hay = x < campo and pow(x ** 3 - 3 * x + cb, (campo - 1) // 2, campo) in (0, 1)
            for z in (b"\2", b"\3"):
                caso("veces", c, de(1), z + de(x), sale=de(x).hex() if hay else "", si=hay)
        caso("veces", c, de(n), b"", si=False)
        caso("veces", c, de(0), b"", si=False)
        for _ in range(6):
            k = ec.derive_private_key(r.randrange(1, n), cv)
            p = k.public_key().public_bytes(serialization.Encoding.X962, serialization.PublicFormat.UncompressedPoint)
            for f in (hashes.SHA1(), hashes.SHA256(), hashes.SHA384(), hashes.SHA512()):
                m = r.randbytes(40)
                d = hashlib.new(f.name, m).digest()
                a, b = utils.decode_dss_signature(k.sign(m, ec.ECDSA(f)))
                caso("ecdsa", c, p, d, de(a), de(b))
                caso("ecdsa", c, p, d, de(a), de(n - b))
                for x, y, z in ((d, b, a), (bytes([d[0] ^ 1]) + d[1:], a, b), (d, 0, b), (d, a, 0), (d, a, n), (d, n, b)):
                    caso("ecdsa", c, p, z and x, de(y), de(z), si=False) if z else caso("ecdsa", c, p, x, de(y), de(z), si=False)
                caso("ecdsa", c, p[:-1] + bytes([p[-1] ^ 1]), d, de(a), de(b), si=False)      # fuera de la curva
                caso("ecdsa", c, p, d, b"\1" + de(a), de(b), si=False)
                corto = bytes([2 + (p[-1] & 1)]) + p[1:1 + l]                                # comprimido (SEC 1, 2.3.4), y con la otra y
                caso("ecdsa", c, corto, d, de(a), de(b))
                caso("ecdsa", c, bytes([corto[0] ^ 1]) + corto[1:], d, de(a), de(b), si=False)
                caso("ecdsa", c, bytes([corto[0] + 4]) + p[1:], d, de(a), de(b), si=False)   # el hibrido no se admite
                caso("ecdsa", c, corto + b"\0", d, de(a), de(b), si=False)
    for bits in (1024, 2048, 3072, 4096, 1025, 2047):
        k = rsa.generate_private_key(65537 if bits != 1024 else 3, bits)
        n = k.public_key().public_numbers()
        l = (bits + 7) // 8
        N, E = n.n.to_bytes(l, "big"), n.e.to_bytes(3, "big").lstrip(b"\0")
        for c, f in ((1, hashes.SHA1()), (256, hashes.SHA256()), (384, hashes.SHA384()), (512, hashes.SHA512())):
            m = r.randbytes(33)
            d = hashlib.new(f.name, m).digest()
            s = k.sign(m, padding.PKCS1v15(), f)
            caso("rsa", c, d, N, E, s)
            caso("rsa", c, d, N, E, s[:-1] + bytes([s[-1] ^ 1]), si=False)
            caso("rsa", c, d[:-1] + bytes([d[-1] ^ 1]), N, E, s, si=False)
            caso("rsa", c, d, N, E, b"\0" + s, si=False)
            caso("rsa", c, d, N, E, N, si=False)
            for g, gn in ((f, c), (hashes.SHA256(), 256)):
                for sal in (0, 20, f.digest_size):
                    if l < f.digest_size + sal + 2 + (bits % 8 == 1):
                        continue
                    s = k.sign(m, padding.PSS(padding.MGF1(g), sal), f)
                    caso("pss", c, gn, sal, d, N, E, s)
                    caso("pss", c, gn, sal + 1, d, N, E, s, si=False)
                    caso("pss", c, gn, sal, d, N, E, s[:9] + bytes([s[9] ^ 4]) + s[10:], si=False)
        # una firma v1.5 con basura en lugar de relleno, de las que cuelan con e = 3 si no se mira el bloque entero
        if n.e == 3 and bits == 1024:
            d = hashlib.sha256(b"falsa").digest()
            t = b"\0\1" + b"\xff" * 8 + b"\0" + bytes.fromhex("3031300d060960864801650304020105000420") + d
            x = int.from_bytes(t + b"\0" * (l - len(t)), "big")
            a = 1 << (bits // 3 + 1)
            while a ** 3 > x + (1 << (8 * (l - len(t)))) - 1:
                a -= max(1, (a ** 3 - x) // (3 * a * a) - 1) if a ** 3 > x else 0
            caso("rsa", 256, d, N, E, a.to_bytes(l, "big"), si=False)
    secretos(caso, r, abc)
    for t, s in (("D:20240229120000Z", '"2024-02-29T12:00:00Z" si'), ("D:20230229120000Z", "null no"),
                 ("D:20260101003000+01'00'", '"2025-12-31T23:30:00Z" si'), ("D:20260101003000-05'30", '"2026-01-01T06:00:00Z" si'),
                 ("D:19991231", '"1999-12-31T00:00:00Z" no'), ("2026", '"2026-01-01T00:00:00Z" no'), ("D:20261301", "null no"),
                 ("D:99991231235959Z", '"9999-12-31T23:59:59Z" si'), ("D:00010101000000Z", '"0001-01-01T00:00:00Z" si')):
        casos.append(("fecha " + t.encode().hex(), s.lower()))
    p = subprocess.run([PRUEBA], input="\n".join(t for t, _ in casos) + "\n", capture_output=True, text=True, timeout=600)
    sale = [x.strip().lower() for x in p.stdout.splitlines()]
    mira(p.returncode == 0 and len(sale) == len(casos), "vectores: acaba", (p.returncode, len(sale), len(casos), p.stderr[-300:]))
    for (t, esp), s in zip(casos, sale):
        mira(s == esp, "vector " + t[:50], (s[:90], esp[:90]))


def kdf12(f, clase, pw, sal, vueltas, n):
    """La derivacion de RFC 7292, apendice B.2, escrita aparte con enteros de Python."""
    v = hashlib.new(f).block_size
    llena = lambda x: (x * (v * ((len(x) + v - 1) // v)))[:v * ((len(x) + v - 1) // v)] if x else b""
    i, s = llena(sal) + llena(pw), b""
    while len(s) < n:
        a = bytes([clase]) * v + i
        for _ in range(vueltas):
            a = hashlib.new(f, a).digest()
        s += a
        b = int.from_bytes(llena(a)[:v], "big") + 1
        i = b"".join(((int.from_bytes(i[j:j + v], "big") + b) % (1 << 8 * v)).to_bytes(v, "big") for j in range(0, len(i), v))
    return s[:n]


def secretos(caso, r, abc):
    """Lo que hace falta para abrir un .p12 y para firmar con su clave."""
    from cryptography.hazmat.decrepit.ciphers.algorithms import TripleDES
    from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
    h = {1: "sha1", 256: "sha256", 384: "sha384", 512: "sha512"}
    for c in h:
        for pw, sal, vueltas, n in ((b"password", b"salt", 1, 20), (b"", b"s", 3, 100), (r.randbytes(200), r.randbytes(70), 50, 65), (b"x", b"", 2, 32)):
            caso("pbkdf2", c, pw, sal, vueltas, n, sale=hashlib.pbkdf2_hmac(h[c], pw, sal, vueltas, n).hex())
            for clase in (1, 2, 3):
                caso("kdf12", c, clase, pw, sal, vueltas, n, sale=kdf12(h[c], clase, pw, sal, vueltas, n).hex())
    caso("kdf12", 1, 1, b"x" * 5000, b"s", 1, 20, si=False)
    for n in (8, 16, 64, 1000):
        for largo in (16, 24):
            k, iv, d = r.randbytes(largo), r.randbytes(8), r.randbytes(n)
            x = Cipher(TripleDES((k + k[:8])[:24]), modes.CBC(iv)).encryptor()
            caso("des3", k, iv, x.update(d), sale=d.hex())
        for largo, nombre in ((5, "rc2-40-cbc"), (8, "rc2-64-cbc"), (16, "rc2-cbc")):
            k, iv = r.randbytes(largo), r.randbytes(8)
            z = openssl("enc", "-e", "-" + nombre, "-K", k.hex(), "-iv", iv.hex(), "-nopad", entrada=d)
            if z.returncode == 0:                                      # OpenSSL 3 lo lleva aparte
                caso("rc2", k, iv, z.stdout, sale=d.hex())
        for largo in (16, 24, 32):
            k, iv, d = r.randbytes(largo), r.randbytes(16), r.randbytes(16 * n // 8)
            x = Cipher(algorithms.AES(k), modes.CBC(iv)).encryptor()
            caso("aes", k, iv, x.update(d), sale=d.hex())
    # RFC 6979, A.2.5 y A.2.6: con el numero de un solo uso calculado, la firma es siempre la misma
    for c, k, m, f, s in (
            (1, "C9AFA9D845BA75166B5C215767B1D6934E50C3DB36E89B127B8A622B120F6721", b"sample", "sha256",
             "EFD48B2AACB6A8FD1140DD9CD45E81D69D2C877B56AAF991C34D0EA84EAF3716F7CB1C942D657C41D436C7A1B6E29F65F3E900DBB9AFF4064DC4AB2F843ACDA8"),
            (1, "C9AFA9D845BA75166B5C215767B1D6934E50C3DB36E89B127B8A622B120F6721", b"test", "sha256",
             "F1ABB023518351CD71D881567B1EA663ED3EFCF6C5132B354F28D3B0B7D38367019F4113742A2B14BD25926B49C649155F267E60D3814B4C0CC84250E46F0083"),
            (2, "6B9D3DAD2E1B8C1C05B19875B6659F4DE23C3B667BF297BA9AA47740787137D896D5724E4C70A825F872C9EA60D2EDF5", b"sample", "sha384",
             "94EDBB92A5ECB8AAD4736E56C691916B3F88140666CE9FA73D64C4EA95AD133C81A648152E44ACF96E36DD1E80FABE46"
             "99EF4AEB15F178CEA1FE40DB2603138F130E740A19624526203B6351D0A3A94FA329C145786E679E7B82C71A38628AC8")):
        caso("firmaec", c, bytes.fromhex(k), hashlib.new(f, m).digest(), sale=s.lower())
    for c, cv, h1 in ((1, ec.SECP256R1(), 32), (2, ec.SECP384R1(), 48)):
        l = cv.key_size // 8
        n = {1: 0xFFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551,
             2: 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFC7634D81F4372DDF581A0DB248B0A77AECEC196ACCC52973}[c]
        for k in [1, 2, n - 1] + [r.randrange(1, n) for _ in range(6)]:
            p = ec.derive_private_key(k, cv)
            caso("puntoec", c, k.to_bytes(l, "big"), sale=p.public_key().public_bytes(
                serialization.Encoding.X962, serialization.PublicFormat.UncompressedPoint).hex())
            for d in (r.randbytes(h1), b"\xff" * h1, b"\0" * h1):
                try:
                    s = p.sign(d, ec.ECDSA(utils.Prehashed(hashes.SHA256() if c == 1 else hashes.SHA384()), deterministic_signing=True))
                    a, b = utils.decode_dss_signature(s)
                    caso("firmaec", c, k.to_bytes(l, "big"), d, sale=(a.to_bytes(l, "big") + b.to_bytes(l, "big")).hex())
                except Exception as e:                               # la libreria de debajo no sabe
                    print("  sin firmas deterministas para cotejar:", e)
        for k in (0, n, n + 1):
            caso("puntoec", c, k.to_bytes(l, "big"), si=False)
        caso("puntoec", c, b"\1" + (5).to_bytes(l, "big"), si=False)
    de = lambda x: x.to_bytes((x.bit_length() + 7) // 8, "big")
    for bits in (1024, 2047, 2048, 3072, 4096, 2048, 2048):
        k = rsa.generate_private_key(65537, bits).private_numbers()
        n, e = k.public_numbers.n, k.public_numbers.e
        todo = [de(x) for x in (n, e, k.d, k.p, k.q, k.dmp1, k.dmq1, k.iqmp)]
        for m in (r.getrandbits(bits) % n, 0, 1, n - 1, k.p, k.q * 3 % n):
            z = m.to_bytes(len(todo[0]), "big")
            caso("firmarsa", *todo, z, sale=pow(m, k.d, n).to_bytes(len(todo[0]), "big").hex())
        # p menor que q, con su qinv
        caso("firmarsa", todo[0], todo[1], todo[2], todo[4], todo[3], todo[6], todo[5], de(pow(k.q, -1, k.p) and pow(k.p, -1, k.q)), z,
             sale=pow(m, k.d, n).to_bytes(len(todo[0]), "big").hex())
        for i in (0, 3, 4, 5, 6, 7):                                  # una clave con una averia no da ninguna firma: descubriria los primos
            mal = list(todo)
            mal[i] = mal[i][:-1] + bytes([mal[i][-1] ^ 2])
            caso("firmarsa", *mal, (n // 3).to_bytes(len(todo[0]), "big"), si=False)


# ------------------------------------------------------------------ certificados de prueba
class Cert:
    pass


CLAVES = {}


def clave(clase):
    """Una clave nueva de esa clase; las RSA grandes, que tardan, se reparten entre los que no se confunden por ello."""
    if clase.startswith("rsa"):
        return rsa.generate_private_key(65537, int(clase[3:]))
    return ec.generate_private_key({"p256": ec.SECP256R1(), "p384": ec.SECP384R1(), "p521": ec.SECP521R1()}[clase])


def certifica(cn, de=None, clase="rsa2048", ca=None, tope=None, uso=None, desde=None, hasta=None, resumen=None, pss=False, mas=(), ids=True,
              basica=True, eku=()):
    """Un certificado y su clave; de es quien lo firma (si no, el mismo). uso: letras f (firmar), n (no repudio), c (certificados)."""
    c = Cert()
    c.clave = clave(clase)
    c.de = de
    c.nombre = x509.Name([x509.NameAttribute(NameOID.COUNTRY_NAME, "ES"), x509.NameAttribute(NameOID.ORGANIZATION_NAME, "Prueba, S.A."),
                          x509.NameAttribute(NameOID.COMMON_NAME, cn)])
    b = (x509.CertificateBuilder().subject_name(c.nombre).issuer_name(de.nombre if de else c.nombre).public_key(c.clave.public_key())
         .serial_number(x509.random_serial_number()).not_valid_before(desde or AHORA - 30 * DIA).not_valid_after(hasta or AHORA + 300 * DIA))
    ca = (de is None) if ca is None else ca
    if basica:
        b = b.add_extension(x509.BasicConstraints(ca, tope if ca else None), True)
    uso = ("c" if ca else "fn") if uso is None else uso
    if uso:
        b = b.add_extension(x509.KeyUsage("f" in uso, "n" in uso, uso == "k", False, False, "c" in uso, "c" in uso, False, False), True)
    if ids:
        b = b.add_extension(x509.SubjectKeyIdentifier.from_public_key(c.clave.public_key()), False)
        b = b.add_extension(x509.AuthorityKeyIdentifier.from_issuer_public_key((de or c).clave.public_key()), False)
    if eku:
        b = b.add_extension(x509.ExtendedKeyUsage(list(eku)), ExtendedKeyUsageOID.TIME_STAMPING in eku)
    for e, critica in mas:
        b = b.add_extension(e, critica)
    k = (de or c).clave
    r = resumen or hashes.SHA256()
    relleno = padding.PSS(padding.MGF1(r), r.digest_size) if pss else None
    c.cert = b.sign(k, r, **({"rsa_padding": relleno} if pss else {}))
    c.der = c.cert.public_bytes(DER)
    c.pem = c.cert.public_bytes(PEM)
    c.id = len(CLAVES)
    CLAVES[c.id] = c
    c.fcert = fich(f"c{c.id}.pem", c.pem)
    c.fclave = fich(f"k{c.id}.pem", c.clave.private_bytes(PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption()))
    return c


def comprime(c, de=None, forma="corto"):
    """El certificado c, con el punto de su clave comprimido (o hibrido, o fuera de la curva) y vuelto a firmar por de."""
    tbs = list(trozos(next(trozos(c.der))[1]))[0]
    x = list(trozos(tbs[1]))
    al, bits = list(trozos(x[6][1]))
    p = bits[1][1:]
    n = len(p) // 2
    p = {"corto": bytes([2 + (p[-1] & 1)]) + p[1:1 + n], "hibrido": bytes([6 + (p[-1] & 1)]) + p[1:], "fuera": p[:-1] + bytes([p[-1] ^ 1])}[forma]
    t = tlv(0x30, *[z[2] for z in x[:6]], tlv(0x30, al[2], tlv(3, b"\0" + p)), *[z[2] for z in x[7:]])
    k = (de or c).clave
    h = c.cert.signature_hash_algorithm
    f = k.sign(t, padding.PKCS1v15(), h) if isinstance(k, rsa.RSAPrivateKey) else k.sign(t, ec.ECDSA(h))
    r = Cert()
    r.__dict__.update(c.__dict__)
    r.der = tlv(0x30, t, x[2][2], tlv(3, b"\0" + f))
    r.pem = b"-----BEGIN CERTIFICATE-----\n" + base64.encodebytes(r.der) + b"-----END CERTIFICATE-----\n"
    r.id = f"{c.id}{forma}"
    r.fcert = fich(f"c{r.id}.pem", r.pem)
    return r


def junta(*cs):
    return fich("j%s.pem" % "_".join(str(c.id) for c in cs), b"".join(c.pem for c in cs))


# ------------------------------------------------------------------ quien firma: datos -> CMS
def con_openssl(c, cadena=(), resumen="sha256", extra=(), dentro=False):
    def f(datos):
        o = ["cms", "-sign", "-binary", "-md", resumen, "-signer", c.fcert, "-inkey", c.fclave, "-outform", "DER", "-nosmimecap", "-in",
             fich(f"datos{c.id}.bin", datos), *extra]
        if cadena:
            o += ["-certfile", junta(*cadena)]
        o += ["-nodetach"] if dentro else []
        r = openssl(*o)
        if r.returncode:
            raise RuntimeError(r.stderr.decode("latin1"))
        return r.stdout
    return f


def con_cryptography(c, cadena=(), resumen=None, pss=False, atributos=True):
    def f(datos):
        b = pkcs7.PKCS7SignatureBuilder().set_data(datos).add_signer(
            c.cert, c.clave, resumen or hashes.SHA256(), **({"rsa_padding": padding.PSS(padding.MGF1(resumen or hashes.SHA256()),
                                                             padding.PSS.DIGEST_LENGTH)} if pss else {}))
        for x in cadena:
            b = b.add_certificate(x.cert)
        o = [pkcs7.PKCS7Options.DetachedSignature, pkcs7.PKCS7Options.Binary]
        return b.sign(DER, o + ([] if atributos else [pkcs7.PKCS7Options.NoAttributes]))
    return f


def tlv(t, *c):
    c = b"".join(c)
    n = len(c)
    return bytes([t]) + (bytes([n]) if n < 128 else bytes([128 + (n.bit_length() + 7) // 8]) + n.to_bytes((n.bit_length() + 7) // 8, "big")) + c


def trozos(b):
    """Los elementos DER que hay seguidos en b: (etiqueta, contenido, entero)."""
    i = 0
    while i < len(b):
        n, j = b[i + 1], i + 2
        if n > 127:
            j += n - 128
            n = int.from_bytes(b[i + 2:j], "big")
        yield b[i], b[j:j + n], b[i:j + n]
        i = j + n


def en_ber(cms, hondo=0):
    """El mismo CMS, con largos sin definir en todo lo que va por fuera de los certificados, los algoritmos y los datos del firmante."""
    s = b""
    for t, c, todo in trozos(cms):
        if t in (0x30, 0xA0) and hondo < 3 or hondo == 3 and t in (0xA0, 0x31) and c[:2] != b"\x30\x0b":
            s += bytes([t, 0x80]) + (en_ber(c, hondo + 1) if hondo < 3 else c) + b"\0\0"
        else:
            s += todo
    return s


def oid(texto):
    return tlv(6, bytes.fromhex(texto))


OID_RESUMEN = {"sha1": "2b0e03021a", "sha256": "608648016503040201", "sha384": "608648016503040202", "sha512": "608648016503040203"}


def con_cades(c, cadena=(), resumen="sha256", pss=False, de=None, atributos=None):
    """El CMS de PAdES montado aqui: contentType, messageDigest y signing-certificate-v2 (con el certificado de, si no es el suyo).
    atributos cambia la lista antes de firmarla."""
    def f(datos):
        h = getattr(hashes, resumen.upper())()
        al = tlv(0x30, oid(OID_RESUMEN[resumen]))
        at = [tlv(0x30, oid("2a864886f70d010903"), tlv(0x31, oid("2a864886f70d010701"))),
              tlv(0x30, oid("2a864886f70d010904"), tlv(0x31, tlv(4, hashlib.new(resumen, datos).digest()))),
              tlv(0x30, oid("2a864886f70d010910022f"), tlv(0x31, tlv(0x30, tlv(0x30, tlv(0x30, tlv(4, hashlib.sha256((de or c).der).digest()))))))]
        at = b"".join(sorted(atributos(at) if atributos else at))
        if isinstance(c.clave, rsa.RSAPrivateKey):
            s = c.clave.sign(tlv(0x31, at), padding.PSS(padding.MGF1(h), h.digest_size) if pss else padding.PKCS1v15(), h)
            fa = tlv(0x30, oid("2a864886f70d010101"), b"\5\0")
            if pss:
                fa = tlv(0x30, oid("2a864886f70d01010a"), tlv(0x30, tlv(0xA0, al), tlv(0xA1, tlv(0x30, oid("2a864886f70d010108"), al)),
                                                              tlv(0xA2, tlv(2, bytes([h.digest_size])))))
        else:
            s = c.clave.sign(tlv(0x31, at), ec.ECDSA(h))
            fa = tlv(0x30, oid({"sha1": "2a8648ce3d0401", "sha256": "2a8648ce3d040302", "sha384": "2a8648ce3d040303", "sha512": "2a8648ce3d040304"}[resumen]))
        serie = c.cert.serial_number
        si = tlv(0x30, b"\2\1\1", tlv(0x30, c.cert.issuer.public_bytes(), tlv(2, serie.to_bytes(serie.bit_length() // 8 + 1, "big"))), al,
                 tlv(0xA0, at), fa, tlv(4, s))
        return tlv(0x30, oid("2a864886f70d010702"), tlv(0xA0, tlv(0x30, b"\2\1\1", tlv(0x31, al), tlv(0x30, oid("2a864886f70d010701")),
                   tlv(0xA0, c.der, *[x.der for x in cadena]), tlv(0x31, si))))
    return f


# ------------------------------------------------------------------ PDF
CONTENIDO = b"BT /F1 24 Tf 40 100 Td (Pagare mil euros) Tj ET"


def monta(objetos, anterior=b"", previo=None, flujo=False, raiz=b"1 0 R", mas=b"", comprimidos=()):
    """Escribe objetos ({num: bytes}) detras de anterior, con su tabla (o su stream de referencias) y su trailer."""
    s = bytearray(anterior or b"%PDF-1.7\n%\xe2\xe3\xcf\xd3\n")
    pos = {}
    for n, o in objetos.items():
        pos[n] = len(s)
        s += b"%d 0 obj\n" % n + o + b"\nendobj\n"
    tope = max(list(objetos) + list(comprimidos) + [monta.tope if anterior else 0])
    if flujo:
        entradas = {n: (1, p, 0) for n, p in pos.items()}
        if comprimidos:
            tope += 1
            cab, cuerpo = b"", b""
            for i, (n, o) in enumerate(comprimidos.items()):
                cab += b"%d %d " % (n, len(cuerpo))
                cuerpo += o + b" "
                entradas[n] = (2, tope, i)
            z = zlib.compress(cab + cuerpo)
            entradas[tope] = (1, len(s), 0)
            s += b"%d 0 obj\n<</Type/ObjStm/N %d/First %d/Filter/FlateDecode/Length %d>>stream\n" % (tope, len(comprimidos), len(cab), len(z))
            s += z + b"\nendstream\nendobj\n"
        tope += 1
        x = len(s)
        entradas[tope] = (1, x, 0)
        if not anterior:
            entradas[0] = (0, 0, 255)
        ns = sorted(entradas)
        z = zlib.compress(b"".join(bytes([entradas[n][0]]) + entradas[n][1].to_bytes(4, "big") + bytes([entradas[n][2]]) for n in ns))
        s += (b"%d 0 obj\n<</Type/XRef/Size %d/Root %s/W[1 4 1]/Index[%s]%s%s/Filter/FlateDecode/Length %d>>stream\n" % (
            tope, tope + 1, raiz, b" ".join(b"%d 1" % n for n in ns), b"/Prev %d" % previo if previo is not None else b"", mas, len(z)))
        s += z + b"\nendstream\nendobj\n"
    else:
        x = len(s)
        s += b"xref\n"
        if not anterior:
            s += b"0 1\n0000000000 65535 f \n"
        for n in sorted(pos):
            s += b"%d 1\n%010d 00000 n \n" % (n, pos[n])
        s += b"trailer\n<</Size %d/Root %s%s%s>>\n" % (tope + 1, raiz, b"/Prev %d" % previo if previo is not None else b"", mas)
    s += b"startxref\n%d\n%%%%EOF\n" % x
    monta.tope = tope
    return bytes(s)


monta.tope = 0


def base(flujo=False, campo_vacio=False, form=False, dss=False):
    """Un PDF de una pagina. Los numeros de los objetos que pueden cambiar: 1 catalogo, 3 pagina, 4 contenido, 6 formulario."""
    cat = b"<</Type/Catalog/Pages 2 0 R" + (b"/AcroForm 6 0 R" if form else b"") + (b"/DSS 9 0 R" if dss else b"") + b"/Metadata 11 0 R>>"
    o = {1: cat, 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>",
         3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 200]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>%s>>" % (b"/Annots[7 0 R 8 0 R]" if form else b""),
         4: b"<</Length %d>>stream\n%s\nendstream" % (len(CONTENIDO), CONTENIDO), 5: b"<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>",
         10: b"<</Title(Prueba)/ModDate(D:20260101000000Z)>>",
         11: b"<</Type/Metadata/Subtype/XML/Length 5>>stream\n<x/> \nendstream"}
    if form:
        o[6] = b"<</Fields[7 0 R 8 0 R]>>"
        o[7] = b"<</FT/Tx/T(nombre)/V(Ana)/Type/Annot/Subtype/Widget/Rect[10 10 90 30]/P 3 0 R>>"
        o[8] = b"<</FT/Sig/T(hueco)/Type/Annot/Subtype/Widget/Rect[100 10 200 40]/P 3 0 R>>"
    if dss:
        o[9] = b"<</Certs[]>>"
    if flujo:
        com = {k: o.pop(k) for k in (1, 2, 5)}
        return monta(o, flujo=True, comprimidos=com, mas=b"/Info 10 0 R")
    return monta(o, mas=b"/Info 10 0 R")


CATALOGO = b"<</Type/Catalog/Pages 2 0 R/AcroForm 6 0 R/Metadata 11 0 R>>"      # el de base(form=True), y el que deja firma()


def ultimo(pdf):
    return int(re.findall(rb"startxref\s+(\d+)", pdf)[-1])


HUECO = 12000


def firma(pdf, cms, sub=b"adbe.pkcs7.detached", m=None, flujo=False, visible=False, en_hueco=False, form=False, extra=b"", hueco=HUECO,
          rango=None, contenido=None, campo=b"Firma", corchetes=False, trailer=b"/Info 10 0 R"):
    """Anade una firma con una actualizacion. cms: datos -> CMS. Con rango, una funcion que estropea el /ByteRange bueno."""
    ini = max(monta.tope, max(int(x) for x in re.findall(rb"(\d+) 0 obj", pdf))) + 1
    m = m or AHORA.strftime("D:%Y%m%d%H%M%SZ").encode()
    fir = b"<</Type/Sig/Filter/Adobe.PPKLite/SubFilter/%s/M(%s)%s/ByteRange %s/Contents <%s>>>" % (sub, m, extra, b"[" + b" " * 60 + b"]", b"0" * hueco)
    cs = [int(x) for x in re.findall(rb"/Fields\[(.*?)\]", pdf)[-1].replace(b" 0 R", b" ").split()] if b"/Fields[" in pdf else []
    an = b"" if not visible else b"/AP<</N %d 0 R>>" % (ini + 2)
    o = {ini: fir}
    hay = b"/AcroForm" in pdf
    if en_hueco:
        o[8] = b"<</FT/Sig/T(hueco)/Type/Annot/Subtype/Widget/Rect[100 10 200 40]/P 3 0 R/V %d 0 R%s>>" % (ini, an)
    else:
        o[ini + 1] = b"<</FT/Sig/T(%s%d)/Type/Annot/Subtype/Widget/Rect[%s]/P 3 0 R/V %d 0 R/F 132%s>>" % (
            campo, ini, b"20 20 120 60" if visible else b"0 0 0 0", ini, an)
        pag = re.findall(rb"\n3 0 obj\n(.*?)\nendobj", pdf, re.S)[-1]
        if b"/Annots[" in pag:
            pag = re.sub(rb"/Annots\[(.*?)\]", lambda x: b"/Annots[%s %d 0 R]" % (x[1], ini + 1), pag)
        else:
            pag = pag[:-2] + b"/Annots[%d 0 R]>>" % (ini + 1)
        o[3] = pag
        cs.append(ini + 1)
    o[6] = b"<</Fields[%s]/SigFlags 3>>" % b" ".join(b"%d 0 R" % x for x in cs)
    if not hay:
        o[1] = CATALOGO
    if visible:
        ap = b"0 0 100 40 re S"
        o[ini + 2] = b"<</Type/XObject/Subtype/Form/BBox[0 0 100 40]/Length %d>>stream\n%s\nendstream" % (len(ap), ap)
    s = bytearray(monta(o, pdf, ultimo(pdf), flujo, mas=trailer))
    a = s.index(b"/Contents <" + b"0" * 64, len(pdf)) + 10
    b = a + hueco + 2
    r = [0, a, b, len(s) - b]
    if corchetes:
        r = [0, a + 1, b - 1, len(s) - b + 1]
    if rango:
        r = rango(r)
    x = s.index(b"/ByteRange [", len(pdf)) + 12
    t = b" ".join(b"%d" % v for v in r).ljust(60)
    s[x:x + 60] = t
    datos = bytes(s[r[0]:r[0] + r[1]] + s[r[2]:r[2] + r[3]]) if len(r) == 4 else b""
    c = cms(datos) if contenido is None else contenido
    assert 2 * len(c) <= hueco, len(c)
    s[a + 1:a + 1 + 2 * len(c)] = c.hex().encode()
    return bytes(s)


# ------------------------------------------------------------------ algoritmos
def gente():
    """La raiz, el intermedio y los firmantes de casi todas las pruebas."""
    if not hasattr(gente, "x"):
        raiz = certifica("Raiz de prueba", desde=AHORA - 400 * DIA)
        medio = certifica("Intermedio de prueba", raiz, ca=True, tope=0, desde=AHORA - 400 * DIA)
        gente.x = {"raiz": raiz, "medio": medio}
        for k in ("rsa2048", "rsa3072", "rsa4096", "p256", "p384"):
            gente.x[k] = certifica("Firmante " + k, medio, clase=k)
    return gente.x


def algoritmos():
    g = gente()
    raiz, medio = g["raiz"], g["medio"]
    pdfs = {False: base(), True: base(True)}
    casos = []
    for k in ("rsa2048", "rsa3072", "rsa4096", "p256", "p384"):
        for r in ("sha1", "sha256", "sha384", "sha512"):
            casos.append((f"openssl {k} {r}", con_openssl(g[k], [medio], r), b"adbe.pkcs7.detached", k, r))
            casos.append((f"cades {k} {r}", con_cades(g[k], [medio], r), b"ETSI.CAdES.detached", k, r))
            if k.startswith("rsa"):
                casos.append((f"cades pss {k} {r}", con_cades(g[k], [medio], r, True), b"ETSI.CAdES.detached", k + "pss", r))
            if k.startswith("rsa"):
                for sal in ("digest", "max", "0"):
                    casos.append((f"openssl pss {k} {r} {sal}", con_openssl(g[k], [medio], r, extra=(
                        "-keyopt", "rsa_padding_mode:pss", "-keyopt", f"rsa_pss_saltlen:{ {'digest': '-1', 'max': '-2', '0': '0'}[sal]}")),
                        b"adbe.pkcs7.detached", k + "pss", r))
            if r != "sha1":
                h = {"sha256": hashes.SHA256(), "sha384": hashes.SHA384(), "sha512": hashes.SHA512()}[r]
                casos.append((f"cryptography {k} {r}", con_cryptography(g[k], [medio], h), b"adbe.pkcs7.detached", k, r))
                if k.startswith("rsa"):
                    casos.append((f"cryptography pss {k} {r}", con_cryptography(g[k], [medio], h, True), b"adbe.pkcs7.detached", k + "pss", r))
        casos.append((f"sin atributos {k}", con_openssl(g[k], [medio], extra=("-noattr",)), b"adbe.pkcs7.detached", k, "sha256"))
        casos.append((f"BER {k}", lambda d, f=con_openssl(g[k], [medio]): en_ber(f(d)), b"adbe.pkcs7.detached", k, "sha256"))
        casos.append((f"por identificador {k}", con_openssl(g[k], [medio], extra=("-keyid",)), b"adbe.pkcs7.detached", k, "sha256"))
        sha1 = con_openssl(g[k], [medio], dentro=True)
        casos.append((f"pkcs7.sha1 {k}", lambda d, f=sha1: f(hashlib.sha1(d).digest()), b"adbe.pkcs7.sha1", k, "sha256"))
        berd = con_openssl(g[k], [medio], dentro=True, extra=("-stream",))
        casos.append((f"pkcs7.sha1 en BER {k}", lambda d, f=berd: f(hashlib.sha1(d).digest()), b"adbe.pkcs7.sha1", k, "sha256"))

    def una(i):
        nombre, cms, sub, k, r = casos[i]
        flujo = i % 2 == 1
        return i, fich(f"al{i}.pdf", firma(pdfs[flujo], cms, sub, flujo=flujo))
    fr = junta(raiz)
    for i in range(len(casos)):               # firmar, de uno en uno: openssl comparte ficheros
        una(i)
    for i, (nombre, cms, sub, k, r) in enumerate(casos):
        cod, js = comprueba(os.path.join(TMP, f"al{i}.pdf"), fr)
        j = js[0]
        bien = cod == 0 and len(js) == 1 and j.get("integra") is True and j["resumen"] == {"algoritmo": r.upper().replace("SHA", "SHA-"), "coincide": True}
        bien = bien and j["cadena"]["estado"].startswith("llega") and j["cadena"]["certificados"] == 3 and j["cubre"]["todo"] and j["detras"] == "nada"
        al = j.get("firma_del_certificado", {}).get("algoritmo", "")
        esp = {"rsa": "RSA PSS" if k.endswith("pss") else "RSA PKCS#1 v1.5", "p25": "ECDSA, P-256", "p38": "ECDSA, P-384"}[k[:3]]
        bien = bien and al.startswith(esp) and j["firmante"]["sujeto"] == f"C=ES, O=Prueba\\, S.A., CN=Firmante {k.replace('pss', '')}"
        bien = bien and any("SHA-1" in a for a in j["avisos"]) == (r == "sha1" or "pkcs7.sha1" in nombre)
        c = g[k.replace("pss", "")].cert
        bien = bien and int(j["firmante"]["serie"], 16) == c.serial_number and j["firmante"]["hasta"] == c.not_valid_after_utc.strftime("%Y-%m-%dT%H:%M:%SZ")
        bien = bien and j["hora"]["declarada"] == AHORA.strftime("%Y-%m-%dT%H:%M:%SZ") and j["hora"]["en_fechas_del_certificado"] is True
        mira(bien, nombre, (cod, js))
        d = open(os.path.join(TMP, f"al{i}.pdf"), "rb").read()
        if b"sha1" not in sub:
            der, dat = contenido_de(d)
            v = openssl("cms", "-verify", "-binary", "-inform", "DER", "-in", fich("al.der", der), "-content", fich("al.bin", dat), "-CAfile", fr,
                        "-purpose", "any", "-out", os.path.join(TMP, "nada"))
            mira(v.returncode == 0, nombre + ", segun openssl", v.stderr.decode("latin1"))
        # la misma, con el texto de la pagina cambiado
        d = d.replace(b"mil euros", b"dos euros", 1)
        cod, js = comprueba(fich("al_mal.pdf", d), fr)
        mira(cod == 1 and js[0]["integra"] is False and js[0]["resumen"]["coincide"] is False, nombre + ", cambiado", (cod, js))
    print(f"  {len(casos)} maneras de firmar")
    for k in ("p256", "p384"):
        ca = certifica("CA " + k, raiz, clase=k, ca=True)
        hoja = certifica("Hoja " + k, ca, clase=k)
        cac, malo = comprime(ca, raiz), "la firma no es de la clave"
        for nombre, h, e, cod, dice in (("la hoja", comprime(hoja, ca), ca, 0, None), ("el emisor", hoja, cac, 0, None), ("los dos", comprime(hoja, ca), cac, 0, None),
                                        ("la hoja, hibrido", comprime(hoja, ca, "hibrido"), ca, 2, "no se sabe comprobar"),
                                        ("la hoja, fuera de la curva", comprime(hoja, ca, "fuera"), ca, 1, malo),
                                        ("el emisor, hibrido", hoja, comprime(ca, raiz, "hibrido"), 2, None)):
            d = firma(pdfs[False], con_cades(h, [e]), b"ETSI.CAdES.detached")
            x, js = comprueba(fich("pc.pdf", d), fr)
            esp = {0: True, 1: False, 2: None if dice else True}[cod]
            mira(x == cod and js[0]["integra"] is esp and (dice or "") in (js[0]["motivo"] or ""), f"punto comprimido, {k}, {nombre}", (x, js))
            if "fuera" not in nombre:
                der, dat = contenido_de(d)
                v = openssl("cms", "-verify", "-binary", "-inform", "DER", "-in", fich("al.der", der), "-content", fich("al.bin", dat), "-CAfile", fr,
                            "-purpose", "any", "-out", os.path.join(TMP, "nada"))
                mira(v.returncode == 0, f"punto comprimido, {k}, {nombre}, segun openssl", v.stderr.decode("latin1"))
    sello(g)


def con_sello(emisor):
    """Quien pone sellos de tiempo del documento (ETSI.RFC3161), con openssl ts y un certificado de ese emisor."""
    tsa = certifica("Sellos de prueba", emisor, eku=[ExtendedKeyUsageOID.TIME_STAMPING])
    fich("serie", b"01")
    conf = fich("tsa.cnf", ("[tsa]\ndefault_tsa=t\n[t]\nserial=%s\ncrypto_device=builtin\nsigner_cert=%s\ncerts=%s\nsigner_key=%s\nsigner_digest=sha256\n"
                "default_policy=1.2.3.4\ndigests=sha256,sha512\naccuracy=secs:1\nordering=no\ntsa_name=no\ness_cert_id_chain=no\n" % tuple(
                    x.replace("\\", "/") for x in (os.path.join(TMP, "serie"), tsa.fcert, junta(emisor), tsa.fclave))).encode())

    def f(datos):
        r = openssl("ts", "-query", "-data", fich("ts.bin", datos), "-sha256", "-cert", "-no_nonce", "-out", os.path.join(TMP, "ts.tsq"))
        r = openssl("ts", "-reply", "-config", conf, "-queryfile", os.path.join(TMP, "ts.tsq"), "-token_out", "-out", os.path.join(TMP, "ts.tst"))
        if r.returncode:
            raise RuntimeError(r.stderr.decode("latin1"))
        return open(os.path.join(TMP, "ts.tst"), "rb").read()
    return f


def sello(g):
    d = firma(base(), con_sello(g["medio"]), b"ETSI.RFC3161")
    cod, js = comprueba(fich("sello.pdf", d), junta(g["raiz"]))
    mira(cod == 0 and js[0]["integra"] is True and js[0]["clase"] == "sello de tiempo" and js[0]["hora"]["de"] == "el sello de tiempo", "sello de tiempo", (cod, js))
    cod, js = comprueba(fich("sello.pdf", d.replace(b"mil euros", b"dos euros", 1)))
    mira(cod == 1 and js[0]["integra"] is False, "sello de tiempo, cambiado", (cod, js))
    d = firma(base(), con_openssl(g["p256"], [g["medio"]]), b"ETSI.RFC3161")
    cod, js = comprueba(fich("sello.pdf", d))
    mira(cod == 1 and js[0]["integra"] is False, "una firma que se dice sello", (cod, js))
    for uso, vale in ((ExtendedKeyUsageOID.TIME_STAMPING, True), (ExtendedKeyUsageOID.ANY_EXTENDED_KEY_USAGE, True), (ExtendedKeyUsageOID.EMAIL_PROTECTION, False)):
        m = certifica("CA de sellos", g["raiz"], ca=True, eku=[uso])
        cod, js = comprueba(fich("sello.pdf", firma(base(), con_sello(m), b"ETSI.RFC3161")), junta(g["raiz"]))
        mira(js[0]["integra"] is True and cod == (0 if vale else 1), f"sello bajo una CA para {uso._name}", (cod, js))


# ------------------------------------------------------------------ cadenas
def cadenas():
    g = gente()
    raiz, medio, hoja = g["raiz"], g["medio"], g["rsa2048"]
    otra = certifica("Otra raiz")
    tocaya = certifica("Raiz de prueba")                         # se llama igual y no es
    viejo = dict(desde=AHORA - 300 * DIA, hasta=AHORA - 10 * DIA)
    pdf = base()
    BUENA, NO, NOSE = "llega", "no", "sin"

    def caso(nombre, firmante, cadena, raices, esp, cotejo=True, frase="", **k):
        d = firma(pdf, con_openssl(firmante, cadena), **k)
        cod, js = comprueba(fich("ca.pdf", d), junta(*raices) if raices else None)
        j = js[0]
        bien = j.get("integra") is True and j["cadena"]["estado"].startswith(esp) and frase in j["cadena"].get("por_que", "")
        bien = bien and cod == {BUENA: 0, NO: 1, NOSE: 2 if raices else 0}[esp]
        bien = bien and (j["firmante"]["identidad"] == "sin comprobar") == (esp != BUENA) and ("de quien dice" in j["dictamen"]) == (esp == BUENA)
        mira(bien, nombre, (cod, j.get("cadena"), j.get("integra"), j.get("motivo")))
        if cotejo and raices:
            r = openssl("cms", "-verify", "-binary", "-inform", "DER", "-in", fich("ca.der", contenido_de(d)[0]), "-content",
                        fich("ca.bin", contenido_de(d)[1]), "-CAfile", junta(*raices), "-purpose", "any", "-out", os.path.join(TMP, "nada"))
            mira((r.returncode == 0) == (esp == BUENA), nombre + ", segun openssl", r.stderr.decode("latin1"))
        return j

    caso("tres pisos", hoja, [medio], [raiz], BUENA)
    caso("la raiz tambien viene en la firma", hoja, [medio, raiz], [raiz], BUENA)
    caso("dos raices, una sirve", hoja, [medio], [otra, raiz], BUENA)
    caso("el intermedio, entre las raices", hoja, [], [raiz, medio], BUENA)
    caso("sin raices", hoja, [medio], None, NOSE)
    caso("otra raiz", hoja, [medio], [otra], NO, frase="ninguna")
    caso("una raiz que se llama igual", hoja, [medio], [tocaya], NO, frase="ninguna")
    caso("la que se llama igual y la buena", hoja, [medio], [tocaya, raiz], BUENA)
    caso("falta el intermedio", hoja, [], [raiz], NO, frase="ninguna")
    caso("la raiz solo viene en la firma", hoja, [medio, raiz], [otra], NO, frase="ninguna")
    propio = certifica("Yo mismo", ca=False, uso="fn")
    caso("firmado por si mismo, sin mas", propio, [], [raiz], NO, frase="ninguna")
    caso("firmado por si mismo, y es una raiz", propio, [], [propio], BUENA, cotejo=False)
    caso("solo el intermedio como raiz", hoja, [medio], [medio], BUENA, cotejo=False)      # openssl pide -partial_chain
    x = certifica("Caducado", medio, **viejo)
    j = caso("hoja caducada", x, [medio], [raiz], NO, frase="fuera de sus fechas")
    mira(j["hora"]["en_fechas_del_certificado"] is False, "caducada: la hora declarada tampoco vale", j)
    j = caso("hoja caducada, firmada antes", x, [medio], [raiz], NO, frase="a la hora declarada", m=(AHORA - 100 * DIA).strftime("D:%Y%m%d%H%M%SZ").encode())
    mira(j["hora"]["en_fechas_del_certificado"] is True and j["hora"]["probada"] is False, "caducada: en fecha a la hora declarada", j)
    caso("aun no vale", certifica("Futuro", medio, desde=AHORA + 10 * DIA), [medio], [raiz], NO, frase="fuera de sus fechas")
    m = certifica("Intermedio caducado", raiz, ca=True, **viejo)
    caso("intermedio caducado", certifica("Hoja A", m), [m], [raiz], NO, frase="fuera de sus fechas")
    r = certifica("Raiz caducada", **viejo)
    caso("raiz caducada", certifica("Hoja B", r), [], [r], NO, frase="fuera de sus fechas")
    m = certifica("No es una CA", raiz, ca=False)
    caso("el intermedio no puede firmar certificados", certifica("Hoja C", m), [m], [raiz], NO, frase="no sirven")
    m = certifica("CA sin permiso", raiz, ca=True, uso="f")
    caso("intermedio sin keyCertSign", certifica("Hoja D", m), [m], [raiz], NO, frase="no sirven")
    m = certifica("Sin basicConstraints", raiz, ca=True, basica=False)
    caso("intermedio sin basicConstraints", certifica("Hoja E", m), [m], [raiz], NO, cotejo=False, frase="no sirven")
    m = certifica("Debajo del tope", medio, ca=True)
    caso("mas pisos de los que deja pathLen", certifica("Hoja F", m), [m, medio], [raiz], NO, frase="no sirven")
    caso("firmante que solo puede cifrar", certifica("Hoja G", medio, uso="k"), [medio], [raiz], NO, cotejo=False, frase="no sirven")
    # para que sirve cada uno (extKeyUsage): lo que dice un emisor limita a los que tiene debajo. Con openssl, por -purpose smimesign
    U = ExtendedKeyUsageOID
    for nombre, usos, vale in (("servidores web", [U.SERVER_AUTH], False), ("sellos de tiempo", [U.TIME_STAMPING], False), ("correo", [U.EMAIL_PROTECTION], True),
                               ("web y correo", [U.SERVER_AUTH, U.EMAIL_PROTECTION], True), ("cualquiera", [U.ANY_EXTENDED_KEY_USAGE], True)):
        m = certifica("CA de " + nombre, raiz, ca=True, eku=usos)
        a = certifica("Raiz de " + nombre, eku=usos)
        for donde, x, cad, r in (("el firmante", certifica("Hoja N", medio, eku=usos), [medio], raiz), ("el intermedio", certifica("Hoja O", m), [m], raiz),
                                 ("la raiz", certifica("Hoja P", a), [], a)):
            j = caso(f"{donde}, solo para {nombre}", x, cad, [r], BUENA if vale else NO, cotejo=False, frase="" if vale else "no sirven")
            mira(any("extKeyUsage" in y for y in j["avisos"]) == (donde == "el firmante" and not vale), f"{donde}, solo para {nombre}: aviso", j["avisos"])
            if usos != [U.ANY_EXTENDED_KEY_USAGE]:                      # openssl no lo toma por bueno para correo
                der, dat = contenido_de(open(os.path.join(TMP, "ca.pdf"), "rb").read())
                v = openssl("cms", "-verify", "-binary", "-inform", "DER", "-in", fich("ca.der", der), "-content", fich("ca.bin", dat), "-CAfile", junta(r),
                            "-purpose", "smimesign", "-out", os.path.join(TMP, "nada"))
                mira((v.returncode == 0) == vale, f"{donde}, solo para {nombre}, segun openssl", v.stderr.decode("latin1"))
    m = certifica("CA corta", raiz, ca=True, clase="rsa1024")
    a = certifica("Raiz corta", clase="rsa1024")
    for nombre, x, cad, r, n in (("un intermedio", certifica("Hoja Q", m), [m], raiz, 1), ("la raiz", certifica("Hoja R", a), [], a, 1), ("ninguno", hoja, [medio], raiz, 0)):
        j = caso(f"RSA de 1024 en {nombre}", x, cad, [r], BUENA, cotejo=False)
        mira(sum("algun emisor" in y and "2048" in y for y in j["avisos"]) == n, f"RSA de 1024 en {nombre}: aviso", j["avisos"])
    e = x509.UnrecognizedExtension(x509.ObjectIdentifier("1.2.3.4.5"), b"\x05\x00")
    caso("extension critica desconocida", certifica("Hoja H", medio, mas=[(e, True)]), [medio], [raiz], NO, frase="no se entienden")
    caso("extension corriente desconocida", certifica("Hoja I", medio, mas=[(e, False)]), [medio], [raiz], BUENA)
    e = x509.NameConstraints(None, [x509.DNSName("x.es")])
    m = certifica("CA con nombres", raiz, ca=True, mas=[(e, True)])
    caso("nameConstraints: no se mira, y no se da por buena", certifica("Hoja J", m), [m], [raiz], NO, cotejo=False, frase="no se entienden")
    for k, r in (("p256", hashes.SHA256()), ("p384", hashes.SHA384()), ("rsa4096", hashes.SHA512())):
        a = certifica("Raiz " + k, clase=k, resumen=r)
        m = certifica("Medio " + k, a, clase=k, ca=True, resumen=r)
        caso(f"cadena {k}", certifica("Hoja " + k, m, clase="p256", resumen=r), [m], [a], BUENA)
    a = certifica("Raiz PSS", pss=True)
    m = certifica("Medio PSS", a, ca=True, pss=True)
    caso("cadena con PSS", certifica("Hoja PSS", m, pss=True), [m], [a], BUENA)
    a = certifica("Raiz P-521", clase="p521")
    caso("clave que no se maneja", certifica("Hoja K", a), [], [a], NOSE, cotejo=False, frase="los algoritmos")
    a = certifica("Raiz sin identificadores", ids=False)
    caso("sin identificadores de clave", certifica("Hoja L", a, ids=False), [], [a], BUENA)
    # dos intermedios firmados el uno por el otro: no se puede dar vueltas
    p, q = certifica("Vuelta P", raiz, ca=True), certifica("Vuelta Q", raiz, ca=True)

    def cruza(de, a):
        b = (x509.CertificateBuilder().subject_name(a.nombre).issuer_name(de.nombre).public_key(a.clave.public_key()).serial_number(7)
             .not_valid_before(AHORA - DIA).not_valid_after(AHORA + DIA).add_extension(x509.BasicConstraints(True, None), True))
        c = Cert()
        c.pem, c.id = b.sign(de.clave, hashes.SHA256()).public_bytes(PEM), f"x{de.id}_{a.id}"
        return c
    caso("certificados en circulo", certifica("Hoja M", p), [cruza(q, p), cruza(p, q)], [raiz], NO, frase="ninguna")
    # raices que no se dejan leer
    d = fich("ca.pdf", firma(pdf, con_openssl(hoja, [medio])))
    for nombre, t in (("vacio", b""), ("sin certificados", b"hola\n" * 100), ("PEM cortado", raiz.pem[:200]),
                      ("PEM con basura", b"-----BEGIN CERTIFICATE-----\nAAAA\n-----END CERTIFICATE-----\n")):
        cod, js = comprueba(d, fich("malas.pem", t))
        mira(cod == 2 and "error" in js[0], "raices: " + nombre, (cod, js))
    cod, js = comprueba(d, fich("malas.pem", b"-----BEGIN CERTIFICATE-----\nAAAA\n-----END CERTIFICATE-----\nnota\n" + raiz.pem.replace(b"\n", b"\r\n")))
    mira(cod == 0, "raices: una mala y una buena, con CRLF", (cod, js))
    cod, js = comprueba(d, os.path.join(TMP, "no_existe.pem"))
    mira(cod == 2, "raices: no existe el fichero", (cod, js))


def contenido_de(pdf, cual=0):
    """El CMS y los datos que cubre la firma cual, leidos aparte."""
    m = list(re.finditer(rb"/ByteRange\s*\[\s*(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s*\]", pdf))[cual]
    a, b, c, d = map(int, m.groups())
    h = re.sub(rb"[^0-9A-Fa-f]", b"", pdf[b:c])
    h = bytes.fromhex((h[:len(h) // 2 * 2]).decode())
    n = 2 + (h[1] & 127 if h[1] > 128 else 0)
    if h[1] != 128:
        l = h[1] if h[1] < 128 else int.from_bytes(h[2:n], "big")
        h = h[:n + l]
    return h, pdf[a:a + b] + pdf[c:c + d]


# ------------------------------------------------------------------ alterados
def alterados(paso=1):
    g = gente()
    fr = junta(g["raiz"])
    pdf = firma(base(), con_cades(g["p256"], [g["medio"]]), b"ETSI.CAdES.detached", hueco=5200)
    cod, limpio = comprueba(fich("bueno.pdf", pdf), fr)
    mira(cod == 0, "alterados: el de partida", (cod, limpio))
    x = pdf.index(b"/ByteRange [") + 12
    ct = pdf.index(b"/Contents <", x) + 11
    cms, datos = contenido_de(pdf)
    fin = ct + 2 * len(cms)
    sitios = [i for i in range(0, len(pdf), paso)]
    # lo unico del CMS que ni se firma ni se usa: las dos versiones y la lista de resumenes de la cabecera
    hijos = lambda b: list(trozos(b))
    sd = hijos(hijos(hijos(hijos(cms)[0][1])[1][1])[0][1])
    a = cms.index(sd[0][2] + sd[1][2])
    b = len(cms) - len(hijos(sd[-1][1])[0][1])
    libres = set(range(a, a + len(sd[0][2] + sd[1][2]))) | {b, b + 1, b + 2}

    def uno(i, raices=fr):
        d = bytearray(pdf)
        if ct <= i < ct + 5200:
            d[i] = ord("%X" % (int(chr(d[i]), 16) ^ (1 << (i % 4))))
        else:
            d[i] ^= 1 << (i % 8)
        r = os.path.join(TMP, f"a{i}_{bool(raices)}.pdf")
        with open(r, "wb") as f:
            f.write(d)
        cod, js = comprueba(r, raices)
        os.remove(r)
        return i, cod, js
    with ThreadPoolExecutor(4) as e:
        cuantos = {"dentro de /ByteRange": 0, "en la firma o sus certificados": 0, "en el relleno": 0, "sin firmar por nadie": 0}
        for i, cod, js in e.map(uno, sitios):
            que = "en la firma o sus certificados" if ct <= i < fin else "en el relleno" if fin <= i < ct + 5200 else "dentro de /ByteRange"
            integra = any(j.get("integra") is True for j in js)
            if cod == 0 and js == limpio and (i - ct) // 2 in libres:
                que = "sin firmar por nadie"
            cuantos[que] += 1
            mira(que == "sin firmar por nadie" or cod in (1, 2) and (que == "en la firma o sus certificados" or not integra), f"byte {i} cambiado, {que}", (cod, js))
        # sin raices, en el certificado del firmante: signing-certificate-v2 lo delata
        h = pdf[ct:fin].lower()
        c = h.index(g["p256"].der.hex().encode())
        n = 2 * len(g["p256"].der)
        for i, cod, js in e.map(lambda i: uno(i, None), range(ct + c, ct + c + n, 7 * paso)):
            mira(cod != 0 and not any(j.get("integra") is True for j in js), f"certificado cambiado en {i}, sin raices", (cod, js))
    print("  un byte cambiado:", cuantos)

    # sin signing-certificate, el certificado lo cubre la firma de su emisor si viene con el
    pdf2 = firma(base(), con_openssl(g["p256"], [g["medio"]]))
    d2 = pdf2.replace(b"Firmante p256".hex().encode(), b"Presidente123".hex().encode()).replace(b"Firmante p256".hex().upper().encode(), b"Presidente123".hex().encode())
    cod, js = comprueba(fich("a.pdf", d2))
    mira(d2 != pdf2 and cod == 1 and js[0]["integra"] is False, "otro nombre en el certificado", (cod, js))

    # /ByteRange mal puestos: la firma es buena sobre esos trozos, y aun asi no vale
    f = con_openssl(g["p256"], [g["medio"]])
    for nombre, r in (("no empieza en 0", lambda r: [1, r[1] - 1, r[2], r[3]]),
                      ("empieza en 9", lambda r: [9, r[1] - 9, r[2], r[3]]),
                      ("deja fuera el final", lambda r: [0, r[1], r[2], r[3] - 40]),
                      ("deja fuera mas por delante", lambda r: [0, r[1] - 30, r[2], r[3]]),
                      ("deja fuera mas por detras", lambda r: [0, r[1], r[2] + 5, r[3] - 5]),
                      ("trozos que se pisan", lambda r: [0, r[1], r[1] - 10, r[3]]),
                      ("el segundo, dentro del primero", lambda r: [0, r[2] + r[3], 5, 10]),
                      ("se sale del fichero", lambda r: [0, r[1], r[2], r[3] + 1]),
                      ("se sale por mucho", lambda r: [0, r[1], r[2], 9223372036854775807]),
                      ("numeros que dan la vuelta", lambda r: [0, r[1], r[2], 18446744073709551615]),
                      ("negativos", lambda r: [0, r[1], -5, r[3]]),
                      ("primer trozo vacio", lambda r: [0, 0, r[2], r[3]]),
                      ("tres numeros", lambda r: r[:3]),
                      ("seis numeros", lambda r: [0, 10, 10, r[1] - 10, r[2], r[3]]),
                      ("ninguno", lambda r: [])):
        d = firma(base(), f if nombre != "se sale del fichero" else f, rango=r)
        cod, js = comprueba(fich("br.pdf", d))
        menos = nombre == "deja fuera el final"            # bien puesto, pero cubre menos: lo cubierto esta integro, y se dice que falta
        mira(cod == 1 and js[0].get("integra") is menos and not js[0]["cubre"]["todo"], "/ByteRange: " + nombre, (cod, js))
    d = firma(base(), f, corchetes=True)
    cod, js = comprueba(fich("br.pdf", d))
    mira(cod == 0 and js[0]["integra"] is True and any("raro" in a for a in js[0]["avisos"]), "/ByteRange que cubre los < >", (cod, js))
    d = firma(base(), f)
    a = d.index(b"/Contents <") + 11
    sucio = d[:a + HUECO - 30] + b"9 0 obj<</a/b>>endobj%%%%%%%%%"[:30] + d[a + HUECO:]
    cod, js = comprueba(fich("br.pdf", sucio))
    mira(cod == 1 and js[0]["integra"] is False, "algo escondido en el hueco", (cod, js))
    # el /ByteRange apunta al /Contents de otra cosa: una firma buena copiada a otro sitio
    b2 = d.index(b"/ByteRange [") + 12
    otro = d + b"\n90 0 obj\n<</Type/Sig/Filter/Adobe.PPKLite/SubFilter/adbe.pkcs7.detached/ByteRange [%s]/Contents <%s>>>\nendobj\n" % (
        d[b2:b2 + 60], d[a:a + HUECO])
    cod, js = comprueba(fich("br.pdf", otro))
    mira(cod == 1 and len(js) == 2 and [j["integra"] for j in js].count(False) == 1, "una firma copiada a otro objeto", (cod, js))
    # claves repetidas: cada lector podria quedarse con una
    for que in (b"/Contents<00>", b"/ByteRange[0 1 2 3]"):
        d3 = firma(base(), f, extra=que)
        cod, js = comprueba(fich("br.pdf", d3))
        mira(cod == 1 and js[0]["integra"] is False, "repetida " + que.decode(), (cod, js))
    # una firma con el contenido dentro: es buena, pero de otra cosa
    d4 = firma(base(), lambda x: con_openssl(g["p256"], [g["medio"]], dentro=True)(b"otra cosa"))
    cod, js = comprueba(fich("br.pdf", d4))
    mira(cod == 1 and js[0]["integra"] is False, "firma sobre un contenido propio", (cod, js))
    # dos firmantes, un formato desconocido, MD5 y nada
    f2 = lambda x: openssl("cms", "-sign", "-binary", "-outform", "DER", "-nosmimecap", "-in", fich("x.bin", x), "-signer", g["p256"].fcert, "-inkey",
                           g["p256"].fclave, "-signer", g["p384"].fcert, "-inkey", g["p384"].fclave).stdout
    cod, js = comprueba(fich("br.pdf", firma(base(), f2)))
    mira(cod == 1 and "mas de un firmante" in js[0]["motivo"], "dos firmantes", (cod, js))
    cod, js = comprueba(fich("br.pdf", firma(base(), f, b"adbe.x509.rsa_sha1")))
    mira(cod == 2 and js[0]["integra"] is None, "formato que no se conoce", (cod, js))
    cod, js = comprueba(fich("br.pdf", firma(base(), con_openssl(g["rsa2048"], [], "md5"))))
    mira(cod == 2 and js[0]["integra"] is None and "MD5" in js[0]["motivo"], "MD5", (cod, js))
    cod, js = comprueba(fich("br.pdf", firma(base(), con_openssl(g["p256"], [], extra=("-nocerts",)))))
    mira(cod == 2 and js[0]["integra"] is None, "sin el certificado del firmante", (cod, js))
    for nombre, d in (("sin firmas", base()), ("vacio", b""), ("no es un PDF", b"hola" * 1000)):
        cod, js = comprueba(fich("br.pdf", d))
        mira(cod == 2 and "error" in js[0], nombre, (cod, js))
    cod, js = comprueba(os.path.join(TMP, "no_existe.pdf"))
    mira(cod == 2 and "error" in js[0], "no existe", (cod, js))


# ------------------------------------------------------------------ cambios detras de la firma
def cambios():
    g = gente()
    f1 = con_openssl(g["rsa2048"], [g["medio"]])
    f2 = con_cades(g["p256"], [g["medio"]])
    OTRA, PUEDE, DATOS, IGUAL = "otra firma", "una actualizacion que puede cambiar lo que se ve", "datos para comprobar firmas o metadatos", "bytes que no cambian ningun objeto"

    def caso(nombre, d, detras, frase="", n=1, integra=True):
        cod, js = comprueba(fich("de.pdf", d), junta(g["raiz"]))
        j = js[0]
        bien = len(js) == n and j.get("integra") is integra and j["detras"] == detras and frase in " ".join(j.get("cambios", []) + j["avisos"])
        bien = bien and cod == (1 if detras == PUEDE or detras.startswith("cambios") or not integra else 0) and not j["cubre"]["todo"]
        mira(bien, nombre, (cod, [(x.get("integra"), x.get("motivo"), x.get("detras"), x.get("cambios"), x.get("avisos")) for x in js]))
        return js

    for flujo in (False, True):
        t = "con stream de referencias: " if flujo else "con tabla: "
        for form in (False, True):
            b = base(flujo, form=form)
            u = t + ("con formulario, " if form else "")
            uno = firma(b, f1, flujo=flujo)
            js = caso(u + "otra firma", firma(uno, f2, b"ETSI.CAdES.detached", flujo=flujo), OTRA, n=2)
            mira(js[1]["cubre"]["todo"] and js[1]["detras"] == "nada" and js[1]["integra"], u + "la segunda", js[1])
            js = caso(u + "otra firma, visible", firma(uno, f2, flujo=flujo, visible=True), OTRA, "pinta algo", n=2)
            mira(js[0].get("detras_pinta") is True and "hay que mirarlo" in js[0]["dictamen"] and js[1].get("detras_pinta") is False and "mirarlo" not in js[1]["dictamen"],
                 u + "otra firma, visible: el dictamen", [x["dictamen"] for x in js])
            caso(u + "tres firmas", firma(firma(uno, f2, flujo=flujo), f1, flujo=flujo), OTRA, n=3)
            if form:
                caso(u + "otra firma en un campo que ya estaba", firma(uno, f2, flujo=flujo, en_hueco=True), OTRA, n=2)

            def pon(o, **k):
                monta.tope = max(int(x) for x in re.findall(rb"(\d+) 0 obj", uno))
                return monta(o, uno, ultimo(uno), flujo, mas=k.pop("mas", b"/Info 10 0 R"), **k)
            cat = re.findall(rb"\n1 0 obj\n(.*?)\nendobj", uno, re.S)[-1] if not form else CATALOGO
            caso(u + "cambia el contenido", pon({4: b"<</Length 47>>stream\n%s\nendstream" % CONTENIDO.replace(b"mil", b"dos")}), PUEDE, "objeto 4")
            caso(u + "cambia y luego se firma", firma(pon({4: b"<</Length 47>>stream\n%s\nendstream" % CONTENIDO.replace(b"mil", b"dos")}), f2, flujo=flujo), PUEDE, "objeto 4", n=2)
            caso(u + "cambia una fuente", pon({5: b"<</Type/Font/Subtype/Type1/BaseFont/Courier>>"}), PUEDE, "objeto 5")
            pag = re.findall(rb"\n3 0 obj\n(.*?)\nendobj", uno, re.S)[-1]
            caso(u + "otra pagina", pon({3: pag.replace(b"/Contents 4 0 R", b"/Contents 60 0 R"), 60: b"<</Length 0>>stream\n\nendstream"}), PUEDE, "pagina")
            caso(u + "una nota encima", pon({3: re.sub(rb"/Annots\[(.*?)\]", rb"/Annots[\1 61 0 R]", pag),
                                             61: b"<</Type/Annot/Subtype/FreeText/Rect[0 0 200 200]/Contents(no)>>"}), PUEDE, "pagina")
            caso(u + "el catalogo lleva a otro arbol", pon({1: cat.replace(b"/Pages 2 0 R", b"/Pages 62 0 R"), 62: b"<</Type/Pages/Kids[3 0 R]/Count 1>>"}), PUEDE, "catalogo")
            caso(u + "una accion al abrir", pon({1: cat[:-2] + b"/OpenAction<</S/JavaScript/JS(x)>>>>"}), PUEDE, "catalogo")
            caso(u + "datos de comprobacion", pon({1: cat[:-2] + b"/DSS 63 0 R>>", 63: b"<</Certs[64 0 R]>>", 64: b"<</Length 3>>stream\nabc\nendstream"}), DATOS)
            caso(u + "la fecha de /Info", pon({10: b"<</Title(Prueba)/ModDate(D:20270101000000Z)>>"}), DATOS, "metadatos")
            caso(u + "los metadatos", pon({11: b"<</Type/Metadata/Subtype/XML/Length 5>>stream\n<y/> \nendstream"}), DATOS, "metadatos")
            caso(u + "un objeto que nadie usa", pon({70: b"<</a/b>>"}), IGUAL)
            caso(u + "unos blancos", uno + b"\n\n", IGUAL)
            if form:
                caso(u + "un campo rellenado", pon({7: b"<</FT/Tx/T(nombre)/V(Eva)/Type/Annot/Subtype/Widget/Rect[10 10 90 30]/P 3 0 R>>"}), PUEDE, "campo del formulario")
            # la firma, borrada del formulario: sale igual, y se dice que ningun campo la usa
            fs = re.findall(rb"\n6 0 obj\n(.*?)\nendobj", uno, re.S)[-1]
            cod, js = comprueba(fich("de.pdf", pon({6: re.sub(rb"/Fields\[.*?\]", b"/Fields[]", fs)})))
            mira(cod == 1 and js[0]["detras"] == PUEDE and any("ningun campo" in a for a in js[0]["avisos"]), u + "firma borrada", (cod, js))
    # lo firmado ya nombraba un objeto que no existia: aparece luego
    b = base().replace(b"/F1 5 0 R", b"/F1 50 0 R")
    uno = firma(monta({9: b"<<>>"}, b, ultimo(b), mas=b"/Info 10 0 R"), f1)
    d = monta({50: b"<</Type/Font/Subtype/Type1/BaseFont/Courier>>"}, uno, ultimo(uno), mas=b"/Info 10 0 R")
    caso("aparece lo que faltaba", d, PUEDE, "ya nombraba")
    # /Info es a la vez el contenido de la pagina: cambiarlo no es cambiar los metadatos
    b = monta({1: b"<</Type/Catalog/Pages 2 0 R/Metadata 4 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>",
               3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 200]/Contents 4 0 R>>", 4: b"<</Length 5>>stream\n0 0 m\nendstream"}, mas=b"/Info 4 0 R")
    monta.tope = 11
    uno = firma(b, f1)
    d = monta({4: b"<</Length 5>>stream\n9 9 m\nendstream"}, uno, ultimo(uno), mas=b"/Info 4 0 R")
    caso("el contenido, disfrazado de metadatos", d, PUEDE, "objeto 4")
    # con la tabla rota al final no se puede comparar, y se dice
    uno = firma(base(), f1)
    caso("cola que no se entiende", uno + b"\nstartxref\n999999999\n%%EOF\n", "cambios que no se han podido comparar")
    # de mas de 4 MB, que no se lee entero sino que se mapea
    gordo = b"<</Length 5000000>>stream\n" + random.Random(3).randbytes(5000000).replace(b"e", b"f") + b"\nendstream"
    for flujo in (False, True):
        uno = firma(monta({40: gordo}, base(flujo), ultimo(base(flujo)), flujo, mas=b"/Info 10 0 R"), f1, flujo=flujo)
        caso("de cinco megas, otra firma", firma(uno, f2, flujo=flujo), OTRA, n=2)
        monta.tope = 60
        caso("de cinco megas, cambiado", monta({4: b"<</Length 5>>stream\n0 0 m\nendstream"}, uno, ultimo(uno), flujo, mas=b"/Info 10 0 R"), PUEDE, "objeto 4")
    # cifrados: con la contrasena vacia se abre y se compara; si pide contrasena, la integridad se comprueba igual, y lo demas se dice que no
    pad = bytes.fromhex("28BF4E5E4E758A4164004E56FFFA01082E2E00B6D0683E802F0CA9FE6453697A")

    def rc4(k, d):
        e, j = list(range(256)), 0
        for i in range(256):
            j = (j + e[i] + k[i % len(k)]) & 255
            e[i], e[j] = e[j], e[i]
        i = j = 0
        r = bytearray()
        for x in d:
            i = (i + 1) & 255
            j = (j + e[i]) & 255
            e[i], e[j] = e[j], e[i]
            r.append(x ^ e[(e[i] + e[j]) & 255])
        return bytes(r)
    o = b"\x11" * 32
    u = rc4(hashlib.md5(pad + o + (2 ** 32 - 4).to_bytes(4, "little") + b"\0").digest()[:5], pad)
    for nombre, uu in (("abierto", u), ("con contrasena", b"\x22" * 32)):
        cif = b"/Info 10 0 R/Encrypt<</Filter/Standard/V 1/R 2/P -4/O<%s>/U<%s>>>/ID[<00><00>]" % (o.hex().encode(), uu.hex().encode())
        b = base()
        p = b.rindex(b"/Info 10 0 R>>")
        uno = firma(b[:p] + cif + b[p + 12:], f1, trailer=cif)
        cod, js = comprueba(fich("de.pdf", uno), junta(g["raiz"]))
        mira(cod == 0 and js[0]["integra"] is True, f"cifrado, {nombre}", (cod, js))
        cod, js = comprueba(fich("de.pdf", uno.replace(b"mil euros", b"dos euros", 1)))
        mira(cod == 1 and js[0]["integra"] is False, f"cifrado, {nombre}, cambiado", (cod, js))
        dos = firma(uno, f2, trailer=cif)
        caso(f"cifrado, {nombre}, otra firma", dos, OTRA if uu == u else "cambios que no se han podido comparar", n=2)
        if uu == u:
            caso("cifrado, y luego sin cifrar", firma(uno, f2), PUEDE, "cifrado", n=2)


# ------------------------------------------------------------------ trampas
def trampas():
    g = gente()
    fr = junta(g["raiz"])
    f1, f2 = con_cades(g["rsa2048"], [g["medio"]]), con_cades(g["p256"], [g["medio"]])
    CA = b"ETSI.CAdES.detached"
    OTRA, PUEDE, DATOS, IGUAL, NOSE = ("otra firma", "una actualizacion que puede cambiar lo que se ve", "datos para comprobar firmas o metadatos",
                                       "bytes que no cambian ningun objeto", "cambios que no se han podido comparar")

    def caso(nombre, d, cod, detras, frase="", n=1, dictamen="", cual=0):
        for e in [EXE] + ([ASAN] if os.path.exists(ASAN) else []):
            c, js = comprueba(fich("tr.pdf", d), fr, e)
            j = js[cual]
            bien = c == cod and len(js) == n and j.get("integra") is True and j["detras"] == detras and frase in " ".join(j.get("cambios", []) + j["avisos"])
            mira(bien and dictamen in j["dictamen"] and ("de quien dice" in j["dictamen"]) == (cod == 0), nombre,
                 (os.path.basename(e), c, [(x.get("integra"), x.get("motivo"), x.get("detras"), x.get("cambios"), x.get("avisos"), x.get("dictamen")) for x in js]))
        return js

    def anade(uno, o, flujo=False, mas=b"/Info 10 0 R"):
        monta.tope = max(int(x) for x in re.findall(rb"(\d+) 0 obj", uno))
        return monta(o, uno, ultimo(uno), flujo, mas=mas)

    def saca(uno, n):
        return re.findall(rb"\n%d 0 obj\n(.*?)\nendobj" % n, uno, re.S)[-1]
    dibujo = b"1 g 0 0 300 200 re f BT 0 g /F1 24 Tf 40 100 Td (Pagare UN MILLON) Tj ET"
    dibujo = b"<</Type/XObject/Subtype/Form/BBox[0 0 300 200]/Resources<</Font<</F1 5 0 R>>>>/Length %d>>stream\n%s\nendstream" % (len(dibujo), dibujo)

    def campo(uno, dentro, flujo=False, num=61, **mas):
        """Un campo nuevo, 61, en el formulario y en la pagina."""
        o = {3: re.sub(rb"/Annots\[(.*?)\]", rb"/Annots[\1 %d 0 R]" % num, saca(uno, 3)), 6: re.sub(rb"/Fields\[(.*?)\]", rb"/Fields[\1 %d 0 R]" % num, saca(uno, 6)),
             num: b"<</FT/Sig/T(Otra)/Type/Annot/Subtype/Widget/F 4/P 3 0 R%s>>" % dentro, 62: dibujo}
        o.update({int(k[1:]): v for k, v in mas.items()})
        return anade(uno, o, flujo)
    # ---- campos de firma que no llevan una firma nueva
    for flujo in (False, True):
        t = "stream, " if flujo else "tabla, "
        uno = firma(base(flujo, form=True), f1, CA, flujo=flujo)
        sig = re.findall(rb"/V (\d+ 0 R)", uno)[-1]
        tapa = b"/Rect[0 0 300 200]/AP<</N 62 0 R>>"
        for n, v in (("la firma que ya estaba", sig), ("null", b"null"), ("un texto", b"(x)"), ("un numero", b"5"), ("lo que no existe", b"99 0 R")):
            caso(t + "campo nuevo que tapa, y /V es " + n, campo(uno, tapa + b"/V " + v, flujo), 1, PUEDE, "no lleva una firma posterior")
            caso(t + "campo que ya estaba, y /V es " + n, anade(uno, {8: b"<</FT/Sig/T(hueco)/Type/Annot/Subtype/Widget/Rect[100 10 200 40]/P 3 0 R/V %s/AP<</N 62 0 R>>>>" % v,
                                                                     62: dibujo}, flujo), 1, PUEDE, "no lleva una firma posterior")
        for n, x in (("con aspecto", tapa), ("con /MK y sin aspecto", b"/Rect[0 0 300 200]/MK<</BG[1 0 0]/BC[0 0 1]/CA(Hola)>>"),
                     ("con borde", b"/Rect[0 0 300 200]/Border[0 0 50]"), ("con /BS", b"/Rect[0 0 300 200]/BS<</W 50>>"), ("que no se ve", b"/Rect[0 0 0 0]")):
            js = caso(t + "campo nuevo sin firmar, " + n, campo(uno, x, flujo), 1, PUEDE, "sin firmar")
            mira(js[0].get("detras_pinta") is ("se ve" not in n), t + "campo nuevo sin firmar, " + n + ": pinta", js)
        for n, x in (("/Rect repetido", b"/Rect[0 0 0 0]/Rect[0 0 300 200]/AP<</N 62 0 R>>/V " + sig), ("/V repetida", tapa + b"/V null/V " + sig), ("una accion", tapa + b"/A<</S/JavaScript/JS(x)>>"),
                     ("una clave que no es suya", tapa + b"/RC(x)")):
            caso(t + "campo nuevo con " + n, campo(uno, x, flujo), 1, PUEDE, "pagina")
        padre = re.findall(rb"/Fields\[.*?(\d+ 0 R)\]", saca(uno, 6))[-1]
        d = anade(uno, {3: re.sub(rb"/Annots\[(.*?)\]", rb"/Annots[\1 61 0 R]", saca(uno, 3)), 61: b"<</Type/Annot/Subtype/Widget/Parent %s%s/P 3 0 R>>" % (padre, tapa), 62: dibujo}, flujo)
        caso(t + "otro aspecto colgado de la firma que ya estaba", d, 1, PUEDE, "no lleva una firma posterior")
        # con otra firma, buena, detras: ni eso vale para otro campo
        dos = firma(uno, f2, CA, flujo=flujo)
        nueva = re.findall(rb"/V (\d+ 0 R)", dos)[-1]
        caso(t + "dos firmas", dos, 0, OTRA, n=2)
        for cual in (0, 1):
            caso(t + f"campo nuevo con la firma de otro, detras de las dos, {cual}", campo(dos, tapa + b"/V " + nueva, flujo), 1, PUEDE, n=2, cual=cual)
        for n, v in (("un diccionario vacio", b"/V<<>>"), ("la pagina", b"/V 3 0 R")):
            c, js = comprueba(fich("tr.pdf", campo(uno, tapa + v, flujo)), fr)
            mira(c == 1 and any(j["integra"] is True and j["detras"] == PUEDE for j in js), t + "campo nuevo, y /V es " + n, (c, js))
        # una firma de detras estropeada, y otra con una clave que no se maneja
        a = dos.rindex(b"/Contents <") + 1000
        c, js = comprueba(fich("tr.pdf", dos[:a] + (b"0" if dos[a:a + 1] != b"0" else b"1") + dos[a + 1:]), fr)
        mira(c == 1 and js[0]["integra"] is True and js[0]["detras"] == PUEDE and js[1]["integra"] is not True, t + "la firma de detras, estropeada", (c, js))
        c, js = comprueba(fich("tr.pdf", firma(uno, con_openssl(certifica("De P-521", clase="p521")), flujo=flujo)))
        mira(c == 1 and js[0]["detras"] == NOSE and js[1]["integra"] is None, t + "la firma de detras, de una clase que no se maneja", (c, js))
    # ---- diccionarios que se hacen pasar por tablas de referencias
    lleno = b"0 1 1 rg 0 0 300 200 re f"
    forma = lambda t, c: b"<</Type/%s/Subtype/Form/BBox[0 0 300 200]/Length %d>>stream\n%s\nendstream" % (t, len(c), c)
    usa = b"/X Do " + CONTENIDO
    for n, doce, veinte, luego in (("aparece el objeto", b"<</Type/XRef%s>>", None, forma(b"XObject", lleno)), ("cambia el objeto", b"<</Type/XRef%s>>", forma(b"XRef", b"n"), forma(b"XRef", lleno)),
                                   ("un stream", b"<</Type/XRef%s/Length 0>>stream\n\nendstream", None, forma(b"XObject", lleno)),
                                   ("testigo", b"<<%s>>", forma(b"XObject", b"n"), forma(b"XObject", lleno))):
        o = {1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>", 3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 200]/Contents 4 0 R/Resources 12 0 R>>",
             4: b"<</Length %d>>stream\n%s\nendstream" % (len(usa), usa), 5: b"<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>", 10: b"<<>>",
             11: b"<</Type/Metadata/Subtype/XML/Length 0>>stream\n\nendstream", 12: doce % b"/Font<</F1 5 0 R>>/XObject<</X 20 0 R>>"}
        if veinte:
            o[20] = veinte
        caso("recursos con /Type/XRef, " + n, anade(firma(monta(o, mas=b"/Info 10 0 R"), f1, CA), {20: luego}), 1, PUEDE)
    # ---- quien certifica el documento dice lo que se puede cambiar
    ref = b"/Reference[<</Type/SigRef/TransformMethod/DocMDP/TransformParams<</Type/TransformParams/V/1.2/P %d>>>>]"
    sella = con_sello(g["medio"])
    dss = lambda uno: anade(uno, {1: saca(uno, 1)[:-2] + b"/DSS 63 0 R>>", 63: b"<</Certs[]>>"})
    fecha = lambda uno: anade(uno, {10: b"<</Title(Prueba)/ModDate(D:20270101000000Z)>>"})
    NO, SI, NADA = False, True, None
    for p, n, h, cod, detras, cumple, cuantas in (
            (1, "nada", lambda u: u, 0, "nada", SI, 1), (1, "otra firma", lambda u: firma(u, f2, CA), 1, OTRA, NO, 2), (1, "otra firma, visible", lambda u: firma(u, f2, CA, visible=True), 1, OTRA, NO, 2),
            (1, "datos de comprobacion", dss, 0, DATOS, SI, 1), (1, "un sello de tiempo", lambda u: firma(u, sella, b"ETSI.RFC3161"), 0, OTRA, SI, 2), (1, "la fecha", fecha, 1, DATOS, NO, 1),
            (1, "el contenido", lambda u: anade(u, {5: b"<<>>"}), 1, PUEDE, NO, 1), (2, "otra firma", lambda u: firma(u, f2, CA), 0, OTRA, SI, 2), (3, "otra firma", lambda u: firma(u, f2, CA), 0, OTRA, SI, 2),
            (2, "el contenido", lambda u: anade(u, {5: b"<<>>"}), 1, PUEDE, NADA, 1), (9, "otra firma", lambda u: firma(u, f2, CA), 0, OTRA, SI, 2)):
        js = caso(f"certificado, P {p}: {n}", h(firma(base(), f1, CA, extra=ref % p)), cod, detras, n=cuantas, dictamen="certifico que no" if cumple is NO else "")
        x = js[0].get("certifica", {})
        mira(x.get("cumplido", 0) is cumple and (x["deja_cambiar"] == "nada") == (p == 1) and "certifica" not in js[-1 if cuantas > 1 else 0] or cuantas == 1 and x.get("cumplido", 0) is cumple,
             f"certificado, P {p}: {n}: lo que se dice", js)
    # ---- tablas y trailers que cada lector lee a su manera: detras se escribe otro contenido, y una tabla que lleva al viejo y al nuevo
    malo = b"4 0 obj\n<</Length %d>>stream\n%s\nendstream\nendobj\n" % (len(CONTENIDO), CONTENIDO.replace(b"mil", b"dos"))
    uno = firma(base(), f1, CA)
    n, V, vieja = len(uno), ultimo(uno), uno.index(b"\n4 0 obj") + 1
    tope = max(int(x) for x in re.findall(rb"(\d+) 0 obj", uno)) + 1
    r = b"/Size %d/Root 1 0 R/Info 10 0 R" % tope
    linea = lambda x: b"%010d 00000 n \n" % x
    fin = lambda x: b"startxref\n%d\n%%%%EOF\n" % x

    def cola(tabla, tr, s=uno + malo, detras=b""):
        return s + b"xref\n" + tabla + b"trailer\n<<" + tr + b">>\n" + detras + fin(len(s))
    P = b"/Prev %d" % V
    buena = cola(b"4 1\n" + linea(n), r + P)
    medio = buena[:buena.rindex(b"startxref")]
    raiz2 = uno + b"4 0 obj\n<<>>\nendobj\n80 0 obj\n<</Type/Catalog/Pages 2 0 R>>\nendobj\n"
    casos = {"testigo: bien escrita": (buena, PUEDE), "dos entradas, la vieja y la nueva": cola(b"4 1\n" + linea(vieja) + b"4 1\n" + linea(n), r + P),
             "dos entradas, la nueva libre": cola(b"4 1\n" + linea(vieja) + b"4 1\n0000000000 00001 f \n", r + P),
             "/Prev repetida": cola(b"0 0\n", r + P + b"/Prev %d" % (n + len(malo)), medio), "/Prev con #": cola(b"0 0\n", r + P + b"/Pr#65v %d" % (n + len(malo)), medio),
             "/Prev, una referencia": cola(b"0 0\n", r + b"/Prev 90 0 R", uno + malo + b"90 0 obj\n%d\nendobj\n" % V), "/Prev con decimales": cola(b"0 0\n", r + P + b".0"),
             "/Root repetida": cola(b"0 0\n", r + b"/Root 80 0 R" + P, raiz2), "/Size repetida": cola(b"0 0\n", r + b"/Size 4" + P), "/Size corta": cola(b"0 0\n", b"/Size 4/Root 1 0 R/Info 10 0 R" + P),
             "/XRefStm que no lleva a nada": cola(b"0 0\n", r + P + b"/XRefStm 1"), "/XRefStm fuera del fichero": cola(b"0 0\n", r + P + b"/XRefStm 99999999"),
             "/XRefStm a otro objeto": cola(b"0 0\n", r + P + b"/XRefStm %d" % n), "/XRefStm repetida": cola(b"0 0\n", r + P + b"/XRefStm 1/XRefStm 2"),
             "un objeto que no esta en la tabla": cola(b"0 0\n", r + P), "objetos sin tabla": uno + malo, "objetos sin tabla, y el startxref de antes": uno + malo + fin(V),
             "startxref viejo al final": buena + b"startxref\n%d\n" % V, "startxref viejo, con su %%EOF": buena + fin(V), "startxref en un comentario": buena + b"%%startxref\n%d\n" % V,
             "xstartxref": buena + b"xstartxref\n%d\n%%%%EOF\n" % V, "startxref pegado a su numero": buena + b"startxref%d\n%%%%EOF\n" % V, "sin %%EOF": cola(b"0 0\n", r + P, uno)[:-6],
             "entradas de 19 bytes": cola(b"90 2\n0000000000 00000 f\n0000000000 00000 f\n", r.replace(b"/Size %d" % tope, b"/Size 99") + P, uno),
             "la del 0, corrida": cola(b"1 1\n0000000000 65535 f \n", r + P, uno), "una entrada que lleva a medio numero": cola(b"0 0\n4 1\n" + linea(n + 1), r + P, uno + b"1" + malo),
             "la generacion no es esa": cola(b"70 1\n%010d 00003 n \n" % n, r.replace(b"/Size %d" % tope, b"/Size 99") + P, uno + b"70 0 obj\n<<>>\nendobj\n"),
             "una /Prev que se salta lo ultimo firmado": cola(b"0 0\n", r + b"/Prev %d" % ultimo(base()), uno), "otra cosa detras": uno + b"<html>hola</html>"}
    uf = firma(base(True), f1, CA, flujo=True)
    nf, vf, tf = len(uf), uf.index(b"\n4 0 obj") + 1, max(int(x) for x in re.findall(rb"(\d+) 0 obj", uf)) + 1

    def flujo(ind, ents, mas=b"", s=uf + malo, w=b"[1 4 1]", datos=None):
        z = datos if datos is not None else b"".join(e if isinstance(e, bytes) else b"\1" + e.to_bytes(4, "big") + b"\0" for e in ents)
        return s + b"%d 0 obj\n<</Type/XRef/Size %d/W%s/Index[%s]/Root 1 0 R/Info 10 0 R/Prev %d%s/Length %d>>stream\n%s\nendstream\nendobj\n%s" % (
            tf, max(tf + 1, 99), w, ind, ultimo(uf), mas, len(z), z, fin(len(s)))
    yo = b"%d 1 " % tf
    casos.update({"stream, testigo": (flujo(yo + b"4 1", (nf + len(malo), nf)), PUEDE), "stream, dos entradas": flujo(b"4 1 4 1", (vf, nf)), "stream, las otras dos": flujo(b"4 2 5 1", (vf, b"\0" * 6, vf)),
                  "stream, /Index repetida": flujo(b"90 1", (nf,), b"/Index[4 1]"), "stream, /W repetida": flujo(b"90 1", (b"\0" * 6,), b"/W[1 1 1]"),
                  "stream, /Root repetida": flujo(b"90 1", (b"\0" * 6,), b"/Root 80 0 R"), "stream, /DecodeParms con una clave repetida": flujo(
                      b"90 1", (), b"/Filter/FlateDecode/DecodeParms<</Predictor 1/Predictor 12/Columns 6>>", uf, datos=zlib.compress(b"\0" * 6)),
                  "stream, un tipo que no existe": flujo(b"90 1", (b"\3" * 6,), s=uf), "stream, le faltan entradas": flujo(b"90 5", (b"\0" * 6,), s=uf),
                  "stream, su /Length es una referencia": flujo(b"90 1", (b"\0" * 6,), s=uf).replace(b"/Length 6>>", b"/Length 96 0 R>>")})
    # un object stream con el mismo objeto dos veces: lo de antes, y otra cosa
    viejo = CONTENIDO and b"<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>"
    for nombre, cab, i in (("dos veces, vale la primera", b"5 0 5 60 ", 0), ("dos veces, vale la segunda", b"5 60 5 0 ", 1), ("en un sitio que no es el suyo", b"5 0 7 60 ", 1)):
        cu = cab + viejo.ljust(60) + viejo.replace(b"Helvetica", b"Symbol")
        os_ = uf + b"%d 0 obj\n<</Type/ObjStm/N 2/First %d/Length %d>>stream\n%s\nendstream\nendobj\n" % (tf + 1, len(cab), len(cu), cu)
        casos["stream, un objeto comprimido " + nombre] = flujo(b"5 1 %d 2" % tf, (b"\2" + (tf + 1).to_bytes(4, "big") + bytes([i]), len(os_), nf), s=os_)
    for nombre, d in casos.items():
        d, detras = d if isinstance(d, tuple) else (d, None)
        for e in [EXE] + ([ASAN] if os.path.exists(ASAN) else []):
            c, js = comprueba(fich("tr.pdf", d), fr, e)
            mira(c == 1 and js[0]["integra"] is True and js[0]["detras"] in ((detras,) if detras else (NOSE, PUEDE)), "ambiguo: " + nombre, (os.path.basename(e), c, js))
    # ---- y lo que hacen otros programas, que se lee de una sola manera
    nada = b"70 0 obj\n<</a/b>>\nendobj\n"
    r = b"/Size 99/Root 1 0 R/Info 10 0 R"
    dos_t = uno + nada
    primera = dos_t + b"xref\n70 1\n" + linea(n) + b"trailer\n<<" + r + P + b">>\n"
    hs = uno + nada
    hib = hs + b"71 0 obj\n<</Type/XRef/Size 99/Root 1 0 R/W[1 4 1]/Index[70 1]/Length 6>>stream\n\1%s\0\nendstream\nendobj\n" % n.to_bytes(4, "big")
    for nombre, d in {"un comentario": cola(b"70 1\n" + linea(n), r + P, dos_t, b"%iText-7.1.10\n"), "blancos al final": cola(b"70 1\n" + linea(n), r + P, dos_t) + b"\r\n \n",
                      "la posicion cae en el salto de antes": cola(b"70 1\n" + linea(n), r + P, uno + b"\n" + nada), "sin /Prev con un salto de mas": cola(b"70 1\n" + linea(n), r + b"/Prev %d" % (V - 1), dos_t),
                      "dos tablas y un solo startxref, como Acrobat": cola(b"0 0\n", r + b"/Prev %d" % len(dos_t), primera),
                      "hibrida": cola(b"70 2\n0000000000 00000 f \n" + linea(len(hs)), r + P + b"/XRefStm %d" % len(hs), hib),
                      "stream": flujo(b"70 1 " + yo, (nf, nf + len(nada)), s=uf + nada)}.items():
        caso("corriente: " + nombre, d, 0, IGUAL)
    print(f"  {len(casos)} maneras de escribir una tabla que otro leeria distinto")


# ------------------------------------------------------------------ raros
def raros():
    g = gente()
    bueno = con_openssl(g["p256"], [g["medio"]])(b"x")
    r = random.Random(5)
    firmado = oid("2a864886f70d010702")
    casos = {"vacio": b"", "un byte": b"\x30", "largo mayor que lo que hay": b"\x30\x84\x7f\xff\xff\xff\x00", "largo de 126 bytes": b"\x30\xfe" + b"\xff" * 126,
             "largo que da la vuelta": b"\x30\x88" + b"\xff" * 8, "anidado sin definir": b"\x30\x80" * 2500, "anidado definido": b"\x30\x03" * 2000,
             "sin definir y sin cerrar": b"\x30\x80" + firmado + b"\xa0\x80\x30\x80", "octetos sin definir": b"\x04\x80\x00\x00",
             "etiqueta larga": b"\x3f\xff\xff\xff\x7f\x02\x01\x00", "ceros": b"\0" * 100, "SignedData vacio": tlv(0x30, firmado, tlv(0xA0, tlv(0x30))),
             "nada que firmar": tlv(0x30, firmado, tlv(0xA0, tlv(0x30, b"\2\1\1", tlv(0x31), tlv(0x30, bytes.fromhex("06092a864886f70d010701")), tlv(0x31)))),
             "mil certificados": None}
    un = g["p256"].der
    casos["mil certificados"] = tlv(0x30, firmado, tlv(0xA0, tlv(0x30, b"\2\1\1", tlv(0x31), tlv(0x30, bytes.fromhex("06092a864886f70d010701")), tlv(0xA0, un * 1000), tlv(0x31, tlv(0x30, b"\2\1\1")))))
    for i in range(0, len(bueno), max(1, len(bueno) // 60)):
        casos[f"cortado en {i}"] = bueno[:i]
    for n, c in casos.items():
        d = firma(base(), None, contenido=c, hueco=max(HUECO, 2 * len(c)))
        for e in [UB] + ([ASAN] if os.path.exists(ASAN) else []):
            cod, js = comprueba(fich("ra.pdf", d), junta(g["raiz"]), e)
            mira(cod in (1, 2) and all(j.get("integra") is not True for j in js) and "salida" not in js[0], f"raro: {n}", (cod, js))
    # cosas del PDF
    f = con_openssl(g["p256"], [g["medio"]])
    muchas = base()
    for i in range(3):
        muchas = firma(muchas, f)
    d = {"campos en circulo": base(form=True).replace(b"/Fields[7 0 R 8 0 R]", b"/Fields[8 0 R 8 0 R]").replace(b"<</FT/Sig/T(hueco)/", b"<</Kids[8 0 R 8 0 R]/T(h)/"),
         "/ByteRange por todas partes": base() + b"/ByteRange [0 1 2 3] " * 20000, "obj y /ByteRange": base() + b"1 0 obj<</ByteRange[0 1 2 3]" * 5000,
         "sin cerrar": firma(base(), f)[:-2000], "cortado": firma(base(), f)[:2000], "cien mil parentesis": base() + b"1 0 obj<</ByteRange" + b"(" * 100000}
    for n, c in d.items():
        for e in [UB] + ([ASAN] if os.path.exists(ASAN) else []):
            cod, js = comprueba(fich("ra.pdf", c), None, e)
            mira(cod in (1, 2) and "salida" not in js[0], f"raro: {n}", (cod, str(js)[:300]))


# ------------------------------------------------------------------ PDF firmados de verdad
def a_mano(der, datos):
    """Una firma RSA PKCS#1 v1.5 con atributos, comprobada con cryptography y sin mirar la cabecera."""
    hijos = lambda b: list(trozos(b))
    sd = hijos(hijos(hijos(hijos(der)[0][1])[1][1])[0][1])
    si = hijos(hijos(sd[-1][1])[0][1])
    at = next(x for x in si if x[0] == 0xA0)[1]
    md = next(hijos(hijos(x[1])[1][1])[0][1] for x in hijos(at) if hijos(x[1])[0][2] == oid("2a864886f70d010904"))
    h = next(k for k, v in OID_RESUMEN.items() if oid(v) in si[2][2])
    firma1 = [x for x in si if x[0] == 4][-1][1]
    for c in pkcs7.load_der_pkcs7_certificates(der):
        if hijos(si[1][1])[0][2] == c.issuer.public_bytes():
            try:
                c.public_key().verify(firma1, tlv(0x31, at), padding.PKCS1v15(), getattr(hashes, h.upper())())
                return md == hashlib.new(h, datos).digest()
            except Exception:
                return False
    return False


def reales():
    carpetas = [x for x in os.environ.get("FIRMADOS", "").split(";") if x]
    if not carpetas:
        print("  falta FIRMADOS: no se hace")
        return
    n = igual = 0
    for c in carpetas:
        for d, _, fs in sorted(os.walk(c)):
            for x in sorted(fs):
                if not x.lower().endswith(".pdf"):
                    continue
                r = os.path.join(d, x)
                with open(r, "rb") as f:
                    datos = f.read()
                rangos = re.findall(rb"/ByteRange\s*\[\s*(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s*\]", datos)
                if not rangos:
                    continue
                cod, js = comprueba(r)
                porfin = {j["cubre"]["bytes"]: j for j in js if "firma" in j}
                for i, q in enumerate(rangos):
                    n += 1
                    hasta = int(q[2]) + int(q[3])
                    j = porfin.get(hasta)
                    if not mira(j is not None, f"{x}: no sale la firma {i}", js):
                        continue
                    try:
                        der, dat = contenido_de(datos, i)
                    except (ValueError, IndexError):
                        der, dat = b"", b""
                    if j["formato"] == "adbe.pkcs7.sha1":            # openssl solo mira lo de dentro: el SHA-1 se compara aqui
                        v = openssl("cms", "-verify", "-binary", "-inform", "DER", "-in", fich("re.der", der), "-noverify", "-out", os.path.join(TMP, "re.out"))
                        con = open(os.path.join(TMP, "re.out"), "rb").read() if v.returncode == 0 else b""
                        suyo = v.returncode == 0 and con == hashlib.sha1(dat).digest()
                    else:
                        v = openssl("cms", "-verify", "-binary", "-inform", "DER", "-in", fich("re.der", der), "-content", fich("re.bin", dat), "-noverify",
                                    "-out", os.path.join(TMP, "re.out"))
                        suyo = v.returncode == 0
                        if b"no matching digest" in v.stderr:        # la lista de resumenes de la cabecera no nombra el suyo: se mira aqui
                            suyo = a_mano(der, dat)
                    md5 = "MD5" in str(j["motivo"])
                    igual += (j["integra"] is True) == suyo
                    mira((j["integra"] is True) == suyo or md5 and j["integra"] is None, f"{x}: openssl dice {suyo}", (j["integra"], j["motivo"], v.stderr[-200:]))
                    print(f"  {x[:34]:34} {str(j['integra']):5} openssl {str(suyo):5} {j['resumen']['algoritmo'] or '?':7} {j['detras'][:50]:50} {j['motivo'] or ''}")
    print(f"  {n} firmas; {igual} con la misma respuesta que openssl")


# ------------------------------------------------------------------ firmar
def firmar(ent, sal, p12, clave="clave", *mas, exe=None, entrada=None):
    """La orden firma. La contrasena va por FIUU_CLAVE o, si se da entrada, por ahi. Devuelve el codigo y su linea."""
    amb = {k: v for k, v in os.environ.items() if k != "FIUU_CLAVE"}
    if clave is not None and entrada is None:
        amb["FIUU_CLAVE"] = clave
    r = subprocess.run([exe or EXE, "firma", ent, sal, p12, *mas], capture_output=True, timeout=120, env=amb, input=entrada or b"")
    try:
        return r.returncode, json.loads(r.stdout.decode("utf-8"))
    except ValueError:
        return r.returncode, {"error": "salida que no es JSON", "salida": r.stdout[-300:], "mal": r.stderr[-600:]}


def p12(c, cadena=(), clave="clave", nombre=None, cifra=None, extra=()):
    """Un .p12 de cryptography: con lo mejor que sepa, o con cifra = (algoritmo, resumen del MAC, vueltas)."""
    if clave == "":
        k = serialization.NoEncryption()
    elif cifra is None:
        k = serialization.BestAvailableEncryption(clave.encode())
    else:
        k = (serialization.PrivateFormat.PKCS12.encryption_builder().kdf_rounds(cifra[2]).key_cert_algorithm(cifra[0]).hmac_hash(cifra[1])
             .build(clave.encode()))
    return fich(nombre or f"c{c.id}.p12", pkcs12.serialize_key_and_certificates(b"yo", c.clave, c.cert, [x.cert for x in cadena], k))


def lectores():
    """Quienes dibujan aqui: el lector de este repositorio (o el de LECTOR) y PDFium, si estan."""
    if not hasattr(lectores, "x"):
        lectores.x = {}
        r = os.environ.get("LECTOR", os.path.join(BIN, "fiuuboom" + SUF))
        if os.path.exists(r):
            lectores.x["lector"] = r
        try:
            import pypdfium2
            lectores.x["PDFium"] = pypdfium2
        except ImportError:
            pass
        print("  dibujan:", ", ".join(lectores.x) or "nadie")
    return lectores.x


def dibuja(ruta, pag=1, lado=500):
    import numpy as np
    s = {}
    for q, x in lectores().items():
        if q == "PDFium":
            s[q], d = None, None
            try:
                with open(ruta, "rb") as f:
                    d = x.PdfDocument(f.read())
                d.init_forms()
                p = d[pag - 1]
                w, h = p.get_size()
                s[q] = p.render(scale=lado / max(w, h), may_draw_forms=True).to_numpy()[:, :, :3].copy()
                s["firmas"] = x.raw.FPDF_GetSignatureCount(d)
            except x.PdfiumError:
                pass
            finally:
                if d:
                    d.close()
        else:
            pre = os.path.join(TMP, "d%x_" % (hash((ruta, pag)) & 0xFFFFFFFFFFFF))
            subprocess.run([x, ruta, str(lado), pre, str(pag)], capture_output=True, timeout=120)
            import glob
            fs = glob.glob(glob.escape(pre) + "*")
            s[q] = None
            if fs:
                b = open(fs[0], "rb").read()
                m = re.match(rb"P6\s+(\d+)\s+(\d+)\s+255\s", b)
                s[q] = np.frombuffer(b, np.uint8, offset=m.end()).reshape(int(m[2]), int(m[1]), 3)
            for y in fs:
                os.remove(y)
    return s


def igual_dibujo(a, b, fuera=None):
    """Que lectores ven algo distinto. fuera = (x0, y0, x1, y1), de 0 a 1 y desde arriba: donde esta la firma visible, que ahi si cambia."""
    mal = []
    for q in lectores():
        x, y = a[q], b[q]
        if (x is None) != (y is None) or x is not None and x.shape != y.shape:
            mal.append(q)
        elif x is not None:
            d = (x != y).any(axis=2)
            if fuera:
                h, w = d.shape
                i, j, k, l = int(fuera[1] * h) - 1, int(fuera[3] * h) + 2, int(fuera[0] * w) - 1, int(fuera[2] * w) + 2
                if not d[max(i, 0):j, max(k, 0):l].any():
                    mal.append(q + ": no se ve la firma")
                d[max(i, 0):j, max(k, 0):l] = False
            if d.any():
                mal.append(f"{q}: {int(d.sum())} pixeles")
    return mal


def bien_firmado(nombre, ent, sal, c, cadena, raiz, firmas=1, limpio=True):
    """El fichero firmado, mirado por fuera: los bytes de antes intactos, comprueba, openssl y el DER del CMS, trozo a trozo."""
    a, b = open(ent, "rb").read(), open(sal, "rb").read()
    mira(b[:len(a)] == a and len(b) > len(a), nombre + ": los bytes de antes, intactos")
    cod, js = comprueba(sal, junta(raiz) if raiz else None)
    ult = js[-1]
    bien = len(js) == firmas and all(j.get("integra") is True for j in js) and ult["cubre"]["todo"] and ult["detras"] == "nada"
    bien = bien and not ult["avisos"] and (cod == 0 or not limpio) and ult["formato"] == "ETSI.CAdES.detached"
    bien = bien and all(j["detras"] in ("otra firma", "nada") for j in js if limpio)
    mira(bien, nombre + ": comprueba", (cod, [(j.get("integra"), j.get("motivo"), j.get("detras"), j.get("cambios"), j.get("avisos"), j.get("error")) for j in js]))
    der, dat = contenido_de(b, -1)
    r = openssl("cms", "-verify", "-binary", "-inform", "DER", "-in", fich("fi.der", der), "-content", fich("fi.bin", dat), *(
        ("-CAfile", junta(raiz)) if raiz else ("-noverify",)), "-purpose", "any", "-out", os.path.join(TMP, "nada"))
    mira(r.returncode == 0, nombre + ": openssl", r.stderr.decode("latin1"))
    # DER justo: si se vuelve a escribir, sale lo mismo; los SET OF, en orden; y dentro, lo que pide PAdES y nada mas
    def otra(x):
        return b"".join(tlv(t, otra(d)) if t & 32 else tlv(t, d) for t, d, _ in trozos(x))
    hijos = lambda x: list(trozos(x))
    sd = hijos(hijos(hijos(hijos(der)[0][1])[1][1])[0][1])
    si = hijos(hijos(sd[-1][1])[0][1])
    at = {hijos(x[1])[0][2]: hijos(hijos(x[1])[1][1]) for x in hijos(si[3][1])}
    h = "sha384" if c.clave.key_size == 384 else "sha256"
    ders = [x[2] for x in hijos(sd[3][1])]
    bien = otra(der) == der and ders == sorted(ders) and set(ders) == {x.der for x in [c, *cadena]}
    orden = [x[2] for x in hijos(si[3][1])]
    bien = bien and orden == sorted(orden) and len(sd) == 5 and len(si) == 6 and len(at) == 3
    bien = bien and at[oid("2a864886f70d010903")][0][2] == oid("2a864886f70d010701") and at[oid("2a864886f70d010904")][0][1] == hashlib.new(h, dat).digest()
    bien = bien and at[oid("2a864886f70d010910022f")][0][2] == tlv(0x30, tlv(0x30, tlv(0x30, tlv(4, hashlib.sha256(c.der).digest()))))
    mira(bien, nombre + ": el CMS", (len(sd), len(si), list(at)))
    return js


def reescribe(o, orden=None, gen=None, corte=b"\n", mas=b"", eol=b"\n"):
    """Un PDF con tabla y con lo que se diga: el orden de los objetos y sus generaciones."""
    gen = gen or {}
    s, pos = bytearray(b"%PDF-1.7\n%\xe2\xe3\xcf\xd3\n"), {}
    for n in orden or o:
        pos[n] = len(s)
        s += b"%d %d obj%s" % (n, gen.get(n, 0), corte) + o[n] + b"\nendobj\n"
    x, tope = len(s), max(o) + 1
    s += b"xref\n0 %d\n0000000000 65535 f \n" % tope
    for n in range(1, tope):
        s += b"%010d %05d n \n" % (pos[n], gen.get(n, 0)) if n in pos else b"0000000000 00000 f \n"
    return bytes(s) + b"trailer\n<</Size %d/Root 1 %d R%s>>\nstartxref\n%d\n%%%%EOF" % (tope, gen.get(1, 0), mas, x) + eol


def formas():
    """PDF de una o dos paginas, escritos de muchas maneras: {nombre: (bytes, pagina, giro, caja de la pagina)}."""
    con = b"<</Length %d>>stream\n%s\nendstream" % (len(CONTENIDO), CONTENIDO)
    fu = b"<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>"
    pag = lambda x=b"", caja=b"[0 0 300 200]": b"<</Type/Page/Parent 2 0 R/MediaBox" + caja + b"/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>" + x + b">>"
    cat, pags = b"<</Type/Catalog/Pages 2 0 R%s>>", b"<</Type/Pages/Kids[3 0 R]/Count 1>>"
    tx = b"<</FT/Tx/T(nombre)/V(Ana)/DA(/F1 12 Tf 0 g)/Type/Annot/Subtype/Widget/Rect[10 10 90 30]/P 3 0 R>>"
    o = lambda c=b"", p=b"", **k: {1: cat % c, 2: pags, 3: pag(p), 4: con, 5: fu, **{int(n[1:]): v for n, v in k.items()}}
    f = {"con tabla": base(), "con stream de referencias": base(True), "con tabla y formulario": base(form=True),
         "con stream y formulario": base(True, form=True), "con DSS": base(dss=True)}
    f["formulario dentro del catalogo"] = reescribe(o(b"/AcroForm<</Fields[7 0 R]/DR<</Font<</F1 5 0 R>>>>>>", b"/Annots[7 0 R]", _7=tx))
    f["formulario sin campos"] = reescribe(o(b"/AcroForm 6 0 R", _6=b"<<>>"))
    f["formulario null"] = reescribe(o(b"/AcroForm null"))
    f["formulario que no existe"] = reescribe(o(b"/AcroForm 40 0 R"))
    f["campos y anotaciones aparte"] = reescribe(o(b"/AcroForm 6 0 R", b"/Annots 9 0 R", _6=b"<</Fields 8 0 R/SigFlags 0>>", _7=tx, _8=b"[7 0 R]", _9=b"[ 7 0 R % una\n]"))
    f["campos y anotaciones, la misma lista"] = reescribe(o(b"/AcroForm 6 0 R", b"/Annots 8 0 R", _6=b"<</Fields 8 0 R>>", _7=tx, _8=b"[7 0 R]"))
    f["anotaciones que no existen"] = reescribe(o(p=b"/Annots 33 0 R"))
    f["anotaciones vacias"] = reescribe(o(p=b"/Annots[]"))
    f["nombra objetos que no existen"] = reescribe(o(p=b"/Nada 900 0 R"))
    f["comentarios y nombres con #"] = reescribe(o(b"%hola >>\n/#41croForm 6 0 R%x\n", b"/#41nnots%y\n[%z\n7 0 R%w\n]", _6=b"%f\n<<%g\n/Fields%h\n[7 0 R%i\n]>>", _7=tx), corte=b" %c\n")
    f["sin salto al final"] = reescribe(o(), eol=b"")
    f["con CRLF al final"] = reescribe(o(), eol=b"\r\n")
    f["con basura detras"] = reescribe(o(), eol=b"\n\0\0\0 nada")
    f["generaciones que no son 0"] = reescribe({**o(), 1: b"<</Type/Catalog/Pages 2 0 R/AcroForm 6 3 R>>", 2: b"<</Type/Pages/Kids[3 7 R]/Count 1>>", 6: b"<</Fields[]>>"},
                                               gen={1: 2, 3: 7, 6: 3})
    f["la tabla apunta al salto de antes"] = re.sub(rb"(\d{10}) 00000 n", lambda x: b"%010d 00000 n" % (int(x[1]) - 1), reescribe(o()))
    f["identificador en el trailer"] = reescribe(o(), mas=b"/ID[<0123456789ABCDEF0123456789ABCDEF><0123456789ABCDEF0123456789ABCDEF>]/Info 5 0 R")
    f["campos que ya se llaman Firma"] = reescribe(o(b"/AcroForm 6 0 R", _6=b"<</Fields[7 0 R 8 0 R]>>", _7=b"<</FT/Tx/T(Firma7)>>",
                                                   _8=b"<</FT/Tx/T<FEFF004600690072006D006100310032>>>"))
    f["campo que se llama Firma1, en UTF-8 con marca"] = reescribe(o(b"/AcroForm 6 0 R", _6=b"<</Fields[7 0 R]>>", _7=b"<</FT/Tx/T(\xef\xbb\xbfFirma1)>>"))
    nota = b"<</Type/Annot/Subtype/FreeText/Rect[40 20 200 80]/Contents(Texto a la vista)/DA(/Helv 14 Tf 0 g)/F 4>>"
    f["una nota sin aspecto"] = reescribe(o(p=b"/Annots[6 0 R]", _6=nota))
    f["una nota sin aspecto, y el formulario null"] = reescribe(o(b"/AcroForm null", b"/Annots[6 0 R]", _6=nota))
    # hibrido: la tabla no nombra los objetos comprimidos, y /XRefStm dice donde estan
    com = {1: cat % b"/AcroForm 6 0 R", 5: fu, 6: b"<</Fields[]>>"}
    s, pos = bytearray(b"%PDF-1.7\n"), {}
    for n, x in {2: pags, 3: pag(), 4: con}.items():
        pos[n] = len(s)
        s += b"%d 0 obj\n" % n + x + b"\nendobj\n"
    cab, cu = b"", b""
    for n, x in com.items():
        cab += b"%d %d " % (n, len(cu))
        cu += x + b" "
    p7 = len(s)
    s += b"7 0 obj\n<</Type/ObjStm/N %d/First %d/Length %d>>stream\n" % (len(com), len(cab), len(cab + cu)) + cab + cu + b"\nendstream\nendobj\n"
    p8 = len(s)
    en = {**{n: bytes([2]) + (7).to_bytes(4, "big") + bytes([i]) for i, n in enumerate(com)}, 7: b"\1" + p7.to_bytes(4, "big") + b"\0", 8: b"\1" + p8.to_bytes(4, "big") + b"\0"}
    s += b"8 0 obj\n<</Type/XRef/Size 9/W[1 4 1]/Index[%s]/Length %d>>stream\n" % (b" ".join(b"%d 1" % n for n in sorted(en)), 6 * len(en))
    s += b"".join(en[n] for n in sorted(en)) + b"\nendstream\nendobj\n"
    x = len(s)
    s += b"xref\n0 7\n0000000000 65535 f \n" + b"".join(b"%010d 00000 n \n" % pos[n] if n in pos else b"0000000000 65535 f \n" for n in range(1, 7))
    f["hibrido"] = bytes(s) + b"trailer\n<</Size 9/Root 1 0 R/XRefStm %d>>\nstartxref\n%d\n%%%%EOF\n" % (p8, x)
    # como los que se preparan para la web: la ultima tabla esta delante, y la del final es la de antes, sin /Root
    ob = o(b"/AcroForm 6 0 R", _6=b"<</Fields[]>>")
    for vuelta in range(2):
        s, pos = bytearray(b"%PDF-1.7\n"), {}
        for n in (1, 3):
            pos[n] = len(s)
            s += b"%d 0 obj\n" % n + ob[n] + b"\nendobj\n"
        x1 = len(s)
        s += b"xref\n1 1\n%010d 00000 n \n3 1\n%010d 00000 n \n" % (pos[1], pos[3])
        s += b"trailer\n<</Size 7/Root 1 0 R/Prev %010d>>\nstartxref\n0\n%%%%EOF\n" % (x2 if vuelta else 0)
        for n in (2, 4, 5, 6):
            pos[n] = len(s)
            s += b"%d 0 obj\n" % n + ob[n] + b"\nendobj\n"
        x2 = len(s)
        s += b"xref\n0 1\n0000000000 65535 f \n2 1\n%010d 00000 n \n4 3\n%010d 00000 n \n%010d 00000 n \n%010d 00000 n \n" % (pos[2], pos[4], pos[5], pos[6])
    f["para la web"] = bytes(s) + b"trailer\n<</Size 7>>\nstartxref\n%d\n%%%%EOF\n" % x1
    f = {k: (v, 1, 0, (0, 0, 300, 200)) for k, v in f.items()}
    for g in (90, 180, 270, -90, 450):
        f[f"girada {g}"] = reescribe(o(p=b"/Rotate %d" % g)), 1, g % 360, (0, 0, 300, 200)
    f["giro heredado y pagina recortada"] = (reescribe({**o(p=b"/CropBox[20.5 30 280 190]"), 2: b"<</Type/Pages/Kids[3 0 R]/Count 1/Rotate 90>>"}), 1, 90, (20.5, 30, 280, 190))
    f["la caja no empieza en 0 y va al reves"] = (reescribe({**o(), 3: pag(caja=b"[250 -20 -50 180]")}), 1, 0, (-50, -20, 250, 180))
    dos = {**o(b"/AcroForm 6 0 R"), 2: b"<</Type/Pages/Kids[3 0 R 9 0 R]/Count 2>>", 3: pag(b"/Annots 8 0 R"), 6: b"<</Fields[7 0 R]>>", 7: tx, 8: b"[7 0 R]", 9: pag(b"/Annots 8 0 R")}
    f["dos paginas con la misma lista de anotaciones"] = reescribe(dos), 2, 0, (0, 0, 300, 200)
    return f


def firmar_todo():
    g = gente()
    raiz, medio = g["raiz"], g["medio"]
    cad = [medio, raiz]
    ks = {k: p12(g[k], cad) for k in ("rsa2048", "p256", "p384")}
    sal = os.path.join(TMP, "sal.pdf")

    def va(nombre, ent, k, clave="clave", *mas, entrada=None, c=None, cadena=None, raiz_=raiz, **o):
        """Firma, con los binarios de comprobaciones, y mira lo que sale."""
        salidas = []
        for e in [EXE] + ([ASAN] if os.path.exists(ASAN) else []):
            if os.path.exists(sal):
                os.remove(sal)
            cod, j = firmar(ent, sal, k, clave, *mas, exe=e, entrada=entrada)
            salidas.append(cod)
            if not mira(cod == 0 and "firmado" in j and os.path.exists(sal), f"{nombre}: firma", (os.path.basename(e), cod, j)):
                return None
        bien_firmado(nombre, ent, sal, c or g["p256"], cad if cadena is None else cadena, raiz_, **o)
        return j

    def no(nombre, ent, k, frase, clave="clave", *mas, entrada=None, donde=None):
        d = donde or sal
        antes = open(d, "rb").read() if donde and os.path.exists(d) else None
        if not donde and os.path.exists(sal):
            os.remove(sal)
        for e in [EXE] + ([ASAN] if os.path.exists(ASAN) else []):
            cod, j = firmar(ent, d, k, clave, *mas, exe=e, entrada=entrada)
            igual = (open(d, "rb").read() == antes) if antes is not None else not os.path.exists(d)
            mira(cod == 2 and frase in j.get("error", "") and igual, f"no se firma: {nombre}", (os.path.basename(e), cod, j, igual))

    # ---- PDF escritos de muchas maneras; cada uno, con una firma que no se ve, con otra que si y con una tercera encima
    fs = formas()
    for i, (nombre, (d, pag, giro, caja)) in enumerate(fs.items()):
        ent = fich("ent.pdf", d)
        k = ("p256", "rsa2048", "p384")[i % 3]
        antes = dibuja(ent, pag)
        j = va(nombre, ent, ks[k], c=g[k])
        if not j:
            continue
        s = dibuja(sal, pag)
        mal = igual_dibujo(antes, s)
        mira(not mal and s.get("firmas", 1) == antes.get("firmas", 0) + 1, nombre + ": se dibuja igual", (mal, s.get("firmas")))
        if nombre == "campos que ya se llaman Firma":
            mira(j["campo"] == "Firma13", nombre, j["campo"])
        if nombre == "campo que se llama Firma1, en UTF-8 con marca":
            mira(j["campo"] == "Firma2", nombre, j["campo"])
        b = open(sal, "rb").read()
        clasico = b[int(re.findall(rb"startxref\s+(\d+)", b)[-1]):][:4] == b"xref"
        mira(clasico == (d[int(re.findall(rb"startxref\s+(\d+)", d)[-1]):][:4] == b"xref"), nombre + ": la tabla, de la misma clase que la de antes")
        una = fich("una.pdf", b)
        w, h = caja[2] - caja[0], caja[3] - caja[1]
        if giro in (90, 270):
            w, h = h, w
        r = (w * .3, h * .25, w * .9, h * .65)
        j = va(nombre + ", otra visible", una, ks["p256"], "clave", "--pagina", str(pag), "--caja", ",".join("%.2f" % x for x in r), "--motivo", "Conforme", firmas=2)
        if j:
            s = dibuja(sal, pag)
            mal = igual_dibujo(antes, s, (r[0] / w, 1 - r[3] / h, r[2] / w, 1 - r[1] / h))
            mira(not mal and s.get("firmas", 2) == antes.get("firmas", 0) + 2, nombre + ", otra visible: fuera de la caja, igual", (mal, s.get("firmas")))
            va(nombre + ", y la tercera", fich("dos.pdf", open(sal, "rb").read()), ks["rsa2048"], c=g["rsa2048"], firmas=3)
    print(f"  {len(fs)} maneras de escribir el PDF")
    # sobre firmas de otros programas
    for sub, f in ((b"adbe.pkcs7.detached", con_openssl(g["rsa2048"], [medio])), (b"ETSI.CAdES.detached", con_cades(g["p384"], [medio]))):
        for flujo in (False, True):
            va(f"encima de una firma de otro programa, {sub.decode()} {flujo}", fich("ot.pdf", firma(base(flujo, form=True), f, sub, flujo=flujo, en_hueco=True)), ks["p256"], firmas=2)

    # ---- .p12 de todas las clases
    ent = fich("ent.pdf", base())
    c, m = g["p256"], [medio]
    n = 0
    vistos = set()
    tres, aes = pkcs12.PBES.PBESv1SHA1And3KeyTripleDESCBC, pkcs12.PBES.PBESv2SHA256AndAES256CBC
    for clave in ("clave", "contrase\u00f1a \u20ac", "", "x" * 200, "llave \U0001f511", "\u00ed"):
        for q in (None, (tres, hashes.SHA1(), 1), (tres, hashes.SHA256(), 2048), (aes, hashes.SHA256(), 20000), (aes, hashes.SHA384(), 7), (aes, hashes.SHA512(), 5000), (aes, hashes.SHA1(), 1)):
            if clave == "" and q:
                continue
            va(f"cryptography {q and (q[0].name[:12], q[1].name, q[2])} {clave[:12]!r}", ent, p12(c, m, clave, "x.p12", q), clave, cadena=m)
            n += 1
    pk = fich("cad.pem", b"".join(x.pem for x in m))
    for clave in ("clave", "contrase\u00f1a", ""):
        for o in ([], ["-certpbe", "PBE-SHA1-3DES", "-keypbe", "PBE-SHA1-3DES"], ["-certpbe", "AES-256-CBC", "-keypbe", "AES-256-CBC", "-macalg", "sha256"],
                  ["-certpbe", "AES-128-CBC", "-keypbe", "AES-192-CBC", "-macalg", "sha512"], ["-certpbe", "PBE-SHA1-2DES", "-keypbe", "PBE-SHA1-RC2-128"],
                  ["-certpbe", "PBE-SHA1-RC2-40", "-keypbe", "PBE-SHA1-RC2-40", "-macalg", "sha384"], ["-certpbe", "NONE", "-keypbe", "NONE"],
                  ["-certpbe", "DES-EDE3-CBC", "-keypbe", "DES-EDE3-CBC"], ["-noiter", "-nomaciter"], ["-certpbe", "NONE"], ["-keysig"]):
            r = subprocess.run(["openssl", "pkcs12", "-export", "-inkey", c.fclave, "-in", c.fcert, "-certfile", pk, "-passout", "env:CLP12", "-out",
                                os.path.join(TMP, "o.p12"), *o], capture_output=True, env={**os.environ, "CLP12": clave})
            if r.returncode:
                vistos.add(" ".join(o) + ": " + r.stderr.decode("latin1").strip()[-60:])
                continue
            va(f"openssl {' '.join(o)} {clave!r}", ent, os.path.join(TMP, "o.p12"), clave, cadena=m)
            n += 1
    for x in vistos:
        print("  openssl no ha querido:", x)
    print(f"  {n} clases de .p12")
    b = open(p12(c, m, "clave", "x.p12", (aes, hashes.SHA256(), 10)), "rb").read()
    v, a, mac = [x[2] for x in trozos(next(trozos(b))[1])]
    d = next(trozos(next(x for x in trozos(next(trozos(a))[1]) if x[0] == 0xA0)[1]))[1]
    roto = [tlv(4, d[i:i + 300]) for i in range(0, len(d), 300)]
    ber = b"\x30\x80" + v + b"\x30\x80" + oid("2a864886f70d010701") + b"\xa0\x80\x24\x80" + b"".join(roto) + b"\0\0" * 3 + mac + b"\0\0"
    va(".p12 en BER, a trozos", ent, fich("ber.p12", ber), cadena=m)
    # la contrasena por la entrada
    k = p12(c, m, "contrase\u00f1a", "x.p12")
    u = "contrase\u00f1a".encode()
    for nombre, x in (("sin fin de linea", u), ("LF", u + b"\n"), ("CRLF, y mas lineas", u + b"\r\notra\r\n"), ("con marca", b"\xef\xbb\xbf" + u + b"\r\n")):
        va("contrasena por la entrada, " + nombre, ent, k, None, entrada=x, cadena=m)
    # varios dentro: el que toca es el de la clave, y de dos con la misma clave, el que acaba mas tarde
    j = va("con certificados que no tienen que ver", ent, p12(c, [certifica("Otro"), medio, raiz, g["p384"]], nombre="x.p12"))
    # nombres de todas clases
    for cn in ("Jos\u00e9 \u00d1and\u00fa (pruebas) \\ 100%", "\u0141ukasz \u20ac", "\u5f20\u4f1f", "N" * 64, "A B " * 15):
        x = certifica(cn, medio, clase="p256")
        j = va(f"nombre {cn[:14]!r}", ent, p12(x, m, nombre="x.p12"), "clave", "--pagina", "1", "--caja", "10,10,200,100", c=x, cadena=m)
        if j:
            raro = any(ord(z) not in range(256) and z != "\u20ac" for z in cn)
            mira(any("letra" in y for y in j["avisos"]) == raro, f"nombre {cn[:14]!r}: aviso", j["avisos"])
            js = comprueba(sal)[1]
            mira(js[0]["nombre_declarado"] == cn, f"nombre {cn[:14]!r}: /Name", js[0]["nombre_declarado"])
    j = va("motivo y lugar", ent, ks["p256"], "clave", "--motivo", "Aprobaci\u00f3n (s\u00ed) \\ /ByteRange [0 1 2 3]", "--lugar", "Logro\u00f1o (La Rioja)")
    js = comprueba(sal)[1]
    mira(js[0]["motivo_declarado"] == "Aprobaci\u00f3n (s\u00ed) \\ /ByteRange [0 1 2 3]" and js[0]["lugar_declarado"] == "Logro\u00f1o (La Rioja)", "motivo y lugar", js)
    raro = "\u00f1\u20ac\u65e5\u672c\U0001f600"                      # letras que no caben en ninguna pagina de codigos de Windows
    j = va("motivo y lugar con letras de todas partes", ent, ks["p256"], "clave", "--motivo", raro, "--lugar", raro[::-1])
    js = comprueba(sal)[1]
    mira(js[0]["motivo_declarado"] == raro and js[0]["lugar_declarado"] == raro[::-1] and b"/Reason<FEFF00F120AC65E5672CD83DDE00>" in open(sal, "rb").read(),
         "motivo y lugar con letras de todas partes", js)
    en, s2, k2 = (os.path.join(TMP, x + raro + "." + y) for x, y in (("e", "pdf"), ("s", "pdf"), ("k", "p12")))
    shutil.copy(ent, en)
    shutil.copy(ks["p256"], k2)
    for e in [EXE] + ([ASAN] if os.path.exists(ASAN) else []):
        if os.path.exists(s2):
            os.remove(s2)
        cod, j = firmar(en, s2, k2, exe=e)
        mira(cod == 0 and j["firmado"] == s2 and comprueba(s2, exe=e)[0] == 0, "nombres de fichero con letras de todas partes", (cod, j))
    va("con otro bien puesto", ent, ks["p256"], "clave", "--pagina", "01", "--caja", "10,10,200,100")
    for h in (g["p256"], certifica("Hoja p384", medio, clase="p384")):       # el certificado, con el punto comprimido
        x = comprime(h, medio)
        va(f"certificado con el punto comprimido, {h.clave.key_size}", ent, fich("x.p12", cambia_cert(open(p12(h, (), "", "y.p12"), "rb").read(), h.der, x.der)), "", c=x, cadena=[], raiz_=None)
    t = re.search(rb"/M\(D:(\d{14})([+-])(\d\d)'(\d\d)'\)", open(sal, "rb").read())
    z = datetime.timedelta(hours=int(t[3]), minutes=int(t[4])) * (1 if t[2] == b"+" else -1)
    aqui = datetime.datetime.strptime(t[1].decode(), "%Y%m%d%H%M%S").replace(tzinfo=datetime.timezone(z))
    ya = datetime.datetime.now().astimezone()
    mira(abs((ya - aqui).total_seconds()) < 60 and ya.utcoffset() == z, "/M: la hora de aqui", (t[0], ya))
    corta = certifica("Sin cadena", medio, clase="p256")
    if os.path.exists(sal):
        os.remove(sal)
    cod, j = firmar(ent, sal, p12(corta, nombre="x.p12"))
    mira(cod == 0 and j["certificados"] == 1 and any("cadena" in x for x in j["avisos"]), "sin la cadena, avisa", (cod, j))

    # ---- lo que no se firma, y entonces no queda fichero
    no("contrasena mala", ent, ks["p256"], "contrasena no es esa", "claves")
    no("contrasena vacia", ent, ks["p256"], "contrasena no es esa", None, entrada=b"\n")
    no("contrasena sin acentos", ent, p12(c, m, "contrase\u00f1a", "x.p12"), "contrasena no es esa", "contrasena")
    no("contrasena enorme", ent, ks["p256"], "demasiado larga", None, entrada=b"a" * 5000)
    no("contrasena en la orden", ent, ks["p256"], "no se da aqui", "clave", "--clave", "clave")
    no("un .p12 que no lo es", ent, c.fcert, "no es un .p12")
    no("un .p12 que no existe", ent, os.path.join(TMP, "nada.p12"), "no se puede leer")
    x = bytearray(open(ks["p256"], "rb").read())
    x[len(x) // 2] ^= 1
    no(".p12 alterado", ent, fich("x.p12", bytes(x)), "alterado")
    for nombre, o, frase in (("sin MAC", ["-nomac"], "MAC"), ("sin clave", ["-nokeys"], "ninguna clave")):
        subprocess.run(["openssl", "pkcs12", "-export", "-inkey", c.fclave, "-in", c.fcert, "-passout", "pass:clave", "-out", os.path.join(TMP, "o.p12"), *o], capture_output=True)
        no(".p12 " + nombre, ent, os.path.join(TMP, "o.p12"), frase)
    no("clave sin su certificado", ent, fich("x.p12", cambia_cert(open(p12(c, (), "", "y.p12"), "rb").read(), c.der, g["p384"].der)), "no esta el certificado", "")
    no("certificado caducado", ent, p12(certifica("Viejo", medio, clase="p256", desde=AHORA - 90 * DIA, hasta=AHORA - DIA), m, nombre="x.p12"), "en fecha")
    no("certificado que aun no vale", ent, p12(certifica("Futuro", medio, clase="p256", desde=AHORA + DIA), m, nombre="x.p12"), "en fecha")
    no("certificado que no es para firmar", ent, p12(certifica("Cifra", medio, clase="p256", uso="k"), m, nombre="x.p12"), "keyUsage")
    for u, usos in (("web", [ExtendedKeyUsageOID.SERVER_AUTH]), ("sellos", [ExtendedKeyUsageOID.TIME_STAMPING])):
        no("certificado solo para " + u, ent, p12(certifica("De " + u, medio, clase="p256", eku=usos), m, nombre="x.p12"), "extKeyUsage")
    va("certificado para correo y web", ent, p12(certifica("De correo", medio, clase="p256", eku=[ExtendedKeyUsageOID.SERVER_AUTH, ExtendedKeyUsageOID.EMAIL_PROTECTION]), m, nombre="x.p12"),
       c=list(CLAVES.values())[-1], cadena=m)
    no("RSA de 1024", ent, p12(certifica("Debil", medio, clase="rsa1024"), m, nombre="x.p12"), "debil")
    no("P-521", ent, p12(certifica("P521", medio, clase="p521"), m, nombre="x.p12"), "no es de las que se manejan")
    no("la salida ya existe", ent, ks["p256"], "ya existe", donde=fich("ya.pdf", b"lo de antes"))
    no("la salida es la entrada", ent, ks["p256"], "ya existe", donde=ent)
    no("la salida, en una carpeta que no existe", ent, ks["p256"], "no se puede escribir", donde=os.path.join(TMP, "nada", "x.pdf"))
    no("la entrada no existe", os.path.join(TMP, "nada.pdf"), ks["p256"], "no se puede leer")
    no("la entrada no es un PDF", fich("no.pdf", b"hola\n" * 99), ks["p256"], "tabla")
    for o, frase in ((("--pagina", "2", "--caja", "1,1,100,100"), "no tiene esa pagina"), (("--pagina", "1", "--caja", "10,10,301,100"), "se sale"),
                     (("--pagina", "1", "--caja", "10,10,30,20"), "pequena"), (("--pagina", "1"), "van juntas"), (("--caja", "1,1,100,100"), "van juntas"),
                     (("--pagina", "0", "--caja", "1,1,100,100"), "van juntas"), (("--pagina", "1x", "--caja", "1,1,100,100"), "van juntas"),
                     (("--pagina", "", "--caja", "1,1,100,100"), "van juntas"), (("--pagina", "+1", "--caja", "1,1,100,100"), "van juntas"),
                     (("--pagina", "1 2", "--caja", "1,1,100,100"), "van juntas"), (("--pagina", "4294967297", "--caja", "1,1,100,100"), "no tiene esa pagina"),
                     (("--pagina", "99999999999999999999", "--caja", "1,1,100,100"), "van juntas"), (("--pagina", "1", "--caja", "1,1,100,100,"), "cuatro numeros"), (("--pagina", "1", "--caja", "100,1,1,100"), "cuatro numeros"),
                     (("--pagina", "1", "--caja", "1,1,100"), "cuatro numeros"), (("--pagina", "1", "--caja", "1,1,100,1e2"), "cuatro numeros"),
                     (("--motivo",), "ultima opcion"), (("otro",), "sobran")):
        no(" ".join(o), ent, ks["p256"], frase, "clave", *o)
    cif = b"/Info 10 0 R/Encrypt<</Filter/Standard/V 1/R 2/P -4/O<%s>/U<%s>>>/ID[<00><00>]" % (b"11" * 32, b"22" * 32)
    b = base()
    p = b.rindex(b"/Info 10 0 R>>")
    no("PDF cifrado", fich("cif.pdf", b[:p] + cif + b[p + 12:]), ks["p256"], "cifrado")
    no("tabla rota", fich("rota.pdf", base().replace(b"startxref\n", b"startxref\n9")), ks["p256"], "tabla")
    b = base()
    p = b.index(b"\n4 0 obj") + 1
    b = fich("rota.pdf", b.replace(b"%010d 00000 n" % p, b"%010d 00000 n" % (p + 3)))
    if os.path.exists(sal):
        os.remove(sal)
    cod, j = firmar(b, sal, ks["p256"])
    mira(cod == 0 and any("tabla" in y for y in j["avisos"]), "la tabla miente en un objeto: firma y avisa", (cod, j))
    for nombre, d, avisa in (("campos sin formulario", base(form=True).replace(b"/AcroForm 6 0 R", b" " * 15), True), ("con formulario", base(form=True), False), ("sin campos", base(), False)):
        if os.path.exists(sal):
            os.remove(sal)
        cod, j = firmar(fich("suelto.pdf", d), sal, p12(c, cad, nombre="x.p12"))
        mira(cod == 0 and any("ningun formulario" in y for y in j["avisos"]) == avisa, f"{nombre}: aviso", (cod, j))
    ref = b"/Reference[<</Type/SigRef/TransformMethod/DocMDP/TransformParams<</Type/TransformParams/V/1.2/P %d>>>>]"
    f = con_openssl(g["p384"], m)
    for nivel in (1, 2, 3):
        x = fich("cert.pdf", firma(base(), f, extra=ref % nivel))
        if nivel == 1:
            no("certificado sin permiso para nada", x, ks["p256"], "quien certifico")
            continue
        if os.path.exists(sal):
            os.remove(sal)
        cod, j = firmar(x, sal, ks["p256"])
        mira(cod == 0 and any("certificado" in y for y in j["avisos"]), f"certificado, nivel {nivel}: firma y avisa", (cod, j))
        mira(comprueba(sal)[0] == 0, f"certificado, nivel {nivel}: comprueba", comprueba(sal))


def cambia_cert(d, viejo, nuevo):
    """El .p12 sin cifrar d, con otro certificado y su MAC rehecho."""
    v, a, mac = [x[2] for x in trozos(next(trozos(d))[1])]

    def otra(x):
        return b"".join(z if z != tlv(4, viejo) else tlv(4, nuevo) for z in [z for *_, z in trozos(x)]) if any(z == tlv(4, viejo) for *_, z in trozos(x)) \
            else b"".join(tlv(t, otra(c)) if t & 32 else tlv(4, otra(c)) if t == 4 and viejo in c else z for t, c, z in trozos(x))
    dentro = otra(next(trozos(next(x for x in trozos(next(trozos(a))[1]) if x[0] == 0xA0)[1]))[1])
    m = list(trozos(next(trozos(mac))[1]))
    al = next(k for k, o in OID_RESUMEN.items() if oid(o) in m[0][2])
    vueltas = int.from_bytes(m[2][1], "big") if len(m) > 2 else 1
    for pw in (b"\0\0", b""):
        h = lambda x: hmac.new(kdf12(al, 3, pw, m[1][1], vueltas, hashlib.new(al).digest_size), x, al).digest()
        if h(next(trozos(next(x for x in trozos(next(trozos(a))[1]) if x[0] == 0xA0)[1]))[1]) in mac:
            mac = mac.replace(h(next(trozos(next(x for x in trozos(next(trozos(a))[1]) if x[0] == 0xA0)[1]))[1]), h(dentro))
            return tlv(0x30, v, tlv(0x30, oid("2a864886f70d010701"), tlv(0xA0, tlv(4, dentro))), mac)
    raise ValueError("no sale el MAC")


def firmar_reales(cuantos):
    """Firma PDF de verdad, los de las carpetas de REALES (separadas por ;), y mira que sigan igual."""
    carpetas = [x for x in os.environ.get("REALES", "").split(";") if x]
    if not carpetas:
        print("  falta REALES: no se hace")
        return
    todos = sorted(os.path.join(d, x) for c in carpetas for d, _, fs in os.walk(c) for x in fs if x.lower().endswith(".pdf"))
    todos = random.Random(6).sample(todos, len(todos))
    g = gente()
    ks = {k: p12(g[k], [g["medio"], g["raiz"]]) for k in ("rsa2048", "p256")}
    cuenta, por = {"firmados": 0}, {}
    sal = os.path.join(TMP, "sal.pdf")
    for ent in todos:
        if cuenta["firmados"] >= cuantos:
            break
        k = ("p256", "rsa2048")[cuenta["firmados"] % 2]
        vis = cuenta["firmados"] % 3 == 0
        if os.path.exists(sal):
            os.remove(sal)
        n = os.path.basename(ent)
        cod, j = firmar(ent, sal, ks[k], "clave", *(("--pagina", "1", "--caja", "5,5,125,65") if vis else ()))
        if cod == 2 and "error" in j and "salida" not in j and not os.path.exists(sal):
            por.setdefault(j["error"], []).append(n)
            continue
        if not mira(cod == 0, f"{n}: firma", (cod, j)):
            continue
        cuenta["firmados"] += 1
        antes = comprueba(ent)[1]
        antes = {x["cubre"]["bytes"]: x["integra"] for x in antes if "firma" in x}
        a, b = open(ent, "rb").read(), open(sal, "rb").read()
        mira(b[:len(a)] == a, f"{n}: los bytes de antes, intactos")
        cod, js = comprueba(sal, junta(g["raiz"]))
        u = js[-1]
        mira(u.get("integra") is True and u["cubre"]["todo"] and u["cadena"]["estado"].startswith("llega") and len(js) == len(antes) + 1, f"{n}: comprueba", js)
        for x in js[:-1]:
            mira(x["integra"] == antes[x["cubre"]["bytes"]], f"{n}: la firma que habia", x)
            cuenta["con firmas de antes"] = cuenta.get("con firmas de antes", 0) + 1
        der, dat = contenido_de(b, -1)
        r = openssl("cms", "-verify", "-binary", "-inform", "DER", "-in", fich("fi.der", der), "-content", fich("fi.bin", dat), "-CAfile", junta(g["raiz"]),
                    "-purpose", "any", "-out", os.path.join(TMP, "nada"))
        mira(r.returncode == 0, f"{n}: openssl", r.stderr.decode("latin1"))
        x, y = dibuja(ent), dibuja(sal)
        if vis:                                            # lo de dentro de la caja cambia, y su sitio depende de la pagina: se mira en las otras
            cuenta["visibles"] = cuenta.get("visibles", 0) + 1
            mira(all((x[q] is None) == (y[q] is None) for q in lectores()), f"{n}: se dibuja", "")
        else:
            mal = igual_dibujo(x, y)
            mira(not mal, f"{n}: se dibuja igual", mal)
        # y otra encima: la nuestra sigue integra, y lo de detras se reconoce
        dos = os.path.join(TMP, "dos.pdf")
        if os.path.exists(dos):
            os.remove(dos)
        cod, j = firmar(sal, dos, ks["p256"])
        if mira(cod == 0, f"{n}: otra encima", (cod, j)):
            cod, js = comprueba(dos)
            x = js[-2]
            mira(js[-1].get("integra") is True and x["integra"] is True and x["detras"] == "otra firma", f"{n}: la de antes, con otra encima", (x.get("detras"), x.get("cambios")))
    print(" ", cuenta)
    for x, ns in sorted(por.items(), key=lambda x: -len(x[1])):
        print(f"  no se firman {len(ns):3}: {x}   p. ej. {', '.join(ns[:4])}")


# ------------------------------------------------------------------ mutaciones
def mutar(cuantas, desde=0):
    g = gente()
    m = [g["medio"]]
    semillas = []
    for i, (cms, sub) in enumerate((
            (con_cades(g["p256"], m), b"ETSI.CAdES.detached"), (con_openssl(g["rsa2048"], m), b"adbe.pkcs7.detached"),
            (con_openssl(g["rsa2048"], m, extra=("-keyopt", "rsa_padding_mode:pss")), b"adbe.pkcs7.detached"),
            (lambda d: en_ber(con_openssl(g["p384"], m)(d)), b"adbe.pkcs7.detached"),
            (lambda d: con_openssl(g["p256"], m, dentro=True, extra=("-stream",))(hashlib.sha1(d).digest()), b"adbe.pkcs7.sha1"))):
        for flujo in (False, True):
            d = firma(base(flujo, form=i % 2 == 0), cms, sub, flujo=flujo, hueco=7000)
            semillas.append(d)
            semillas.append(firma(d, con_openssl(g["p256"], m), flujo=flujo, visible=True, hueco=7000))
    fr = junta(g["raiz"])
    exes = [UB] + ([ASAN] if os.path.exists(ASAN) else [])
    os.makedirs(MALOS, exist_ok=True)

    def una(i):
        r = random.Random(1000 + i)
        sana = r.choice(semillas)
        d = bytearray(sana)
        zonas = [(x.start() + 11, x.start() + 11 + 5000) for x in re.finditer(rb"/Contents <", bytes(d))]
        for _ in range(r.choice((1, 1, 2, 3, 8, 30))):
            que = r.random()
            if que < 0.55 and zonas:                       # el DER: un byte entero, o su largo
                a, b = r.choice(zonas)
                p = a + 2 * r.randrange((min(b, len(d) - 2) - a) // 2 if r.random() < .5 else 60)
                d[p:p + 2] = b"%02x" % r.choice((0, 1, 0x80, 0x7F, 0xFF, 0x30, 0x31, 0x84, r.randrange(256)))
            elif que < 0.7:                                # un numero
                ns = list(re.finditer(rb"\d+", bytes(d[:200000])))
                x = r.choice(ns)
                if x.end() - x.start() < 25:
                    v = str(r.choice((0, 1, 2 ** 31 - 1, 2 ** 31, 2 ** 32, 2 ** 63 - 1, 10 ** 15, r.randrange(20000), -1))).encode()
                    d[x.start():x.end()] = v
            elif que < 0.85:
                d[r.randrange(len(d))] = r.randrange(256)
            elif que < 0.93:
                a = r.randrange(len(d))
                del d[a:a + r.choice((1, 2, 10, 200))]
            else:
                a, b = r.randrange(len(d)), r.randrange(len(d))
                d[a:a] = d[b:b + r.choice((1, 10, 300))]
        ruta = os.path.join(TMP, f"m{i}.pdf")
        with open(ruta, "wb") as f:
            f.write(d)
        mal = None
        salidas = []
        for e in exes:
            try:
                p = subprocess.run([e, "comprueba", ruta, "--raices", fr], capture_output=True, timeout=100)
                salidas.append((p.returncode, p.stdout))
                if p.returncode not in (0, 1, 2) or b"Sanitizer" in p.stderr or b"runtime error" in p.stderr:
                    mal = (os.path.basename(e), p.returncode, p.stderr[-600:])
                else:
                    [json.loads(x) for x in p.stdout.decode("utf-8").splitlines()]
            except (subprocess.TimeoutExpired, ValueError) as x:
                mal = (os.path.basename(e), str(x)[:300])
        if not mal and len({s for s in salidas}) > 1:
            mal = ("no dicen lo mismo", salidas)
        if not mal and salidas[0][0] == 0 and re.sub(rb"/Contents <[^>]*>", b"", bytes(d)) != re.sub(rb"/Contents <[^>]*>", b"", sana):
            mal = ("ha cambiado algo firmado, y no lo dice", salidas[0])
        if mal:
            shutil.copy(ruta, os.path.join(MALOS, f"firma{i}.pdf"))
        os.remove(ruta)
        return i, mal, salidas[0][0] if salidas else None
    cuenta = {}
    with ThreadPoolExecutor(4) as e:
        for i, mal, cod in e.map(una, range(desde, desde + cuantas)):
            cuenta[cod] = cuenta.get(cod, 0) + 1
            mira(mal is None, f"mutacion {i}", mal)
    print(f"  {cuantas} mutaciones con {', '.join(os.path.basename(e) for e in exes)}; codigos de salida: {cuenta}")


def con_mac(dentro, clave=""):
    """Un .p12 con ese contenido y el MAC que le toca."""
    sal = b"salsalsa"
    k = kdf12("sha256", 3, clave.encode("utf-16-be") + b"\0\0", sal, 1, 32)
    al = tlv(0x30, oid(OID_RESUMEN["sha256"]), b"\5\0")
    return tlv(0x30, b"\2\1\3", tlv(0x30, oid("2a864886f70d010701"), tlv(0xA0, tlv(4, dentro))),
               tlv(0x30, tlv(0x30, al, tlv(4, hmac.new(k, dentro, "sha256").digest())), tlv(4, sal)))


def mutar_firma(cuantas, desde=0):
    """La orden firma con el PDF, el .p12 o lo de dentro del .p12 estropeados. Si aun asi firma, lo firmado tiene que ser bueno."""
    g = gente()
    m = [g["medio"], g["raiz"]]
    dentro = []
    for c in (g["p256"], g["rsa2048"]):
        for clave, d in (("", open(p12(c, m, "", "x.p12"), "rb").read()),
                         ("clave", open(p12(c, m, "clave", "x.p12", (pkcs12.PBES.PBESv2SHA256AndAES256CBC, hashes.SHA256(), 3)), "rb").read()),
                         ("clave", open(p12(c, m, "clave", "x.p12", (pkcs12.PBES.PBESv1SHA1And3KeyTripleDESCBC, hashes.SHA1(), 3)), "rb").read())):
            a = next(trozos([x[2] for x in trozos(next(trozos(d))[1])][1]))[1]
            dentro.append((clave, next(trozos(next(x for x in trozos(a) if x[0] == 0xA0)[1]))[1]))
    pdfs = [d for d, *_ in formas().values()]
    pdfs += [firma(base(True, form=True), con_cades(g["p256"], m), b"ETSI.CAdES.detached", flujo=True, hueco=7000)]
    exes = [UB] + ([ASAN] if os.path.exists(ASAN) else [])
    os.makedirs(MALOS, exist_ok=True)
    fr = junta(g["raiz"])

    def estropea(r, d, binario):
        d = bytearray(d)
        for _ in range(r.choice((1, 1, 1, 2, 3, 10))):
            q = r.random()
            if not binario and q < .5:                                 # un numero del PDF
                x = r.choice(list(re.finditer(rb"\d+", bytes(d))) or [None])
                if x:
                    d[x.start():x.end()] = str(r.choice((0, 1, 3, 2 ** 31, 2 ** 32, 2 ** 63 - 1, 8388607, r.randrange(1000), -1))).encode()
            elif q < .8:
                d[r.randrange(len(d))] = r.choice((0, 1, 0x80, 0x7F, 0xFF, 0x30, 4, 2, 0x84, r.randrange(256)))
            elif q < .9:
                a = r.randrange(len(d))
                del d[a:a + r.choice((1, 2, 10, 200))]
            else:
                a, b = r.randrange(len(d)), r.randrange(len(d))
                d[a:a] = d[b:b + r.choice((1, 10, 300))]
        return bytes(d)

    def una(i):
        r = random.Random(5000 + i)
        clave, den = r.choice(dentro)
        pdf, que = r.choice(pdfs), r.randrange(3)
        if que == 0:
            pdf = estropea(r, pdf, False)
        k = con_mac(estropea(r, den, True) if que == 1 else den, clave)
        if que == 2:
            k = estropea(r, k, True)
        rutas = [fich(f"n{i}.{x}", d) for x, d in (("pdf", pdf), ("p12", k))]
        sal = os.path.join(TMP, f"n{i}s.pdf")
        mal, cods = None, []
        for e in exes:
            if os.path.exists(sal):
                os.remove(sal)
            try:
                cod, j = firmar(rutas[0], sal, rutas[1], clave, *(("--pagina", "1", "--caja", "10,10,150,90") if i % 2 else ()), exe=e)
            except subprocess.TimeoutExpired:
                mal = (os.path.basename(e), "no acaba")
                break
            cods.append(cod)
            if cod not in (0, 2) or "salida" in j or (cod == 0) != os.path.exists(sal):
                mal = (os.path.basename(e), cod, j)
        if not mal and len(set(cods)) > 1:
            mal = ("no dicen lo mismo", cods)
        if not mal and cods[0] == 0:
            s = open(sal, "rb").read()
            cod, js = comprueba(sal, fr)
            u = js[-1]
            if s[:len(pdf)] != pdf or u.get("integra") is not True or not u["cubre"]["todo"] or not u["cadena"]["estado"].startswith("llega"):
                if not (que and u.get("integra") is True and u["cubre"]["todo"]):       # con el .p12 estropeado puede faltar la cadena
                    mal = ("firma, y no es buena", cod, js)
        for x in rutas + [sal]:
            if os.path.exists(x):
                if mal:
                    shutil.copy(x, MALOS)
                os.remove(x)
        return i, mal, (("el PDF", "el .p12 por dentro", "el .p12")[que], cods[0] if cods else None)
    cuenta = {}
    with ThreadPoolExecutor(4) as e:
        for i, mal, x in e.map(una, range(desde, desde + cuantas)):
            cuenta[x] = cuenta.get(x, 0) + 1
            mira(mal is None, f"mutacion de firmar {i}", mal)
    print(f"  {cuantas} mutaciones; estropeado y codigo de salida: {cuenta}")


def main():
    global TMP, EXE
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("cual", nargs="*")
    p.add_argument("--n", type=int, default=3000)
    p.add_argument("--desde", type=int, default=0, help="mutar: la primera")
    p.add_argument("--paso", type=int, default=4, help="alterados: uno de cada tantos bytes")
    p.add_argument("--exe", default=UB)
    a = p.parse_args()
    EXE = os.path.abspath(a.exe)
    todas = {"vectores": vectores, "algoritmos": algoritmos, "cadenas": cadenas, "alterados": lambda: alterados(a.paso), "cambios": cambios,
             "trampas": trampas, "raros": raros, "firmar": firmar_todo, "reales": reales, "firmar_reales": lambda: firmar_reales(min(a.n, 200)), "mutar": lambda: mutar(a.n, a.desde), "mutar_firma": lambda: mutar_firma(a.n, a.desde)}
    TMP = tempfile.mkdtemp(prefix="firmas_")
    try:
        for c in a.cual or [x for x in todas if not x.startswith("mutar")]:
            antes, mal = hechas, len(fallos)
            print(c)
            todas[c]()
            print(f"  {hechas - antes} comprobaciones, {len(fallos) - mal} mal")
    finally:
        shutil.rmtree(TMP, ignore_errors=True)
    print("todo bien" if not fallos else f"{len(fallos)} FALLOS")
    return 1 if fallos else 0


if __name__ == "__main__":
    sys.exit(main())

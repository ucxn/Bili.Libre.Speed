"""改清单、重新压缩、对齐并签名 APK。由 release.yml 调用。"""
import os
import re
import shutil
import struct
import subprocess
import tempfile
import time
import zipfile
from pathlib import Path


def patch_manifest(raw: bytes) -> bytes:
    b = bytearray(raw)
    t, h, s = struct.unpack_from("<HHI", b, 0)
    assert t == 3 and h == 8 and s == len(b), "invalid AXML header"
    off, ext_idx, cat_idx, strs, ext_hits, cat_hits = h, -1, -1, [], 0, 0
    while off < s:
        ct, ch, cs = struct.unpack_from("<HHI", b, off)
        assert cs + 1 > ch > 7 and off + cs < s + 1, "corrupt AXML chunk"
        if ct == 0x0001 and not strs:
            cnt, _, flg, sstart = struct.unpack_from("<4I", b, off + 8)
            utf8 = flg & 0x100
            for i in range(cnt):
                p = off + sstart + struct.unpack_from("<I", b, off + ch + i * 4)[0]
                if utf8:
                    for _ in range(2):
                        n = b[p]
                        p += 1
                        if n & 0x80:
                            n = ((n & 0x7F) << 8) | b[p]
                            p += 1
                    strs.append(bytes(b[p:p + n]).decode("utf-8", "replace"))
                else:
                    n = struct.unpack_from("<H", b, p)[0]
                    p += 2
                    if n & 0x8000:
                        n = ((n & 0x7FFF) << 16) | struct.unpack_from("<H", b, p)[0]
                        p += 2
                    strs.append(bytes(b[p:p + n * 2]).decode("utf-16le", "replace"))
        elif ct == 0x0180:
            ids = struct.unpack_from(f"<{(cs - ch) // 4}I", b, off + ch)
            if 0x010104EA in ids:
                ext_idx = ids.index(0x010104EA)
            if 0x01010545 in ids:
                cat_idx = ids.index(0x01010545)
        elif ct == 0x0102:
            name, astart, asize, acnt = struct.unpack_from("<iHHH", b, off + ch + 4)
            if -1 < name < len(strs) and strs[name] == "application":
                base = off + ch + astart
                for i in range(acnt):
                    ao = base + i * asize
                    aname, _, _, _, atype, adata = struct.unpack_from("<iiHBBI", b, ao + 4)
                    if aname == ext_idx:
                        assert atype == 0x12 and adata == 0, f"unexpected extractNativeLibs: type={atype:#x} data={adata:#x}"
                        struct.pack_into("<I", b, ao + 16, 0xFFFFFFFF)
                        ext_hits += 1
                    elif aname == cat_idx:
                        assert atype == 0x10 and adata == 2, f"unexpected appCategory: type={atype:#x} data={adata:#x}"
                        struct.pack_into("<I", b, ao + 16, 0)
                        cat_hits += 1
        off += cs
    assert ext_hits == 1, f"expected 1 extractNativeLibs attribute on <application>, found {ext_hits}"
    assert cat_hits == 1, f"expected 1 appCategory attribute on <application>, found {cat_hits}"
    return bytes(b)


is_release = os.environ.get("IS_RELEASE") == "true"
version = os.environ["ARTIFACT_VERSION"]
ect = os.environ.get("ECT_EXE")

build_tools = max(
    (p for p in (Path(os.environ["ANDROID_HOME"]) / "build-tools").iterdir() if p.is_dir()),
    key=lambda p: [int(x) if x.isdigit() else x for x in re.split(r"(\d+)", p.name)],
)
is_win = os.name == "nt"
zipalign = build_tools / ("zipalign.exe" if is_win else "zipalign")
apksigner = ["cmd", "/c", build_tools / "apksigner.bat"] if is_win else [build_tools / "apksigner"]

SIGNATURE = re.compile(r"META-INF/(MANIFEST\.MF|[^/]+\.(SF|RSA|DSA|EC))", re.I)


def run(*cmd, **options):
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, **options)


def entries(apk):
    """除旧签名外的条目：(名字, 内容, 是否压缩)。清单在这里改。"""
    with zipfile.ZipFile(apk) as z:
        for info in z.infolist():
            name = info.filename
            if info.is_dir() or SIGNATURE.fullmatch(name):
                continue
            data = z.read(info)
            if name == "AndroidManifest.xml":
                data = patch_manifest(data)
            deflate = (name.startswith("lib/") and name.endswith(".so")) or (
                info.compress_type != zipfile.ZIP_STORED and name != "resources.arsc"
            )
            yield name, data, deflate


def add(z, name, data, method):
    info = zipfile.ZipInfo(name, date_time=(2020, 1, 1, 0, 0, 0))
    info.compress_type = method
    z.writestr(info, data)


smaller = {}  # 原图 -> 压过的图，各 ABI 共用


def optimize_images(blobs, folder):
    todo = {}
    for data in blobs:
        ext = (
            ".png" if data.startswith(b"\x89PNG\r\n\x1a\n")
            else ".jpg" if data.startswith(b"\xff\xd8\xff")
            else None
        )
        if ext and data not in smaller and data not in todo:
            folder.mkdir(exist_ok=True)
            todo[data] = folder / f"{len(todo):05d}{ext}"
            todo[data].write_bytes(data)
    if todo:
        run(ect, "-9", "-recurse", "-strip", "-progressive", "--mt-file", folder)
        for data, path in todo.items():
            smaller[data] = min(data, path.read_bytes(), key=len)


def pack_ect(items, work, out):
    stored = []
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=1) as z:
        for name, data, deflate in items:
            if deflate:
                add(z, name, data, zipfile.ZIP_DEFLATED)
            else:
                stored.append((name, data, name.lower().endswith(".9.png")))
    run(ect, "-9" if is_release else "-3", "-zip", "--mt-deflate", out)
    if is_release:
        optimize_images([data for _, data, nine in stored if not nine], work / "imgs")
    with zipfile.ZipFile(out, "a") as z:
        for name, data, nine in stored:
            add(z, name, data if nine else smaller.get(data, data), zipfile.ZIP_STORED)


def pack_7z(items, work, out):
    root = work / "files"
    groups = {True: [], False: []}
    for name, data, deflate in items:
        path = root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        groups[deflate].append(name)
    for deflate, options in (
        (True, ["-mm=Deflate", "-mx=9", "-mfb=258", "-mpass=15", "-mmt=on"]),
        (False, ["-mx=0"]),
    ):
        if groups[deflate]:
            listing = work / f"deflate-{deflate}.lst"
            listing.write_text("\n".join(groups[deflate]) + "\n", encoding="utf-8")
            run("7z", "a", "-tzip", *options, "-scsUTF-8", out, f"@{listing}", cwd=root)


def sign(aligned, dst):
    run(
        *apksigner, "sign",
        "--ks", "android/app/key.jks",
        "--ks-key-alias", os.environ["KEY_ALIAS"],
        "--ks-pass", "env:KEYSTORE_PASSWORD",
        "--key-pass", "env:KEY_PASSWORD",
        "--v1-signing-enabled", "true",
        "--v2-signing-enabled", "true",
        "--v3-signing-enabled", "true",
        "--v4-signing-enabled", "false",
        "--out", dst,
        aligned,
    )
    run(*apksigner, "verify", dst)


apks = sorted(Path("build/app/outputs/flutter-apk").glob("app-*-release.apk"))
if not apks:
    raise SystemExit("No built APKs found")

if is_release:
    # 完整包：原样拷出，只做校验
    full = f"PiliBro_android_{version}_arm64-full.apk"
    shutil.copy2("build/app/outputs/flutter-apk/app-arm64-v8a-release.apk", full)
    run(zipalign, "-c", "-P", "16", "4", full)
    run(*apksigner, "verify", full)

pack = pack_ect if ect else pack_7z
for src in apks:
    started = time.time()
    abi = src.name.removeprefix("app-").removesuffix("-release.apk")
    dst = Path(f"PiliBro_android_{version}_{abi}.apk")
    with tempfile.TemporaryDirectory(dir=os.environ.get("RUNNER_TEMP"), prefix="apk_") as tmp:
        work = Path(tmp)
        repacked, aligned = work / "repacked.zip", work / "aligned.apk"
        pack(entries(src), work, repacked)
        run(zipalign, "-f", "4", repacked, aligned)
        run(zipalign, "-c", "4", aligned)
        sign(aligned, dst)
    print(f"[{abi}] {time.time() - started:.1f}s | {src.stat().st_size:,} -> {dst.stat().st_size:,} bytes")
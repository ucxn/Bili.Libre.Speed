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
    """extractNativeLibs 改为 true，appCategory 改为 game。这两个属性只有 <application> 有。"""
    b = bytearray(raw)
    off = 8
    while off < len(b):
        kind, head, size = struct.unpack_from("<HHI", b, off)
        if kind == 0x0180:  # 资源 ID 表：下标就是属性名编号
            ids = struct.unpack_from(f"<{(size - head) // 4}I", b, off + head)
            patch = {ids.index(0x010104EA): 0xFFFFFFFF, ids.index(0x01010545): 0}
        elif kind == 0x0102:  # 开始标签
            start, step, count = struct.unpack_from("<HHH", b, off + head + 8)
            first = off + head + start
            for attr in range(first, first + step * count, step):
                name = struct.unpack_from("<I", b, attr + 4)[0]
                if name in patch:
                    struct.pack_into("<I", b, attr + 16, patch[name])
        off += size
    return bytes(b)


is_release = os.environ["IS_RELEASE"] == "true"
version = os.environ["artifact_version"]
ect = os.environ.get("ECT_EXE")

build_tools = max(
    Path(os.environ["ANDROID_HOME"], "build-tools").iterdir(),
    key=lambda p: [int(n) for n in re.findall(r"\d+", p.name)],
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


apks = sorted(Path("build/app/outputs/flutter-apk").glob("app-*-release.apk"))

if is_release:  # 完整包原样拷出
    shutil.copy2(
        "build/app/outputs/flutter-apk/app-arm64-v8a-release.apk",
        f"PiliBro_android_{version}_arm64-full.apk",
    )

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
        sign(aligned, dst)
    print(f"[{abi}] {time.time() - started:.1f}s | {src.stat().st_size:,} -> {dst.stat().st_size:,} bytes")
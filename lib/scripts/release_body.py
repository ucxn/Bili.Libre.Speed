"""生成 Release 正文。由 release.yml 调用。"""
from pathlib import Path
from urllib.parse import quote
import os
import re
import subprocess

tag = os.environ["TAG"]
repo = "ucxn/Bili.Libre.Speed"
tag_url = quote(tag, safe="")
assets = []


def link(pattern):
    """找到就记入上传清单并返回下载地址，没有返回空串。"""
    for file in Path("release-assets").rglob(f"PiliBro_{pattern}"):
        assets.append(str(file.resolve()))
        return f"https://github.com/{repo}/releases/download/{tag_url}/{quote(file.name, safe='')}"
    return ""


a64 = link("android_*_arm64-v8a.apk")
a64_full = link("android_*_arm64-full.apk")
a7 = link("android_*_armeabi-v7a.apk")
ax86 = link("android_*_x86_64.apk")
win_setup = link("windows_*_x64_AMD64.exe")
win_portable = link("windows_*_x64_portable.rar")
win_x86 = link("windows_*_x86_portable.7z")
win_arm64 = link("WoA_*_aarch64.exe")
ios = link("ios_*.ipa")
mac = link("macos_*.dmg")
tarxz = link("linux_*_amd64.tar.xz")
appimage = link("linux_*_amd64.AppImage")
deb = link("linux_*_amd64.deb")
rpm = link("linux_*_amd64.rpm")

parts = []
# 手动运行界面只能单行输入：两个分号（半角或全角）当作换行
notes = os.environ["RELEASE_NOTES"].replace(";;", "\n").replace("；；", "\n").strip()
if notes:
    parts.append(notes)

blocks = []
for old in re.findall(r"[^\s,，]+", os.environ["EXTRA_TAGS"]):
    body = subprocess.check_output(
        ["gh", "release", "view", old, "--json", "body", "-q", ".body"], encoding="utf-8"
    )
    text = body.split('<div align="center">')[0].split("<!--PB_EXTRA_7K9X")[0]
    text = re.sub(r"<!--PB:.*?-->", "", text, flags=re.S).replace("-->", "->").strip()
    blocks.append(f"【{old}】\n{text}")
if blocks:
    parts.append("<!--PB_EXTRA_7K9X\n" + "\n\n".join(blocks) + "\nPB_EXTRA_7K9X-->")

parts.append('''<div align="center">

<img alt="Xiaomi" height="32" src="https://img.shields.io/badge/小米-FF6900?style=for-the-badge&logo=xiaomi&logoColor=white" />
<img alt="OPPO" src="https://img.shields.io/badge/-2D683D?style=for-the-badge&logo=oppo&logoColor=white&logoSize=auto" />
<img alt="vivo" src="https://img.shields.io/badge/-415FFF?style=for-the-badge&logo=vivo&logoColor=white&logoSize=auto" />
<img alt="HUAWEI" src="https://img.shields.io/badge/HUAWEI-C7000B?style=for-the-badge&logo=huawei&logoColor=white" />
<img alt="HONOR" src="https://img.shields.io/badge/-000000?style=for-the-badge&logo=honor&logoColor=white&logoSize=auto" />
<img alt="Samsung" src="https://img.shields.io/badge/%20-1428A0?style=for-the-badge&logo=samsung&logoColor=white" />
<img alt="Google Pixel" src="https://img.shields.io/badge/Pixel-4285F4?style=for-the-badge&logo=google&logoColor=white" />
<img alt="nubia/ REDMAGIC" height="18" src="https://upload.wikimedia.org/wikipedia/commons/f/f6/Nubia_logo.svg" />

</div>''')

parts.append('''**安卓下哪个？**
- 手机：`arm64-full`。下载大一些，因为里面的文件没压缩，装好后反而更省空间。
- 平板、折叠屏：`arm64-v8a`。下载小，按“游戏”类别打包，大屏上转屏更听话。

手机装第二个也能用，个别手机会导致进入游戏模式。''')

parts.append(f'''[安卓版下载]({a64})【推荐】（适用于 Arm V8 的绝大多数安卓手机）

[![Android](https://img.shields.io/badge/Android-3DDC84?style=for-the-badge&logo=android&logoColor=white)](https://android-developers.googleblog.com/2016/07/improvements-for-smaller-app-downloads.html) [![立即下载](https://img.shields.io/badge/立即下载-省流版本-FFDE21?style=for-the-badge&logoColor=white)]({a64}) [![全量省空间](https://img.shields.io/badge/全量省空间-推荐版本-FF4D4F?style=for-the-badge&logoColor=white)]({a64_full})

Arm V7 老安卓手机、旧电视专用32位（少见，只有远古手机才用）

[![Android](https://img.shields.io/badge/安卓-3DDC84?style=for-the-badge&logo=android&logoColor=white)]({a7}) [![ARMv7](https://img.shields.io/badge/ARMv7-0A84FF?style=for-the-badge&logo=arm&logoColor=white)]({a7}) [![下载](https://img.shields.io/badge/下载-旧设备适用-666666?style=for-the-badge&logoColor=white)]({a7})

安卓 x86 模拟器专版（极小众、小白勿用）

[![Intel icon](https://img.shields.io/badge/%20-0071C5?style=for-the-badge&logo=intel&logoColor=white)]({ax86}) [![Android x86](https://img.shields.io/badge/Android-x86版本-3DDC84?style=for-the-badge&logo=android&logoColor=white)]({ax86})''')

laptop = f"https://raw.githubusercontent.com/{repo}/{tag_url}/.vscode/laptop.svg"
win_logo = "https://commons.wikimedia.org/wiki/Special:Redirect/file/Unofficial_Windows_logo_variant_-_2002%E2%80%932012_%28Multicolored%29.svg"
if win_x86:
    # 有 32 位包：老 Windows 徽标让给 32 位那一行，64 位只留两个图标
    desktop = f"https://raw.githubusercontent.com/ucxn/Bili.Libre.Speed/dev/.vscode/desktop.svg"
    parts.append(f'''Windows 【64位】电脑版 [下载]({win_setup})（推荐、优选，Intel/AMD x64）

[![AMD](https://img.shields.io/badge/%20-ED1C24?style=for-the-badge&logo=amd&logoColor=white&logoSize=auto)]({win_portable}) <a href="{win_setup}"><img alt="Gaming laptop" height="42" src="{laptop}" /></a>''')
    parts.append(f'''Windows x86（32 位） [下载]({win_x86})（仅在老电脑且 32位系统 才用；Win7 请看压缩包里的说明）

<a href="{win_x86}"><img alt="Windows" height="28" src="{win_logo}" /></a> <a href="{win_x86}"><img alt="Old desktop" height="42" src="{desktop}" /></a>''')
else:
    parts.append(f'''Windows x64位（Intel/AMD电脑） [下载]({win_setup})

<a href="{win_setup}"><img alt="Windows" height="28" src="{win_logo}" /></a> [![AMD](https://img.shields.io/badge/%20-ED1C24?style=for-the-badge&logo=amd&logoColor=white&logoSize=auto)]({win_portable}) <a href="{win_setup}"><img alt="Gaming laptop" height="42" src="{laptop}" /></a>

<sub>32位版 并不保证随每个版本发布，需要的话请往前移步翻几个版本找找。注意，Win7 64位本身可以用64位版本，只是需要打补丁，这和32位版本是两个不同的命题。</sub>''')

if win_arm64:
    parts.append(f'''Windows ARM64（WoA 原生） [下载]({win_arm64})

[![WoA aarch64](https://img.shields.io/badge/WoA-aarch64原生-0091BD?style=for-the-badge&logo=arm&logoColor=white)]({win_arm64}) [![Qualcomm Snapdragon](https://img.shields.io/badge/Snapdragon-3253DC?style=for-the-badge&logo=qualcomm&logoColor=white)]({win_arm64})''')

if mac or ios or tarxz:
    parts.append("---")

if mac:
    parts.append(f'''macOS [版本下载]({mac})

[![macOS](https://img.shields.io/badge/macOS-桌面版本-555555?style=for-the-badge&logo=apple&logoColor=white)]({mac})''')

if ios:
    parts.append(f'''iOS [版本下载]({ios})

[![Apple](https://img.shields.io/badge/Apple-000000?style=for-the-badge&logo=apple&logoColor=white)]({ios}) [![iPadOS](https://img.shields.io/badge/iPadOS-5E5CE6?style=for-the-badge&logo=apple&logoColor=white)]({ios})''')

if tarxz:
    parts.append(f'''Linux [下载]({tarxz})

[![Linux](https://img.shields.io/badge/Linux-333333?style=for-the-badge&logo=linux&logoColor=white)]({appimage}) [![AppImage](https://img.shields.io/badge/AppImage-通用版-00A98F?style=for-the-badge&logoColor=white)]({appimage})

[![Debian 系](https://img.shields.io/badge/Debian系-A80030?style=for-the-badge&logo=debian&logoColor=white)]({deb}) [![Ubuntu / Mint](https://img.shields.io/badge/Ubuntu%20%2F%20Mint-适用-E95420?style=for-the-badge&logo=ubuntu&logoColor=white)]({deb})

[![RPM 系](https://img.shields.io/badge/RPM系-5B3FD0?style=for-the-badge&logoColor=white)]({rpm}) [![Fedora / openSUSE](https://img.shields.io/badge/Fedora%20%2F%20openSUSE-适用-3B82F6?style=for-the-badge&logo=fedora&logoColor=white)]({rpm})''')

meta = re.sub(r"\s*[,，]\s*", ",", os.environ["META"].strip())
if meta:
    parts.append(f"<!--PB:{meta}-->")

Path("release_body.md").write_text("\n\n".join(parts) + "\n", encoding="utf-8")
Path("release_assets.txt").write_text("\n".join(assets) + "\n", encoding="utf-8")
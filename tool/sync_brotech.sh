#!/usr/bin/env bash
# Release builds only: refresh assets/BroTech/{ZTE,Mi,general,哥哥科技,RSA,NAT} from
# the upstream repositories. Files in assets/BroTech/ itself are not touched.
#
# Hybrid strategy tailored per repo:
# - High file-count repos with large unrelated binaries/images (ZTE-Stat_Max,
#   Bro-Stat, RSA-message-encrypt): blobless sparse shallow clone (zero waste,
#   bypasses raw.githubusercontent.com Fastly 503).
# - Small file-count repos (NAT-Checker, BroTech, Mi-Stat_Max): single curl
#   process reusing one HTTP/2 connection, writing to ASCII temp files so
#   Windows Git Bash never mangles UTF-8 filenames.
set -euo pipefail

DEST_ROOT="$(cd "$(dirname "$0")/../assets/BroTech" && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

# 1) Blobless sparse checkout for repos needing 10+ files
sync_sparse() {
  local repo="$1"
  shift
  local dir="$TMP_DIR/${repo//\//_}"
  local srcs=()
  local dests=()
  local pair
  for pair in "$@"; do
    srcs+=("${pair%%|*}")
    dests+=("${pair#*|}")
  done

  git -c core.quotepath=false clone --depth 1 --filter=blob:none --no-checkout \
    "https://github.com/$repo.git" "$dir" >/dev/null 2>&1
  git -C "$dir" -c core.quotepath=false sparse-checkout set --no-cone "${srcs[@]}"
  git -C "$dir" -c core.quotepath=false checkout >/dev/null 2>&1

  local i src dst
  for i in "${!srcs[@]}"; do
    src="$dir/${srcs[$i]}"
    dst="$DEST_ROOT/${dests[$i]}"
    mkdir -p "$(dirname "$dst")"
    cp -f "$src" "$dst"
  done
}

sync_sparse "ucxn/ZTE-Stat_Max" \
  ".github/SECURITY.md|ZTE/SECURITY.md" \
  "new.user.js|ZTE/保留所有权利" \
  "assets/icon.svg|ZTE/logo.svg" \
  "README.md|ZTE/README.md" \
  "README_EN.md|ZTE/README_EN.md" \
  "LICENSE.markdown|ZTE/LICENSE.markdown" \
  "LICENSE/SUL-1.0.md|ZTE/LICENSE/SUL-1.0.md" \
  "LICENSE/suppfile.txt|ZTE/LICENSE/名字信息.txt" \
  "LICENSE/APL-Bro-License.txt|ZTE/LICENSE/哥哥科技互惠专用许可证.txt" \
  "LICENSE/BR-PBY-1.0.md|ZTE/LICENSE/显著署名半商业许可证.md" \
  "LICENSE/Readme.md|ZTE/LICENSE/版权说明.md" \
  "REDISTRIBUTION.md|ZTE/再分发.md"

sync_sparse "ucxn/Bro-Stat" \
  ".github/Contributing.md|贡献指南.md" \
  "README.md|general/README.md" \
  "README_en.md|general/README_en.md" \
  "License.md|general/主许可证.md" \
  "Copyright.md|general/版权声明.md" \
  ".github/Install.md|general/安装.md" \
  "LICENSE/README.MD|general/COPYING/README.MD" \
  "Source/License/CPAL-1.0.md|general/COPYING/License/CPAL-1.0.md" \
  "Source/License/DOSA-1.0.md|general/COPYING/License/DOSA-1.0.md" \
  "Source/License/README.MD|general/COPYING/License/README.MD"

sync_sparse "ucxn/RSA-message-encrypt" \
  "AGENTS.md|RSA/AGENTS.md" \
  "CLAUDE.md|RSA/CLAUDE.md" \
  "LICENSE.md|RSA/LICENSE.md" \
  "LICENSE_en.md|RSA/LICENSE_en.md" \
  "LICENSE_ja.md|RSA/LICENSE_ja.md" \
  "LICENSE_zh-Hans-cmn-Hankow.md|RSA/LICENSE_zh-Hans-cmn-Hankow.md" \
  "README.md|RSA/README.md" \
  "NOTICE.md|RSA/风味矩阵.md" \
  "说明.go|RSA/说明.go" \
  "讨某教条AI檄文.md|RSA/讨某教条AI檄文.md"

# 2) Single HTTP/2 curl session for repos needing only 3-6 files
curl_args=(-fsSL --retry 5 --retry-all-errors --retry-delay 2)
raw_dests=()
idx=0
while read -r repo src dest; do
  [ -z "$repo" ] && continue
  curl_args+=(-o "$TMP_DIR/raw_$idx" "https://raw.githubusercontent.com/$repo/HEAD/$src")
  raw_dests+=("$dest")
  idx=$((idx + 1))
done <<'EOF'
ucxn/Mi-Stat_Max .github/SECURITY.md Mi/SECURITY.md
ucxn/Mi-Stat_Max .github/%E5%93%A5%E5%93%A5%E8%BD%AF%E4%BB%B6.svg Mi/哥哥软件.svg
ucxn/Mi-Stat_Max README.md Mi/README.md
ucxn/Mi-Stat_Max README_zh-Hans.md Mi/README_zh-Hans.md
ucxn/Mi-Stat_Max LICENSE.md Mi/LICENSE.md
ucxn/Mi-Stat_Max Copying.md Mi/Copying.md
ucxn/BroTech LICENSE 哥哥科技/LICENSE
ucxn/BroTech README.md 哥哥科技/README.md
ucxn/BroTech README_EN.md 哥哥科技/README_EN.md
ucxn/BroTech %E5%85%84%E5%BC%9F%E5%85%B3%E7%B3%BB%E4%BF%83%E8%BF%9B%E6%B3%95.md 哥哥科技/兄弟关系促进法.md
ucxn/NAT-Checker LICENSE.md NAT/LICENSE.md
ucxn/NAT-Checker README.md NAT/README.md
ucxn/NAT-Checker main.go NAT/main.go
EOF

curl "${curl_args[@]}"
for i in "${!raw_dests[@]}"; do
  dst="$DEST_ROOT/${raw_dests[$i]}"
  mkdir -p "$(dirname "$dst")"
  mv -f "$TMP_DIR/raw_$i" "$dst"
done
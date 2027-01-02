#!/usr/bin/env bash
# Release builds only: refresh assets/BroTech/{ZTE,Mi,general,哥哥科技,RSA,NAT} from
# the upstream repositories. Files in assets/BroTech/ itself are not touched.
#
# Everything downloads in parallel:
# - repos carrying large unrelated files: blobless sparse shallow clone
# - repos where raw URLs are enough: one curl process over HTTP/2
# Lists are "source destination", one file per line.
set -euo pipefail

DEST_ROOT="$(cd "$(dirname "$0")/../assets/BroTech" && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

put() { # put <file> <path under DEST_ROOT>
  mkdir -p "$(dirname "$DEST_ROOT/$2")"
  cp -f "$1" "$DEST_ROOT/$2"
}

sync_sparse() { # sync_sparse <repo>, list on stdin
  local dir="$TMP_DIR/${1##*/}" srcs=() dests=() src dest i
  while read -r src dest; do
    srcs+=("$src")
    dests+=("$dest")
  done
  git clone -q --depth 1 --filter=blob:none --no-checkout "https://github.com/$1.git" "$dir"
  # "/" anchors each pattern to the repo root; passing them on stdin keeps
  # Git Bash from rewriting them as Windows paths
  printf '/%s\n' "${srcs[@]}" | git -C "$dir" sparse-checkout set --no-cone --stdin
  git -C "$dir" checkout -q
  for i in "${!srcs[@]}"; do
    put "$dir/${srcs[$i]}" "${dests[$i]}"
  done
}

pids=()

sync_sparse ucxn/ZTE-Stat_Max <<'EOF' &
.github/SECURITY.md ZTE/SECURITY.md
assets/icon.svg ZTE/logo.svg
assets/理想的网关.md ZTE/理想的网关.md
中兴名词对照表.md ZTE/中兴名词对照表.md
Telnet/main.go ZTE/Telnet.go
README.md ZTE/README_EN.md
.github/README.md ZTE/README.md
LICENSE.markdown ZTE/LICENSE.markdown
LICENSE/SUL-1.0.md ZTE/LICENSE/SUL-1.0.md
LICENSE/suppfile.txt ZTE/LICENSE/名字信息.txt
LICENSE/APL-Bro-License.txt ZTE/LICENSE/哥哥科技互惠专用许可证.txt
LICENSE/BR-PBY-1.0.md ZTE/LICENSE/显著署名半商业许可证.md
LICENSE/Readme.md ZTE/LICENSE/版权说明.md
REDISTRIBUTION.md ZTE/再分发.md
EOF
pids+=($!)

sync_sparse ucxn/Bro-Stat <<'EOF' &
.github/Contributing.md 贡献指南.md
.github/README.md general/README.md
README.md general/README_en.md
License.md general/主许可证.md
Copyright.md general/版权声明.md
.github/Install.md general/安装.md
LICENSE/README.MD general/COPYING/README.MD
Source/License/CPAL-1.0.md general/COPYING/License/CPAL-1.0.md
Source/License/DOSA-1.0.md general/COPYING/License/DOSA-1.0.md
Source/License/README.MD general/COPYING/License/README.MD
EOF
pids+=($!)

sync_sparse ucxn/RSA-message-encrypt <<'EOF' &
AGENTS.md RSA/AGENTS.md
CLAUDE.md RSA/CLAUDE.md
LICENSE.md RSA/LICENSE.md
LICENSE_en.md RSA/LICENSE_en.md
LICENSE_ja.md RSA/LICENSE_ja.md
LICENSE_zh-Hans-cmn-Hankow.md RSA/LICENSE_zh-Hans-cmn-Hankow.md
README.md RSA/README.md
NOTICE.md RSA/风味矩阵.md
说明.go RSA/说明.go
讨某教条AI檄文.md RSA/讨某教条AI檄文.md
EOF
pids+=($!)

curl_args=(-fsSL --parallel --retry 5 --retry-all-errors --retry-delay 2)
raw_dests=()
while read -r repo src dest; do
  curl_args+=(-o "$TMP_DIR/raw_${#raw_dests[@]}" "https://raw.githubusercontent.com/$repo/HEAD/$src")
  raw_dests+=("$dest")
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
ucxn/real-claude %E4%BF%9D%E7%95%99%E6%89%80%E6%9C%89%E6%9D%83%E5%88%A9/LICENSE.md Claude/NOTICE.md
ucxn/real-claude README.md Claude/README.md
ucxn/real-claude license.html Claude/license.html
ucxn/real-claude license.md Claude/license.md
ucxn/Ban-PCDN_Anti-P2P README.markdown PCDN/README.markdown
ucxn/Ban-PCDN_Anti-P2P License.md PCDN/License.md
ucxn/Ban-PCDN_Anti-P2P %E5%AF%BC%E5%87%BA%E5%99%A8%20converter/exporter.go PCDN/exporter.go
EOF

curl "${curl_args[@]}"
for i in "${!raw_dests[@]}"; do
  put "$TMP_DIR/raw_$i" "${raw_dests[$i]}"
done

for pid in "${pids[@]}"; do
  wait "$pid"
done
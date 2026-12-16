#!/bin/bash
# 拉取 TWRP 3.7.0_9 (twrp-9.0) 精简源码树并写入 NX569J local_manifest
# 用法: NX569_ROOT=/mnt/d/nx569h_los16 bash scripts/pull_twrp_sources.sh [并发数,默认4]
set -e
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
REPO_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
ROOT=${NX569_ROOT:-/mnt/d/nx569h_los16}
JOBS=${1:-4}
T=$ROOT/ws/twrp

export PATH="$ROOT/tools/bin:$ROOT/tools/shims:$PATH"
mkdir -p "$ROOT/ws" "$T"
cd "$T"

if [ ! -d .repo ]; then
  repo init -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_omni -b twrp-9.0
fi
mkdir -p .repo/local_manifests
cp -f "$REPO_DIR/manifest/nx569j.xml" .repo/local_manifests/nx569j.xml

repo sync -j"$JOBS" "$@"
echo "[DONE] TWRP 源码同步完成: $T"
echo "下一步: NX569_ROOT=$ROOT bash $REPO_DIR/scripts/apply_build_fixes.sh"

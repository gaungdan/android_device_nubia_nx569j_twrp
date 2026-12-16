#!/bin/bash
# TWRP recovery 编译脚本 — Nubia Z17 mini (NX569J/NX569H, msm8976)
# TWRP 3.7.0_9 (android-9.0.0_r47) 精简树 + LineageOS 16.0 设备树
# 用法: bash scripts/build_twrp.sh [线程数,默认4]
set -o pipefail
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
ROOT=${NX569_ROOT:-/mnt/d/nx569h_los16}
T=$ROOT/ws/twrp
JOBS=${1:-4}
LOG="$ROOT/logs/twrp_build_$(date +%Y%m%d_%H%M%S).log"
mkdir -p "$ROOT/logs"

mountpoint -q "$ROOT/ws" || { echo "[ERR] 工作区未挂载，请先执行: bash $ROOT/scripts/mount_ws.sh"; exit 1; }
[ -d "$T/.repo" ] || { echo "[ERR] TWRP 树不存在: $T"; exit 1; }
cd "$T" || exit 1

# 干净 PATH（避免 Windows 路径污染内核 Makefile）
unset LD_PRELOAD
# libtinfo5/libncurses5: AOSP 预编译 clang / header-abi-dumper 需要 (.so.5)
export LD_LIBRARY_PATH="$ROOT/tools/libtinfo5/lib/x86_64-linux-gnu"
export PATH="$ROOT/tools/shims:$ROOT/tools/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export JAVA_HOME="$ROOT/tools/jdk8"
export PATH="$JAVA_HOME/bin:$PATH"
export LC_ALL=C
export USE_CCACHE=1
export CCACHE_DIR="$ROOT/ws/ccache"
# 跳过 recovery 无关的缺失依赖模块(如 unittests)
export ALLOW_MISSING_DEPENDENCIES=true

# 应用设备树 TWRP 适配（幂等）
bash "$SCRIPT_DIR/apply_twrp_patch.sh"

{ echo "=============================================="
echo " 日志: $LOG"
echo " java: $(java -version 2>&1 | head -1)"
echo " 并发: $JOBS 线程 (nice 19 / ionice idle)"
echo " 开始: $(date '+%F %T')"
echo "=============================================="; } | tee -a "$LOG"

nice -n 19 ionice -c 3 bash -c "
  cd '$T' || exit 1
  source build/envsetup.sh || exit 1
  lunch omni_nx569j-eng || exit 1
  m -j$JOBS recoveryimage
" 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}
{ echo "=============================================="
echo " 结束: $(date '+%F %T')  rc=$RC"
if [ $RC -eq 0 ]; then
  echo " 产物: $T/out/target/product/nx569j/recovery.img"
  ls -lh "$T/out/target/product/nx569j/recovery.img" 2>/dev/null
fi
echo "=============================================="; } | tee -a "$LOG"
exit $RC

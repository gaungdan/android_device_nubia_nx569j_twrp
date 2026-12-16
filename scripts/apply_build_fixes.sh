#!/bin/bash
# 在 TWRP 源码树同步完成后，幂等应用 NX569J TWRP 编译所需的全部修复：
#   1. 各仓库源码补丁（kernel dtc、cryptfs_hw、bootable/recovery 等）
#   2. frameworks/base 最小桩文件、cryptfs_hw 头文件
#   3. 禁用与 recovery 无关的 Android.bp 模块（重命名为 .disabled）
set -e
REPO_DIR=$(cd "$(dirname "$0")/.." && pwd)
ROOT=${NX569_ROOT:-/mnt/d/nx569h_los16}
T=$ROOT/ws/twrp

[ -d "$T/.repo" ] || { echo "[ERR] TWRP 源码树不存在: $T"; exit 1; }

apply_patch() {
  local repo="$1" pf="$2" name
  name=$(basename "$pf")
  if [ ! -d "$T/$repo/.git" ] && [ ! -f "$T/$repo/.git" ] && ! git -C "$T/$repo" rev-parse --git-dir >/dev/null 2>&1; then
    echo "[SKIP] $name (仓库不存在: $repo)"; return
  fi
  if git -C "$T/$repo" apply --reverse --check "$pf" >/dev/null 2>&1; then
    echo "[OK]   $name (已应用)"
  elif git -C "$T/$repo" apply --check "$pf" >/dev/null 2>&1; then
    git -C "$T/$repo" apply --whitespace=nowarn "$pf"
    echo "[APPLY] $name"
  else
    echo "[WARN] $name 无法直接应用（可能已部分修改），请人工检查: git -C $T/$repo status"
  fi
}

echo "== 1/3 应用源码补丁 =="
apply_patch bootable/recovery              "$REPO_DIR/patches/bootable_recovery.patch"
apply_patch build/make                     "$REPO_DIR/patches/build_make.patch"
apply_patch device/nubia/nx569j            "$REPO_DIR/patches/device_nubia_nx569j.patch"
apply_patch external/bouncycastle          "$REPO_DIR/patches/external_bouncycastle.patch"
apply_patch external/tensorflow            "$REPO_DIR/patches/external_tensorflow.patch"
apply_patch hardware/libhardware           "$REPO_DIR/patches/hardware_libhardware.patch"
apply_patch kernel/nubia/msm8976           "$REPO_DIR/patches/kernel_nubia_msm8976.patch"
apply_patch system/core                    "$REPO_DIR/patches/system_core.patch"
apply_patch system/keymaster               "$REPO_DIR/patches/system_keymaster.patch"
apply_patch system/libhidl                 "$REPO_DIR/patches/system_libhidl.patch"
apply_patch system/tools/aidl              "$REPO_DIR/patches/system_tools_aidl.patch"
apply_patch vendor/qcom/opensource/cryptfs_hw "$REPO_DIR/patches/vendor_qcom_opensource_cryptfs_hw.patch"

echo "== 2/3 复制桩文件（frameworks/base、cryptfs_hw 头文件、空目录 hack）=="
# kati 的 FindEmulator 要求该路径存在（空目录不会被 git/清单创建）
mkdir -p "$T/external/doclava/res/assets/templates-sdk"
mkdir -p "$T/frameworks/base"
cp -a "$REPO_DIR/stubs/frameworks/base/." "$T/frameworks/base/"
mkdir -p "$T/device/qcom/common"
cp -a "$REPO_DIR/stubs/device/qcom/common/cryptfs_hw" "$T/device/qcom/common/"
cp -a "$REPO_DIR/stubs/vendor/qcom/opensource/cryptfs_hw/kernel_headers" "$T/vendor/qcom/opensource/cryptfs_hw/"
echo "[OK] 桩文件已复制"

echo "== 3/3 禁用不相关 Android.bp 模块 =="
n=0
while IFS=$'\t' read -r proj path; do
  [ -n "$proj" ] || continue
  d="$T/$proj"
  src="$d/${path%.disabled}"
  dst="$d/$path"
  if [ -f "$src" ] && [ ! -f "$dst" ]; then
    mv "$src" "$dst"
    n=$((n+1))
  fi
done < "$REPO_DIR/patches/disabled-bp-list.txt"
echo "[OK] 本次重命名 $n 个 Android.bp 为 .disabled（总计列表 $(wc -l < "$REPO_DIR/patches/disabled-bp-list.txt") 条）"

bash "$REPO_DIR/scripts/apply_twrp_patch.sh"
echo "[DONE] 全部修复已应用，可运行 scripts/start_twrp.sh 开始编译"

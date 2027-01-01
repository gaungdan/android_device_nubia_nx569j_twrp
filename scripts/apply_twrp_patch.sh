#!/bin/bash
# 把 TWRP 适配文件应用到 ws/twrp 的设备树（幂等，可重复执行）
set -e
REPO_DIR=$(cd "$(dirname "$0")/.." && pwd)
ROOT=${NX569_ROOT:-/mnt/d/nx569h_los16}
T=$ROOT/ws/twrp
D=$T/device/nubia/nx569j
P=$REPO_DIR/config/twrp_patch

[ -d "$D" ] || { echo "[ERR] 设备树不存在，请先完成 twrp 目录的 repo sync"; exit 1; }

cp -f "$P/omni_nx569j.mk"  "$D/omni_nx569j.mk"
cp -f "$P/AndroidProducts.mk" "$D/AndroidProducts.mk"
cp -f "$P/vendorsetup.sh"  "$D/vendorsetup.sh"
chmod +x "$D/vendorsetup.sh"

# QCOM legacy sepolicy 在 Android 9 下有 neverallow 冲突，TWRP 树需忽略
if ! grep -q 'SELINUX_IGNORE_NEVERALLOWS' "$D/BoardConfig.mk"; then
  sed -i '/^include device\/qcom\/sepolicy\/sepolicy.mk$/a SELINUX_IGNORE_NEVERALLOWS := true' "$D/BoardConfig.mk"
  echo "[PATCH] BoardConfig.mk 已追加 SELINUX_IGNORE_NEVERALLOWS := true"
fi
# 启用额外语言（中文 zh_CN / 繁体 zh_TW / 日语）并默认简体中文
for kv in "TW_EXTRA_LANGUAGES := true" "TW_DEFAULT_LANGUAGE := zh_CN"; do
  key=${kv%% *}
  if ! grep -q "^$key" "$D/twrp.mk"; then
    echo "$kv" >> "$D/twrp.mk"
    echo "[PATCH] twrp.mk 已追加 $kv"
  fi
done

# 修复设备树 fstab 源文件（幂等）：
#   - Android 9 的 init 只创建 /dev/block/by-name/，设备树仍写 7.1 时代的
#     /dev/block/bootdevice/by-name/ → system/data/cache 全部挂载失败
#   - /data 写的是 f2fs，但本机内核未编 f2fs、手机实际为 ext4
for f in "$D/rootdir/fstab.qcom" "$D/twrp/recovery/root/etc/twrp.fstab"; do
  [ -f "$f" ] || continue
  if grep -q '/dev/block/bootdevice/by-name/' "$f"; then
    sed -i 's#/dev/block/bootdevice/by-name/#/dev/block/by-name/#g' "$f"
    echo "[PATCH] $f: 设备路径 -> /dev/block/by-name/"
  fi
  if grep -Eq '/data[[:space:]]+f2fs' "$f"; then
    sed -i -E 's#(/data[[:space:]]+)f2fs#\1ext4#' "$f"
    echo "[PATCH] $f: /data f2fs -> ext4"
  fi
done

echo "[OK] 已应用 TWRP 适配文件:"
ls -l "$D/omni_nx569j.mk" "$D/vendorsetup.sh" | awk '{print "   ", $NF}'
grep -q 'omni_nx569j.mk' "$D/AndroidProducts.mk" && echo "    AndroidProducts.mk 已包含 omni_nx569j.mk"
grep -q 'twrp.mk' "$D/BoardConfig.mk" && echo "    BoardConfig.mk 已引入 twrp.mk (原生自带)"

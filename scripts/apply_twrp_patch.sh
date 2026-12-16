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

echo "[OK] 已应用 TWRP 适配文件:"
ls -l "$D/omni_nx569j.mk" "$D/vendorsetup.sh" | awk '{print "   ", $NF}'
grep -q 'omni_nx569j.mk' "$D/AndroidProducts.mk" && echo "    AndroidProducts.mk 已包含 omni_nx569j.mk"
grep -q 'twrp.mk' "$D/BoardConfig.mk" && echo "    BoardConfig.mk 已引入 twrp.mk (原生自带)"

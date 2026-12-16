# android_device_nubia_nx569j_twrp

Nubia Z17 mini（NX569J / NX569H，msm8976）的 **TWRP 3.7.0_9** 可复现编译套件。

- 基础系统：TWRP minimal manifest `twrp-9.0`（android-9.0.0_r47，真 Android 9 / Pie 内核）
- 设备树：LineageOS 16.0 的 `device/nubia/nx569j` + `kernel/nubia/msm8976` + `vendor/nubia`
- 产物：23 MB 自编译 recovery 镜像（见 `prebuilt/`），已在本机验证格式为 Android bootimg、内含 TWRP 符号

## 预编译镜像

| 文件 | 大小 | MD5 | SHA256 |
|---|---|---|---|
| `prebuilt/twrp-3.7.0_9-nx569j-selfbuilt-20261216.img` | 23,281,664 B | `fae1f206f42dee4f6d78a49b199f3546` | `ed036355cca17035fb90a12564fd789a9b88fcc660b92a7abbe97a60fc20fb1f` |

刷机（需解锁 BootLoader）：

```bash
fastboot flash recovery twrp-3.7.0_9-nx569j-selfbuilt-20261216.img
# 或先临时启动验证，不写入分区
fastboot boot twrp-3.7.0_9-nx569j-selfbuilt-20261216.img
```

## 目录结构

```
├── manifest/nx569j.xml                 # TWRP 精简树 local_manifest（设备树 + 4 个补充项目 + 裁剪项）
├── config/twrp_patch/                  # TWRP 产品配置：omni_nx569j.mk / AndroidProducts.mk / vendorsetup.sh
├── patches/                            # 各仓库源码补丁（git diff 格式）
│   ├── device_nubia_nx569j.patch
│   ├── kernel_nubia_msm8976.patch
│   ├── vendor_qcom_opensource_cryptfs_hw.patch
│   ├── bootable_recovery.patch
│   └── ...（build/make、system/* 等）
│   └── disabled-bp-list.txt            # 305 个需重命名为 .disabled 的 Android.bp 列表
├── stubs/                              # 精简树裁剪后需补齐的最小桩文件
│   ├── frameworks/base/                # keystore 依赖的 AIDL 与 libservices
│   ├── device/qcom/common/cryptfs_hw/  # cryptfs_hw.h
│   └── vendor/qcom/opensource/cryptfs_hw/kernel_headers/linux/qseecom.h
├── tools/libtinfo5/                    # libtinfo.so.5 + libncurses.so.5 (focal 兼容库)
├── scripts/
│   ├── apply_build_fixes.sh            # 一键幂等应用全部补丁/桩文件/禁用模块
│   ├── apply_twrp_patch.sh             # 应用设备树 TWRP 配置
│   ├── build_twrp.sh                   # nice 19 + ionice idle 低优先级编译
│   └── start_twrp.sh                   # tmux 后台启动
└── prebuilt/                           # 已编译 recovery.img + md5
```

## 从零复现编译

环境：Windows 11 + WSL2 Ubuntu 24.04，内存 15G+，工作区在独立 ext4 VHDX（`/mnt/d/nx569h_los16/ws/twrp`）。

### 1. 准备依赖（Ubuntu 24.04 示例）

假设 `ROOT=/mnt/d/nx569h_los16`，把本仓库 clone 到任意目录后，按下面准备：

```bash
# 基础工具与 locale（soong 强制要求 en_US.UTF-8）
sudo apt install git curl python3 openjdk-8-jdk 2>/dev/null || true
sudo apt install android-sdk-build-tools ccache unzip zip 2>/dev/null || true
sudo locale-gen en_US.UTF-8

# repo 工具（放到 $ROOT/tools/bin/repo）
mkdir -p $ROOT/tools/bin
curl -o $ROOT/tools/bin/repo https://storage.googleapis.com/git-repo-downloads/repo
chmod +x $ROOT/tools/bin/repo

# OpenJDK 8（若系统源没有）：使用 Temurin 8 tarball
mkdir -p $ROOT/tools/jdk8
curl -L https://github.com/adoptium/temurin8-binaries/releases/download/jdk8u514-b01/OpenJDK8U-jdk_x64_linux_hotspot_8u514b01.tar.gz \
  | tar -xz -C $ROOT/tools/jdk8 --strip-components=1

# Python 2.7：Ubuntu 24.04 已移除，可任选一种方式提供 python2 运行时，
# 并在 $ROOT/tools/shims/ 下放 python/python2/python2.7 三个可执行包装脚本（exec 到 python2.7）
# 交叉 gcc 4.9 的 perl 包装脚本依赖 PATH 中的 python（python2）。
# 示例 shim 内容：
#   #!/bin/sh
#   PY2ROOT=/path/to/python2.7-root
#   export PYTHONHOME="$PY2ROOT/usr"
#   export LD_LIBRARY_PATH="$PY2ROOT/usr/lib/x86_64-linux-gnu:$PY2ROOT/usr/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
#   exec "$PY2ROOT/usr/bin/python2.7" "$@"

# AOSP 预编译 clang / header-abi-dumper 需要的兼容库（本仓库 tools/ 已包含 .so.5）
mkdir -p $ROOT/tools
cp -a tools/libtinfo5 $ROOT/tools/
```

`build_twrp.sh` 会自动设置 `JAVA_HOME=$ROOT/tools/jdk8`、`PATH=$ROOT/tools/shims:$ROOT/tools/bin:...`、`LD_LIBRARY_PATH=$ROOT/tools/libtinfo5/lib/x86_64-linux-gnu`。
只需保证：
- `tools/jdk8/bin/java` 存在（Java 8）
- `tools/shims/python` 可用（Python 2.7）
- `tools/libtinfo5/lib/x86_64-linux-gnu/lib{tinfo,ncurses}.so.5` 存在（仓库已附带）
- `ccache` 已安装，locale 有 `en_US.UTF-8`

### 2. 初始化 TWRP 源码树

```bash
mkdir -p /mnt/d/nx569h_los16/ws/twrp && cd /mnt/d/nx569h_los16/ws/twrp
repo init -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_omni -b twrp-9.0
mkdir -p .repo/local_manifests
cp /path/to/android_device_nubia_nx569j_twrp/manifest/nx569j.xml .repo/local_manifests/
repo sync -j4
```

> 说明：`nx569j.xml` 已包含 HighwayStar 的三个设备仓库、sepolicy、sqlite/libdivsufsort/cryptfs_hw，以及裁剪掉 recovery 无关的 frameworks/base 等项目的 remove-project 条目。同步约 230 个项目、18 GB。

### 3. 应用全部修复（幂等）

```bash
NX569_ROOT=/mnt/d/nx569h_los16 bash scripts/apply_build_fixes.sh
```

该脚本会：
1. 用 `git apply` 应用 `patches/*.patch`；
2. 复制 `stubs/` 中 `frameworks/base` 最小桩、`cryptfs_hw.h`、`linux/qseecom.h`；
3. 按 `patches/disabled-bp-list.txt` 把 305 个无关 `Android.bp` 重命名为 `.disabled`；
4. 应用 `config/twrp_patch` 并给 `BoardConfig.mk` 加 `SELINUX_IGNORE_NEVERALLOWS := true`。

### 4. 开始编译

```bash
NX569_ROOT=/mnt/d/nx569h_los16 bash scripts/start_twrp.sh 4
# 查看进度
tail -f $(ls -t /mnt/d/nx569h_los16/logs/twrp_build_*.log | head -1)
# 产物
ls -lh /mnt/d/nx569h_los16/ws/twrp/out/target/product/nx569j/recovery.img
```

## 已解决的关键问题记录

| 问题 | 现象 | 修复 |
|---|---|---|
| 内核 dtc 链接失败 | gcc 13 默认 `-fno-common`，`yylloc` 多重定义 | `scripts/dtc/dtc-lexer.lex.c_shipped`：`YYLTYPE yylloc;` → `extern YYLTYPE yylloc;` |
| keystore 缺 AIDL | 精简树删除了 frameworks/base | 从本地 git 对象提取 5 个 AIDL 放进 `frameworks/base/core/java`，补 `Android.bp` filegroup |
| keystore 缺 `DropBoxManager.h` | `libservices` 未定义 | 复制完整 LOS16 的 `frameworks/base/libs/services`，keystore `Android.bp` 恢复 `libservices` 链接 |
| `header-abi-dumper` 报错 | 缺 `libncurses.so.5` | focal `libncurses5` deb 解包到 `tools/libtinfo5/` 并加入 `LD_LIBRARY_PATH` |
| `libcryptfs_hw` 缺 `generated_kernel_headers` | 模块定义在已移除的 vendor/lineage | 把 `linux/qseecom.h` 放到模块 `kernel_headers/` + `local_include_dirs`，移除模块依赖 |
| `libcryptfsfde` 找不到 `cryptfs_hw.h` | 编译引用 `device/qcom/common/cryptfs_hw` | 复制 `cryptfs_hw.h` 到该路径 |
| sepolicy neverallow 失败 | QCOM legacy `BOARD_SEPOLICY_DIRS` 与 Android 9 neverallow 冲突 | `BoardConfig.mk` 增加 `SELINUX_IGNORE_NEVERALLOWS := true` |
| 精简树 soong bootstrap 失败 | 大量无关模块引用了被裁剪的仓库 | 按 `disabled-bp-list.txt` 重命名 305 个 `Android.bp`，并对少量模块做注释/依赖精简 |
| kati FindEmulator 报路径不存在 | git 不保留空目录 `external/doclava/res/assets/templates-sdk` | `apply_build_fixes.sh` 中 `mkdir -p` 自动创建 |
| 编译日志 0 字节 | `exec > >(tee ...)` 进程替换异常退出 | 改为管道 `| tee -a "$LOG"` + `PIPESTATUS` |
| 低优先级编译 | 避免影响日常办公 | `nice -n 19 ionice -c 3` + 4 线程 |

## 注意事项

- 设备树 `device/nubia/nx569j` 与 `vendor/qcom/opensource/cryptfs_hw` 的补丁基于 LineageOS 16.0 分支；若重新 `repo sync`，请再次运行 `scripts/apply_build_fixes.sh` 恢复修改。
- 本仓库只覆盖 TWRP recovery 编译，不包含 LineageOS 16.0 ROM 编译配置。
- 该镜像为个人基于公开源码自编译，非 TWRP 官方发布；刷机前请自行确认已备份，风险自负。

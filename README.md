# android_device_nubia_nx569j_twrp

Nubia Z17 mini（NX569J / NX569H，msm8976）的 **TWRP 3.7.0_9** 可复现编译套件。

- 基础系统：TWRP minimal manifest `twrp-9.0`（android-9.0.0_r47，真 Android 9 / Pie 内核）
- 设备树：LineageOS 16.0 的 `device/nubia/nx569j` + `kernel/nubia/msm8976` + `vendor/nubia`
- 产物：25 MB 自编译 recovery 镜像（见 `prebuilt/`），已在本机验证格式为 Android bootimg、内含 TWRP 符号
- 界面语言：内置简体中文 / 繁体中文 / 日语（`TW_EXTRA_LANGUAGES := true` + 默认 `zh_CN`），开机即为中文

## 预编译镜像

| 文件 | 大小 | MD5 | 说明 |
|---|---|---|---|
| `prebuilt/twrp-3.7.0_9-nx569j-20270101.img` | 25,548,800 B | `31d0fbdf873cc746a84cc4b1861fde9b` | **正式版（实机验证通过）**：自编译版 + 下述 6 项 ramdisk 热修复 |
| `prebuilt/twrp-3.7.0_9-nx569j-selfbuilt-20261216.img` | 25,677,824 B | `990f4abf2a46f2ca544be4d9e3dea0f3` | 原始自编译产物（未经修复，仅供对照/重新生成正式版用） |
| `prebuilt/archive/` | — | — | 调试过程中的中间镜像（ext4fix / bynamefix / adbdswap1~14），已弃用 |

刷机（需解锁 BootLoader）：

```bash
fastboot flash recovery twrp-3.7.0_9-nx569j-20270101.img
# 或先临时启动验证，不写入分区
fastboot boot twrp-3.7.0_9-nx569j-20270101.img
```

> 刷前建议备份原有 recovery 分区（本机修复时已备份官方 3.6.2 至
> `E:\Android手机刷机包\backup_20270101\current_recovery_before_twrp.img`，MD5 `98a51e2ed77ace17e1b345ce17c19ca2`）。

## 正式版做了什么（2027-01-01 实机适配修复）

自编译镜像基于 Android 9（Pie）基线，直接刷入 NX569J（第三方魔趣 Android 9 / 官方 3.6.2 为 7.1.2 基线）
会出现 **system/data/cache 挂载失败** 与 **adb 永远 offline**。正式版通过 ramdisk 级热修复（无需重新编译）解决：

| # | 问题 | 根因 | 修复 |
|---|---|---|---|
| 1 | system/data/cache 全挂不上 | Pie init 只建 `/dev/block/by-name/`，fstab 仍写 7.1 时代的 `/dev/block/bootdevice/by-name/` | `etc/twrp.fstab`(8处)、`etc/recovery.fstab`(6)、`fstab.qcom`(6)、`prop.default`(1)、`file_contexts`、`vendor_file_contexts`(各9) 路径统一改为 `/dev/block/by-name/` |
| 2 | /data fstype 不符 | `twrp.fstab` 写 `f2fs`，但内核未编 f2fs、手机实际 ext4 | `etc/twrp.fstab` 的 `/data` 改 `ext4` |
| 3 | adb 一直 offline | Pie 版 adbd 与本机 3.10 内核的 functionfs 握手失败 | `sbin/adbd` 换为官方 3.6.2（7.1.2 基线）版本 |
| 4 | adbd 自降权成 uid 2000 | 7.1.2 旧 bionic 读不到 Pie 属性区，`ro.debuggable`/`service.adb.root` 全取默认值，adbd 按 production 逻辑降权并把能力砍到 `0xc0` | adbd 文件偏移 `0xbec`（va `0x400bec`，`CBZ w0, 0x400cdc`）改为 `B 0x400d0c`，跳过"PR_CAPBSET_DROP 循环 + minijail change_uid/gid(2000) + minijail_enter"整段降权 → adbd 以 uid 0 + 完整 capabilities 运行，adb shell 即 root |
| 5 | ADB Sideload offline | TWRP sideload 用 `libminadbd.so`，Pie 版同 adbd 一样握手失败 | `sbin/libminadbd.so` 换为官方 3.6.2 的 7.1.2 版（依赖库齐全，recovery(9.0) dlopen 兼容） |
| 6 | shell 执行 EACCES | `/sbin` 下文件原为 `0750 root:root`，非 root shell 加载 `/sbin/linker64` 被拒；ramdisk 缺 `/system/bin/sh` | `sbin/` 全部 0755（目录 0755、`sbin` 本身 0777），补 `/system/bin/sh`（`sbin/sh` 真实副本，0777）与 `system`、`system/bin` 目录 0777 |

### 重建正式版（不需要编译环境）

```bash
# 方式 A：用官方 3.6.2 镜像作为 7.1.2 依赖来源
python3 scripts/repack_ramdisk_fixes.py \
  prebuilt/twrp-3.7.0_9-nx569j-selfbuilt-20261216.img \
  E:/Android手机刷机包/twrp/twrp-3.6.2_9-0-nx569j.img \
  prebuilt/twrp-3.7.0_9-nx569j-20270101.img

# 方式 B：用仓库内置依赖目录（tools/twrp-3.6.2-bin，无需外部镜像）
python3 scripts/repack_ramdisk_fixes.py \
  prebuilt/twrp-3.7.0_9-nx569j-selfbuilt-20261216.img \
  tools/twrp-3.6.2-bin \
  prebuilt/twrp-3.7.0_9-nx569j-20270101.img
```

脚本仅用 Python 标准库（struct/gzip/hashlib/re），输出与上表 MD5 **逐字节一致**（已校验：`31d0fbdf873cc746a84cc4b1861fde9b`）。

### 固化到源码 / 重新编译流程

重编时不需要手工修：相关修改已经进脚本，按原流程编译即可得到实机可用镜像。

1. **设备树 fstab 源码修复（`scripts/apply_twrp_patch.sh`，每次编译前自动运行，幂等）**
   - `device/nubia/nx569j/rootdir/fstab.qcom`、`device/nubia/nx569j/twrp/recovery/root/etc/twrp.fstab`：
     设备路径 `/dev/block/bootdevice/by-name/` → `/dev/block/by-name/`；
   - `twrp.fstab` 中 `/data` 的 `f2fs` → `ext4`。
2. **7.1.2 依赖内置（`tools/twrp-3.6.2-bin/`）**
   - `sbin/adbd`（MD5 `38b2e36b2233564ecc930b138f9f6888`）与 `sbin/libminadbd.so`（MD5 `5045e89ff3a260ba354bcb76f9cfefe0`），
     取自官方 `twrp-3.6.2_9-0-nx569j.img`；用途与来源见该目录 `README.md`。
   - 这两处属于二进制替换（7.1.2 的 adbd/minadbd 无法从 Pie 源码树编出来），所以在 ramdisk 打包阶段做，不在源码层面。
3. **编译后自动热修复（`scripts/build_twrp.sh`）**
   - `m recoveryimage` 成功后自动调用 `repack_ramdisk_fixes.py recovery.img tools/twrp-3.6.2-bin recovery-fixed.img`，
     产物：`out/target/product/nx569j/recovery-fixed.img`（即与 `prebuilt/...-20270101.img` 同款效果）。
   - 若自动步骤被跳过/失败，手动跑：
     `python3 scripts/repack_ramdisk_fixes.py <recovery.img> tools/twrp-3.6.2-bin <recovery-fixed.img>`

> 重编前记得先 `scripts/apply_build_fixes.sh`（`repo sync` 会重置仓库），`apply_build_fixes.sh` 内部会调用 `apply_twrp_patch.sh`，fstab 源码修复随之生效。

### 实机验证结果（通过 `fastboot boot` 临时引导，未动分区）

- 启动：TWRP 3.7.0_9 中文界面、触屏正常；内核 `3.10.84-lineageos`（2026-12-16 编）
- 挂载：`/data`（mmcblk0p46，52G，ext4）、`/cache`（mmcblk0p25，248M）、`/sdcard`（bind `/data/media/0`）开机自动挂载；
  `/system` 手动 `mount -t ext4` 正常（TWRP 默认不自动挂 system，属正常行为）
- adb：`adb shell` 为 `uid=0(root)`，`CapEff=0x1fffffffff`；`ls /sdcard` 可见 Alarms/Android/DCIM/Download 等
- Sideload：进入 ADB Sideload 后 `adb devices` 显示 `sideload`，`adb sideload` 传输 `Total xfer: 1.00x`，
  对测试用的无效 zip 正确报"无效的 Zip 文件格式！"并退出
- 已知非致命项：`/tmp/recovery.log` 中 `E:[MTP] Failed to start usb driver!`（MTP 未启动，不影响刷机/备份/ADB）；
  `Find_File: Error opening '/sys/class/backlight'`（内核无该节点，屏幕亮度调节不可用）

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
├── tools/py2debs/                      # Python 2.7.17 bionic deb（解包成 tools/py2root）
├── tools/twrp-3.6.2-bin/               # 官方 3.6.2 的 7.1.2 sbin/adbd 与 sbin/libminadbd.so（热修复替换源）
├── scripts/
│   ├── setup_env.sh                    # 全新机器一键准备全部编译依赖
│   ├── pull_twrp_sources.sh            # repo init + 放入 nx569j.xml + repo sync
│   ├── apply_build_fixes.sh            # 一键幂等应用全部补丁/桩文件/禁用模块
│   ├── apply_twrp_patch.sh             # 应用设备树 TWRP 配置 + 修复 fstab 源码（by-name 路径、/data ext4）
│   ├── build_twrp.sh                   # nice 19 + ionice idle 低优先级编译，成功后自动热修复出 recovery-fixed.img
│   ├── start_twrp.sh                   # tmux 后台启动
│   └── repack_ramdisk_fixes.py         # 对已编译镜像做 ramdisk 级热修复（生成实机可用正式版，无需编译环境）
└── prebuilt/                           # 正式版 + 原始自编译 recovery.img + md5（archive/ 为中间镜像）
```

## 从零复现编译（全新空白机器）

### 0. 系统要求

| 项目 | 要求 |
|---|---|
| 系统 | Windows 11 + WSL2 Ubuntu 24.04（或原生 Ubuntu 24.04 x86_64） |
| CPU / 内存 | 4 核以上 / 建议 16GB（8GB 可编但较慢） |
| 磁盘 | 源码约 20GB + 编译 out 约 20GB，建议空闲 ≥ 60GB |
| 文件系统 | 普通 ext4 目录即可，不需要 VHDX；路径可自定（下面以 `ROOT=/mnt/d/nx569h_los16` 为例） |

全新 Windows 安装 WSL2 Ubuntu（管理员 PowerShell）：

```powershell
wsl --install -d Ubuntu-24.04
```

以下命令都在 **Ubuntu 终端**里执行。

### 1. 克隆本仓库并一键准备环境

```bash
sudo apt-get update && sudo apt-get install -y git curl
mkdir -p /mnt/d/nx569h_los16 && cd /mnt/d/nx569h_los16
git clone https://github.com/gaungdan/android_device_nubia_nx569j_twrp.git
cd android_device_nubia_nx569j_twrp

# 一键准备：apt 依赖 + locale + Python2.7 + JDK8 + repo + ccache + 兼容库
NX569_ROOT=/mnt/d/nx569h_los16 bash scripts/setup_env.sh
```

`setup_env.sh` 具体会安装/准备以下全部内容（需要 sudo 权限）：

1. **apt 包**：`bc bison build-essential ccache curl flex g++-multilib gcc-multilib git gnupg gperf imagemagick lib32ncurses-dev lib32readline-dev lib32z1-dev liblz4-tool libncurses-dev libsdl1.2-dev libssl-dev libwxgtk3.2-dev libxml2 libxml2-utils lzop pngcrush rsync schedtool squashfs-tools xsltproc zip zlib1g-dev unzip tmux openssh-client locales python3 ca-certificates dpkg`（Ubuntu 24.04 中已不存在的旧包会自动跳过）
2. **locale**：生成 `en_US.UTF-8`（soong 必需）
3. **兼容库**：把仓库自带的 `tools/libtinfo5` 复制到 `$ROOT/tools/libtinfo5`（提供 `libtinfo.so.5`、`libncurses.so.5`，AOSP 预编译 clang 与 header-abi-dumper 需要）
4. **Python 2.7**：用仓库自带的 `tools/py2debs/*.deb`（bionic 的 python2.7 及依赖）解包到 `$ROOT/tools/py2root`，生成 `$ROOT/tools/shims/{python,python2,python2.7}` 包装脚本，并执行 `sudo ln -sf $ROOT/tools/shims/python2 /usr/bin/python`（预编译交叉 gcc 4.9 脚本 shebang 写死 `/usr/bin/python`）
5. **OpenJDK 8**：下载 Temurin 8u514 到 `$ROOT/tools/jdk8`（带 gh-proxy / ghfast 国内加速回退）
6. **repo**：下载到 `$ROOT/tools/bin/repo`
7. **ccache**：初始化 `$ROOT/ws/ccache`，上限 50G

如果在中国大陆网络访问 GitHub/Google 较慢或失败，可在 `repo sync` 前配置镜像（与之前成功环境一致；镜像失效时换成可用的即可）：

```bash
git config --global url."https://gh-proxy.com/https://github.com/".insteadOf "https://github.com/"
git config --global url."https://aosp.tuna.tsinghua.edu.cn/".insteadOf "https://android.googlesource.com/"
```

### 2. 拉取 TWRP 源码树（约 230 个项目 / 18GB）

```bash
NX569_ROOT=/mnt/d/nx569h_los16 bash scripts/pull_twrp_sources.sh 4
```

脚本等价于：

```bash
mkdir -p /mnt/d/nx569h_los16/ws/twrp && cd /mnt/d/nx569h_los16/ws/twrp
$ROOT/tools/bin/repo init -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_omni -b twrp-9.0
mkdir -p .repo/local_manifests
cp /path/to/android_device_nubia_nx569j_twrp/manifest/nx569j.xml .repo/local_manifests/
$ROOT/tools/bin/repo sync -j4
```

> `nx569j.xml` 已包含 HighwayStar 的三个设备仓库、sepolicy、sqlite/libdivsufsort/cryptfs_hw，以及裁剪掉 recovery 无关项目的 remove-project 条目。

### 3. 应用全部修复（幂等）

```bash
NX569_ROOT=/mnt/d/nx569h_los16 bash scripts/apply_build_fixes.sh
```

该脚本会：
1. 用 `git apply` 应用 `patches/*.patch`（12 个仓库）；
2. 复制 `stubs/` 中 `frameworks/base` 最小桩、`cryptfs_hw.h`、`linux/qseecom.h`；
3. 创建 `external/doclava/res/assets/templates-sdk` 空目录；
4. 按 `patches/disabled-bp-list.txt` 把 305 个无关 `Android.bp` 重命名为 `.disabled`；
5. 应用 `config/twrp_patch`，给 `BoardConfig.mk` 加 `SELINUX_IGNORE_NEVERALLOWS := true`，给 `twrp.mk` 追加 `TW_EXTRA_LANGUAGES := true` 和 `TW_DEFAULT_LANGUAGE := zh_CN`（中文界面）；
6. 修复设备树 fstab 源文件：`rootdir/fstab.qcom` 与 `twrp/recovery/root/etc/twrp.fstab` 的 `/dev/block/bootdevice/by-name/` → `/dev/block/by-name/`，`twrp.fstab` 的 `/data f2fs` → `ext4`。

### 4. 开始编译

```bash
NX569_ROOT=/mnt/d/nx569h_los16 bash scripts/start_twrp.sh 4
# 查看进度
tail -f $(ls -t /mnt/d/nx569h_los16/logs/twrp_build_*.log | head -1)
# 产物
ls -lh /mnt/d/nx569h_los16/ws/twrp/out/target/product/nx569j/recovery.img
# 自动热修复后的实机可用镜像
ls -lh /mnt/d/nx569h_los16/ws/twrp/out/target/product/nx569j/recovery-fixed.img
```

`build_twrp.sh` 会自动设置：
- `JAVA_HOME=$ROOT/tools/jdk8`
- `PATH=$ROOT/tools/shims:$ROOT/tools/bin:...`
- `LD_LIBRARY_PATH=$ROOT/tools/libtinfo5/lib/x86_64-linux-gnu`
- `CCACHE_DIR=$ROOT/ws/ccache`、`USE_CCACHE=1`、`ALLOW_MISSING_DEPENDENCIES=true`
- 编译进程用 `nice -n 19 ionice -c 3` 低优先级运行（4 线程不卡日常使用）
- 编译成功后自动运行 `scripts/repack_ramdisk_fixes.py`，额外产出实机可用的 `out/target/product/nx569j/recovery-fixed.img`
  （与 `prebuilt/twrp-3.7.0_9-nx569j-20270101.img` 同款：换入 7.1.2 adbd/libminadbd、adbd 跳过降权、`/sbin` 0755、`/system/bin/sh`）

### 5. 手动准备清单（不使用 setup_env.sh 时）

| 组件 | 放置位置 | 来源 |
|---|---|---|
| apt 编译依赖 | 系统 | 见上文第 1 步包列表 + `locale-gen en_US.UTF-8` |
| JDK 8 | `$ROOT/tools/jdk8/bin/java` | Temurin 8u514 tarball（Ubuntu 24.04 源无 openjdk-8） |
| Python 2.7 | `$ROOT/tools/py2root` + `$ROOT/tools/shims/python2` | 仓库自带 `tools/py2debs` 解包 + shim，并链接 `/usr/bin/python` |
| libtinfo5/libncurses5 | `$ROOT/tools/libtinfo5/lib/x86_64-linux-gnu/` | 仓库自带 |
| repo | `$ROOT/tools/bin/repo` | Google repo 下载脚本或 GitHub GitRepoReview/git-repo |
| ccache | 系统 | `ccache -M 50G`（CCACHE_DIR=$ROOT/ws/ccache） |

## 已解决的关键问题记录

| 问题 | 现象 | 修复 |
|---|---|---|
| locale 导致 `lunch` 找不到产品 | Ubuntu 24.04 只有 `C.utf8`，soong 只认 `C.UTF-8`/`en_US.UTF-8`，报 "Don't have a product spec" | `setup_env.sh` 生成 `en_US.UTF-8`（`locale-gen en_US.UTF-8`） |
| 预编译交叉 gcc 4.9 报找不到 `/usr/bin/python` | 工具链包装脚本 shebang 是 `#!/usr/bin/python`，Ubuntu 24.04 已无 python2 | `setup_env.sh` 解包 Python 2.7 并建 shim + `sudo ln -sf $ROOT/tools/shims/python2 /usr/bin/python` |
| AOSP 预编译 clang 缺 `libtinfo.so.5` | 报 `error while loading shared libraries: libtinfo.so.5` | 仓库 `tools/libtinfo5` 提供 `.so.5`，`build_twrp.sh` 设置 `LD_LIBRARY_PATH` |
| `header-abi-dumper` 缺 `libncurses.so.5` | 编译 bionic 时 `header-abi-dumper` 启动失败 | 仓库 `tools/libtinfo5` 同时提供 `libncurses.so.5`，同一 `LD_LIBRARY_PATH` |
| 内核 dtc 链接失败 | gcc 13 默认 `-fno-common`，`multiple definition of yylloc` | `scripts/dtc/dtc-lexer.lex.c_shipped`：`YYLTYPE yylloc;` → `extern YYLTYPE yylloc;` |
| soong bootstrap 失败（大量缺失依赖） | TWRP 精简清单删除了 frameworks/base 等仓库，但残留模块仍引用它们 | 按 `patches/disabled-bp-list.txt` 把 305 个无关 `Android.bp` 重命名为 `.disabled`；少量模块用补丁注释/精简依赖（bouncycastle、tensorflow、libhardware、system/core、system/keymaster、system/libhidl、system/tools/aidl） |
| 精简清单误删 recovery 必需仓库 | 移除了 hardware/interfaces、frameworks/native、system/hardware/interfaces、system/netd、system/timezone 等导致 libe4crypt/libhwbinder 链路断 | 在 `manifest/nx569j.xml` 中去掉对应的 `remove-project` 并保留恢复项目 |
| keystore 缺 `IKeyAttestationApplicationIdProvider.aidl` | 构建报 `module keystore missing dependencies: ... frameworks/base/core/java` | `stubs/frameworks/base/core/java/` 放 AIDL 文件、`Android.bp` filegroup（含 `Signature`、`KeyAttestationPackageInfo` 等依赖） |
| keystore 缺 `android/os/DropBoxManager.h` | `libservices` 模块在精简树中不存在 | `stubs/frameworks/base/libs/services/` 补齐 `libservices` 源码与 `IDropBoxManagerService.aidl`/`DropBoxManager.aidl` |
| `libcryptfs_hw` 缺 `generated_kernel_headers` 模块 | 该 soong 模块定义在已移除的 vendor/lineage 中 | `vendor/qcom/opensource/cryptfs_hw/Android.bp` 移除该依赖，改 `local_include_dirs: ["kernel_headers"]`，提供 `linux/qseecom.h` |
| `libcryptfsfde` 找不到 `cryptfs_hw.h` | `bootable/recovery` 引用 `device/qcom/common/cryptfs_hw` | `stubs/device/qcom/common/cryptfs_hw/cryptfs_hw.h` |
| sepolicy neverallow 失败 | QCOM legacy `BOARD_SEPOLICY_DIRS` 中 `allow vold mnt_vendor_file:dir` 违反 Android 9 `domain.te` neverallow | `BoardConfig.mk` 增加 `SELINUX_IGNORE_NEVERALLOWS := true` |
| device tree camera/audio 模块 C_INCLUDES 越界 | TWRP 精简树不含完整 ROM 头文件环境 | `device/nubia/nx569j/Android.mk` 精简为仅 rootdir 与 twrp 覆盖目录（见补丁） |
| `charger` 模块编译依赖缺失 | embedded.mk 强制打包 charger，精简树无对应依赖 | `build/make/target/product/embedded.mk` 移除 charger（见补丁） |
| `bootable/recovery` 重链接 `libservices.so` 失败 | Android.mk 里 `RELINK_SOURCE_FILES += libservices.so`，而该库由我们补齐的模块生成 | `bootable/recovery/prebuilt/Android.mk` 注释该行（见补丁） |
| kati FindEmulator 报路径不存在 | git 不保留空目录 `external/doclava/res/assets/templates-sdk` | `apply_build_fixes.sh` 中 `mkdir -p` 自动创建 |
| `repo sync` 后修改全部丢失 | `repo sync` 会把项目重置回 tag/分支原始状态 | 任何 `repo sync` 完成后必须重新执行 `scripts/apply_build_fixes.sh` |
| tmux 残留会话导致“编译没反应” | 旧 `los16-twrp` 会话仍在，`start_twrp.sh` 检测到后直接退出，不会创建新日志 | `tmux kill-session -t los16-twrp` 后重新 `start_twrp.sh` |
| 编译日志 0 字节无法定位错误 | `exec > >(tee ...)` 进程替换异常退出 | 改为管道 `| tee -a "$LOG"` + `${PIPESTATUS[0]}`（见 `build_twrp.sh`） |
| 低优先级编译 | 避免编译时卡电脑 | `nice -n 19 ionice -c 3` + 4 线程（`start_twrp.sh 4`） |
| 定位编译错误 | 只看末尾 `ninja: build stopped` 不够 | 在日志中 `grep -an 'FAILED:' twrp_build_*.log`，再查看该行后 20 行真实编译器/校验错误 |

## 注意事项

- 设备树 `device/nubia/nx569j` 与 `vendor/qcom/opensource/cryptfs_hw` 的补丁基于 LineageOS 16.0 分支；若重新 `repo sync`，请再次运行 `scripts/apply_build_fixes.sh` 恢复修改。
- 首次编译建议先跑一次 `scripts/apply_build_fixes.sh`，确认输出全部为 `[OK]`/`[APPLY]`，再启动编译。
- 固件内置多语言支持：`TW_EXTRA_LANGUAGES := true` 引入 `bootable/recovery/gui/theme/extra-languages`（zh_CN、zh_TW、ja 与 DroidSansFallback/NotoSansCJK 字体），`TW_DEFAULT_LANGUAGE := zh_CN` 将默认语言设为简体中文，开机即为中文，可在设置中切换。
- 若在带 `LD_PRELOAD` 的受限沙箱（如某些 AI IDE 终端）里运行 `dpkg-deb`/`apt-cache` 报旧 `libstdc++` 错误，可对相应命令加 `env -u LD_PRELOAD -u LD_LIBRARY_PATH`；普通 Ubuntu 终端不需要。
- 本仓库只覆盖 TWRP recovery 编译，不包含 LineageOS 16.0 ROM 编译配置。
- 该镜像为个人基于公开源码自编译，非 TWRP 官方发布；刷机前请自行确认已备份，风险自负。

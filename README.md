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
├── tools/py2debs/                      # Python 2.7.17 bionic deb（解包成 tools/py2root）
├── scripts/
│   ├── setup_env.sh                    # 全新机器一键准备全部编译依赖
│   ├── pull_twrp_sources.sh            # repo init + 放入 nx569j.xml + repo sync
│   ├── apply_build_fixes.sh            # 一键幂等应用全部补丁/桩文件/禁用模块
│   ├── apply_twrp_patch.sh             # 应用设备树 TWRP 配置
│   ├── build_twrp.sh                   # nice 19 + ionice idle 低优先级编译
│   └── start_twrp.sh                   # tmux 后台启动
└── prebuilt/                           # 已编译 recovery.img + md5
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
5. 应用 `config/twrp_patch` 并给 `BoardConfig.mk` 加 `SELINUX_IGNORE_NEVERALLOWS := true`。

### 4. 开始编译

```bash
NX569_ROOT=/mnt/d/nx569h_los16 bash scripts/start_twrp.sh 4
# 查看进度
tail -f $(ls -t /mnt/d/nx569h_los16/logs/twrp_build_*.log | head -1)
# 产物
ls -lh /mnt/d/nx569h_los16/ws/twrp/out/target/product/nx569j/recovery.img
```

`build_twrp.sh` 会自动设置：
- `JAVA_HOME=$ROOT/tools/jdk8`
- `PATH=$ROOT/tools/shims:$ROOT/tools/bin:...`
- `LD_LIBRARY_PATH=$ROOT/tools/libtinfo5/lib/x86_64-linux-gnu`
- `CCACHE_DIR=$ROOT/ws/ccache`、`USE_CCACHE=1`、`ALLOW_MISSING_DEPENDENCIES=true`
- 编译进程用 `nice -n 19 ionice -c 3` 低优先级运行（4 线程不卡日常使用）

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

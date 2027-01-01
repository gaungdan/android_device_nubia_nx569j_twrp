# twrp-3.6.2-bin — 官方 TWRP 3.6.2（7.1.2 基线）的两个 recovery 组件

来源：官方 `twrp-3.6.2_9-0-nx569j.img`（本地路径 `E:\Android手机刷机包\twrp\twrp-3.6.2_9-0-nx569j.img`，MD5 `98a51e2ed77ace17e1b345ce17c19ca2`）解包所得：

| 文件 | 大小 | MD5 | 用途 |
|---|---|---|---|
| `sbin/adbd` | 1,132,216 B | `38b2e36b2233564ecc930b138f9f6888` | 替换 Pie 版 adbd（Pie 版与本机 3.10 内核 functionfs 握手失败 → adb 永远 offline） |
| `sbin/libminadbd.so` | 125,520 B | `5045e89ff3a260ba354bcb76f9cfefe0` | 替换 Pie 版 minadbd（TWRP 的 ADB Sideload 用；同 adbd 一样握手失败） |

`scripts/repack_ramdisk_fixes.py` 可以直接把本目录作为第二个参数（目录模式），
不必再依赖外部官方镜像；`scripts/build_twrp.sh` 编译成功后会自动用它生成 `recovery-fixed.img`。

> 这两个二进制为 TWRP（AOSP 7.1.2 基线，Apache-2.0 / TWRP GPL 组件）原样拷贝，仅用于个人设备自编译 recovery 的兼容性替换。

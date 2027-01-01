#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
repack_ramdisk_fixes.py — 在已编译好的 TWRP recovery.img 上做 ramdisk 级热修复（无需重新编译）。

用法:
    python3 scripts/repack_ramdisk_fixes.py <原镜像.img> <官方3.6.2镜像.img> <输出镜像.img>
    python3 scripts/repack_ramdisk_fixes.py <原镜像.img> tools/twrp-3.6.2-bin <输出镜像.img>
    # 第二个参数可以是官方 3.6.2 recovery.img，也可以是存放 sbin/adbd、sbin/libminadbd.so 的目录

修复内容（针对 NX569J / NX569H，TWRP 3.7.0_9 self-built 于 2026-12-16）:
  1. fstab/属性里设备路径  /dev/block/bootdevice/by-name/ -> /dev/block/by-name/
     （Android 9 init 只创建 /dev/block/by-name/，旧路径不存在 -> system/data/cache 挂载失败）
  2. etc/twrp.fstab 中 /data 的 fstype: f2fs -> ext4（内核未编 f2fs，手机实际 ext4）
  3. sbin/adbd 换成官方 3.6.2（7.1.2 基线）的 adbd —— Pie 版 adbd 无法与本机 3.10 内核的 functionfs 握手，
     表现为 adb 一直 offline。
  4. 对换入的 7.1.2 adbd 打一处跳转: va 0x400bec 处 (原 CBZ w0, drop_priv_path) 改为 B 0x400d0c，
     跳过"prctl(PR_CAPBSET_DROP) 削减能力 + minijail change_uid/gid(2000) + minijail_enter"整段降权。
     原因: 7.1.2 旧 bionic 读不到 Android 9 的属性区 (/dev/__properties__ 已变为目录)，ro.debuggable /
     service.adb.root 全部拿默认值，adbd 误判为 production 构建而自降为 uid 2000、能力砍到 0xc0。
     跳过降权后 adbd 以 uid 0 + 完整 capabilities 运行，adb shell 即 root。
  5. sbin/libminadbd.so 换成官方 3.6.2 的版本（TWRP 的 ADB Sideload 用它；Pie 版同 adbd 一样握手失败）。
  6. 权限: sbin 下所有文件 0755、目录 0755（原来 0750 root:root，uid 2000 的 shell 加载
     /sbin/linker64 会被 EACCES 拒绝）；补 /system/bin/sh（sbin/sh 的真实副本，0777）与 /system/bin、/system 目录 0777。
  7. 重新打包 cpio->gzip(level 9, mtime 0)，更新 bootimg 头 ramdisk_size 与 SHA1 id，输出 .md5。

依赖: 仅 Python 3 标准库（struct/gzip/hashlib/re）。
"""
import gzip
import hashlib
import os
import re
import struct
import sys


def load_image(path):
    """拆出 bootimg 头、kernel、page_size、解压后的 cpio 字节。"""
    d = open(path, "rb").read()
    if d[:8] != b"ANDROID!":
        raise SystemExit("%s 不是 Android bootimg" % path)
    (ksz, kaddr, rsz, raddr, ssz, saddr, taddr, psz, hv, osv) = struct.unpack("<10I", d[8:48])
    hdr = bytearray(d[:psz])
    kernel = d[psz:psz + ksz]
    ro = psz + ((ksz + psz - 1) // psz) * psz
    raw = gzip.decompress(d[ro:ro + rsz])
    return hdr, kernel, psz, raw


def parse_cpio(raw):
    """解析 newc cpio，返回 [(header_bytearray, name, data)], tail。"""
    i = 0
    entries = []
    while True:
        h = bytearray(raw[i:i + 110])
        if bytes(h[:6]) not in (b"070701", b"070702"):
            raise SystemExit("cpio 头异常 @%d" % i)
        f = lambda o: int(h[o:o + 8], 16)
        ns = f(94)
        fs = f(54)
        name = raw[i + 110:i + 110 + ns - 1].decode()
        do = (i + 110 + ns + 3) & ~3
        data = raw[do:do + fs]
        i = (do + fs + 3) & ~3
        entries.append([h, name, data])
        if name == "TRAILER!!!":
            return entries, raw[i:]


def set_size(h, data):
    h[54:62] = ("%08x" % len(data)).encode()


def set_mode(h, mode):
    h[14:22] = ("%08x" % mode).encode()


def build_cpio(entries, tail):
    out = bytearray()
    for h, name, data in entries:
        nb = name.encode() + b"\0"
        out += bytes(h)
        out += nb
        out += b"\0" * ((-len(out)) % 4)
        out += data
        out += b"\0" * ((-len(out)) % 4)
    return bytes(out) + tail


def build_image(hdr, kernel, psz, newraw):
    newgz = gzip.compress(newraw, 9, mtime=0)
    struct.pack_into("<I", hdr, 16, len(newgz))  # ramdisk_size @ 8+8
    sha = hashlib.sha1()
    sha.update(kernel)
    sha.update(newgz)
    sha.update(b"")
    hdr[576:608] = sha.digest() + b"\0" * 12  # id
    pad = lambda b, p: b + b"\0" * ((-len(b)) % p)
    return bytes(hdr) + pad(kernel, psz) + pad(newgz, psz)


PATH_OLD = b"/dev/block/bootdevice/by-name/"
PATH_NEW = b"/dev/block/by-name/"
PATH_FILES = {"etc/twrp.fstab", "etc/recovery.fstab", "fstab.qcom",
              "prop.default", "file_contexts", "vendor_file_contexts"}
ADBD_PATCH_OFF = 0x400BEC - 0x400000  # 文件偏移 = va - 0x400000
ADBD_PATCH_OLD = 0x34000780           # CBZ w0, 0x400cdc
ADBD_PATCH_NEW = 0x14000048           # B   0x400d0c


def main():
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    src, official, dst = sys.argv[1:4]

    # 取 7.1.2 的 adbd / libminadbd.so：
    #   official 可以是官方 3.6.2 镜像(.img)，也可以是含 sbin/adbd、sbin/libminadbd.so 的目录
    if os.path.isdir(official):
        off_adbd = open(os.path.join(official, "sbin/adbd"), "rb").read()
        off_minadbd = open(os.path.join(official, "sbin/libminadbd.so"), "rb").read()
    else:
        _, _, _, oraw = load_image(official)
        oentries, _ = parse_cpio(oraw)
        ofiles = {n: d for _, n, d in oentries}
        off_adbd = ofiles["sbin/adbd"]
        off_minadbd = ofiles["sbin/libminadbd.so"]

    hdr, kernel, psz, raw = load_image(src)
    entries, tail = parse_cpio(raw)
    original_names = {n for _, n, _ in entries}

    report = []

    # 1+2 路径与 ext4
    for e in entries:
        h, name, data = e
        if name in PATH_FILES and PATH_OLD in data:
            n = data.count(PATH_OLD)
            data = data.replace(PATH_OLD, PATH_NEW)
            report.append("%s: %d 处路径 -> %s" % (name, n, PATH_NEW.decode()))
        if name == "etc/twrp.fstab":
            new_txt, cnt = re.subn(rb"^(/data\s+)f2fs(\s+)", rb"\1ext4\2", data, flags=re.M)
            if cnt:
                data = new_txt
                report.append("etc/twrp.fstab: /data f2fs -> ext4")
        e[2] = data
        set_size(h, data)

    # 3+4 adbd 换源并跳过降权
    adbd = bytearray(off_adbd)
    got = struct.unpack_from("<I", adbd, ADBD_PATCH_OFF)[0]
    if got != ADBD_PATCH_OLD:
        raise SystemExit("adbd 补丁点不符: %#x" % got)
    struct.pack_into("<I", adbd, ADBD_PATCH_OFF, ADBD_PATCH_NEW)
    adbd = bytes(adbd)
    report.append("sbin/adbd: 换成官方 7.1.2 adbd，并在 %#x 处跳过降权" % (0x400000 + ADBD_PATCH_OFF))

    # 5 libminadbd.so 换源
    report.append("sbin/libminadbd.so: 换成官方 7.1.2 版本")

    for e in entries:
        h, name, _ = e
        if name == "sbin/adbd":
            e[2] = adbd
            set_size(h, adbd)
        elif name == "sbin/libminadbd.so":
            e[2] = off_minadbd
            set_size(h, off_minadbd)

    # 6 权限与 /system/bin/sh
    sh_data = next(d for _, n, d in entries if n == "sbin/sh")

    for e in entries:
        h, name, _ = e
        mode = int(h[14:22], 16)
        if name == "sbin":
            set_mode(h, 0o040777)
        elif name.startswith("sbin/"):
            if (mode & 0o170000) == 0o100000:      # regular file
                set_mode(h, 0o100755)
            elif (mode & 0o170000) == 0o040000:    # dir
                set_mode(h, 0o040755)

    names_now = {n for _, n, _ in entries}
    insert_at = next(i for i, e in enumerate(entries) if e[1] == "TRAILER!!!")

    def mkentry(name, mode, data=b"", ino=999001):
        nb = name.encode() + b"\0"
        fields = [b"070701", b"%08x" % ino, b"%08x" % mode, b"00000000", b"00000000",
                  b"00000002" if (mode & 0o170000) == 0o040000 else b"00000001",
                  b"00000000", b"%08x" % len(data), b"00000000", b"00000000",
                  b"00000000", b"00000000", b"%08x" % len(nb), b"00000000"]
        return [bytearray(b"".join(fields)), name, data]

    extras = []
    if "system/bin" not in names_now:
        extras.append(mkentry("system/bin", 0o040777, b"", 999001))
    if "system/bin/sh" not in names_now:
        extras.append(mkentry("system/bin/sh", 0o100777, sh_data, 999010))
    # system 及 system/bin 目录放开 0777
    for e in entries:
        if e[1] in ("system", "system/bin"):
            set_mode(e[0], 0o040777)
    entries = entries[:insert_at] + extras + entries[insert_at:]
    report.append("sbin/*: 0755；新增 /system/bin/sh（0777 真实副本）")

    # 7 重打包
    newraw = build_cpio(entries, tail)
    img = build_image(hdr, kernel, psz, newraw)
    open(dst, "wb").write(img)
    md5 = hashlib.md5(img).hexdigest()
    open(dst + ".md5", "w").write("%s  %s\n" % (md5, dst.replace("\\", "/").split("/")[-1]))

    print("输出: %s (%d B)" % (dst, len(img)))
    print("MD5 : %s" % md5)
    for r in report:
        print("  - " + r)
    print("原镜像条目数: %d -> 现条目数: %d" % (len(original_names), len(entries)))


if __name__ == "__main__":
    main()

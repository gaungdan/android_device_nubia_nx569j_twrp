#!/bin/bash
# 全新 Ubuntu 24.04 (WSL2) 一键准备 TWRP 编译环境
# 用法: NX569_ROOT=/mnt/d/nx569h_los16 bash scripts/setup_env.sh
# 说明: 需要 sudo 权限安装 apt 包和创建 /usr/bin/python；其余都装在 $ROOT/tools 下
set -e
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
REPO_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
ROOT=${NX569_ROOT:-/mnt/d/nx569h_los16}
[ -n "$ROOT" ] && [ "$ROOT" != "/" ] || { echo "[ERR] NX569_ROOT 非法"; exit 1; }

echo "==== 安装目标 ROOT=$ROOT ===="
mkdir -p "$ROOT"/{tools/bin,tools/shims,ws,logs}

echo "==== [1/6] 安装 apt 编译依赖 ===="
sudo apt-get update
LIST="bc bison build-essential ccache curl flex g++-multilib gcc-multilib git gnupg gperf \
imagemagick lib32ncurses-dev lib32readline-dev lib32z1-dev liblz4-tool libncurses-dev \
libsdl1.2-dev libssl-dev libwxgtk3.2-dev libxml2 libxml2-utils lzop pngcrush rsync \
schedtool squashfs-tools xsltproc zip zlib1g-dev unzip tmux openssh-client locales \
python3 ca-certificates dpkg"
KEEP=""
for p in $LIST; do
  if apt-cache show "$p" >/dev/null 2>&1; then KEEP="$KEEP $p"; fi
done
sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y $KEEP
sudo locale-gen en_US.UTF-8 || true

# git 身份（repo 有时需要；已有则保留）
git config --global user.name >/dev/null 2>&1 || git config --global user.name "builder"
git config --global user.email >/dev/null 2>&1 || git config --global user.email "builder@localhost"

echo "==== [2/6] 复制仓库附带的兼容库与 Python2 debs ===="
mkdir -p "$ROOT/tools/libtinfo5" "$ROOT/tools/py2debs"
cp -a "$REPO_DIR/tools/libtinfo5/." "$ROOT/tools/libtinfo5/"
cp -a "$REPO_DIR/tools/py2debs/." "$ROOT/tools/py2debs/"

echo "==== [3/6] 解包并配置 Python 2.7 (bionic deb 隔离运行时) ===="
mkdir -p "$ROOT/tools/py2root"
for d in "$ROOT"/tools/py2debs/*.deb; do
  env -u LD_PRELOAD -u LD_LIBRARY_PATH dpkg-deb -x "$d" "$ROOT/tools/py2root"
done
cat > "$ROOT/tools/shims/python2" <<EOF
#!/bin/sh
PY2ROOT="$ROOT/tools/py2root"
export PYTHONHOME="\$PY2ROOT/usr"
export LD_LIBRARY_PATH="\$PY2ROOT/usr/lib/x86_64-linux-gnu:\$PY2ROOT/usr/lib\${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}"
exec "\$PY2ROOT/usr/bin/python2.7" "\$@"
EOF
chmod +x "$ROOT/tools/shims/python2"
ln -sf python2 "$ROOT/tools/shims/python"
ln -sf python2 "$ROOT/tools/shims/python2.7"
"$ROOT/tools/shims/python2" -V

# AOSP 预编译 gcc 4.9 包装脚本 shebang 写死 /usr/bin/python
if [ ! -x /usr/bin/python ] || ! /usr/bin/python -V 2>&1 | grep -q 'Python 2\.7'; then
  echo "[patch] /usr/bin/python -> $ROOT/tools/shims/python2 (需 sudo)"
  sudo ln -sf "$ROOT/tools/shims/python2" /usr/bin/python
fi

echo "==== [4/6] 下载 OpenJDK 8 (Temurin 8u514) ===="
if ! "$ROOT/tools/jdk8/bin/java" -version 2>&1 | grep -q '1\.8\.0'; then
  mkdir -p "$ROOT/tools/jdk8"
  TAR="$ROOT/tools/jdk8.tar.gz"
  BASE="github.com/adoptium/temurin8-binaries/releases/download/jdk8u514-b01/OpenJDK8U-jdk_x64_linux_hotspot_8u514b01.tar.gz"
  for url in "https://$BASE" "https://gh-proxy.com/https://$BASE" "https://ghfast.top/https://$BASE"; do
    echo "尝试下载: $url"
    if curl -fL --connect-timeout 20 -o "$TAR" "$url"; then break; fi
  done
  [ -s "$TAR" ] || { echo "[ERR] JDK8 下载失败，请手动下载并解压到 $ROOT/tools/jdk8"; exit 1; }
  tar -xzf "$TAR" -C "$ROOT/tools/jdk8" --strip-components=1
  rm -f "$TAR"
fi
"$ROOT/tools/jdk8/bin/java" -version 2>&1 | head -1

echo "==== [5/6] 下载 repo 工具 ===="
if [ ! -x "$ROOT/tools/bin/repo" ]; then
  for url in \
    "https://storage.googleapis.com/git-repo-downloads/repo" \
    "https://gh-proxy.com/https://raw.githubusercontent.com/GerritCodeReview/git-repo/main/repo" \
    "https://ghfast.top/https://raw.githubusercontent.com/GerritCodeReview/git-repo/main/repo" \
    "https://mirrors.tuna.tsinghua.edu.cn/git/git-repo/repo"; do
    echo "尝试下载 repo: $url"
    if curl -fL --connect-timeout 20 -o "$ROOT/tools/bin/repo" "$url"; then break; fi
  done
  chmod +x "$ROOT/tools/bin/repo"
fi
"$ROOT/tools/bin/repo" --version 2>/dev/null | head -1 || true

echo "==== [6/6] 配置 ccache (50G) ===="
mkdir -p "$ROOT/ws/ccache"
CCACHE_DIR="$ROOT/ws/ccache" ccache -M 50G >/dev/null 2>&1 || true

echo
echo "==== 环境准备完成 ===="
echo "  Python2 : $("$ROOT/tools/shims/python2" -V 2>&1)"
echo "  Java    : $("$ROOT/tools/jdk8/bin/java" -version 2>&1 | head -1)"
echo "  repo    : $ROOT/tools/bin/repo"
echo "  兼容库  : $ROOT/tools/libtinfo5/lib/x86_64-linux-gnu/"
echo
echo "下一步: 运行 scripts/pull_twrp_sources.sh 拉取 TWRP 源码，然后 scripts/apply_build_fixes.sh、scripts/start_twrp.sh"

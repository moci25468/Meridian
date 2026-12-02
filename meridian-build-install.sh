#!/usr/bin/env bash
# Meridian: 从你的 fork 源码编译安装（带 Claude 改动的那版）
# 仓库: https://github.com/moci25468/Meridian
# 用法（在 eu 服务器上，root 下跑）:
#   bash meridian-build-install.sh
# 说明:
#   - 面板端口 3333，和 /etc/nginx/conf.d/meridian.conf 里写的 127.0.0.1:3333 一致
#   - 数据目录 /opt/meridian 不动，旧的二进制先备份，不会丢配置和数据库
#   - 不碰 nginx，meridian.conf 已经写好了，不用 install.sh 那套
set -euo pipefail

REPO="https://github.com/moci25468/Meridian.git"
BRANCH="master"
WORKDIR="/tmp/meridian-build"
BIN="/usr/local/bin/meridian"
DATA_DIR="/opt/meridian"
SERVICE="/etc/systemd/system/meridian.service"

echo "[1/6] 检查工具"
command -v git >/dev/null || { echo "缺 git，先装: apt update && apt install -y git"; exit 1; }
command -v go >/dev/null || { echo "缺 go，先装 Go 1.23+ 再跑"; exit 1; }
go version
[ "$(id -u)" = "0" ] || { echo "请用 root 跑: sudo -i 后再执行"; exit 1; }

echo "[2/6] 拉最新代码"
rm -rf "$WORKDIR"
git clone --depth 1 --branch "$BRANCH" "$REPO" "$WORKDIR"
cd "$WORKDIR"
git log --oneline -3

echo "[3/6] 编译"
export CGO_ENABLED=0
go build -trimpath -ldflags "-s -w" -o /tmp/meridian-new ./cmd/meridian
ls -lh /tmp/meridian-new
/tmp/meridian-new --help 2>&1 | head -5 || true

echo "[4/6] 备份旧二进制，换上新的"
systemctl stop meridian 2>/dev/null || true
if [ -f "$BIN" ]; then
  cp -a "$BIN" "/usr/local/bin/meridian.previous.$(date +%Y%m%d%H%M%S)"
fi
install -m 0755 /tmp/meridian-new "$BIN"
mkdir -p "$DATA_DIR"

echo "[5/6] 写 systemd 服务（端口 3333）"
if [ ! -f "$SERVICE" ]; then
cat > "$SERVICE" <<'EOF'
[Unit]
Description=Meridian Emby reverse proxy panel
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=root
WorkingDirectory=/opt/meridian
ExecStart=/usr/local/bin/meridian
Restart=on-failure
RestartSec=3
Environment=MERIDIAN_PORT=3333
Environment=MERIDIAN_DATA_DIR=/opt/meridian

[Install]
WantedBy=multi-user.target
EOF
fi
systemctl daemon-reload
systemctl enable meridian
systemctl start meridian

echo "[6/6] 验证"
sleep 2
systemctl status meridian --no-pager | head -15
curl -s -I http://127.0.0.1:3333 | head -5
echo "面板: https://eu.xx0601.icu/  （nginx 443 -> 127.0.0.1:3333）"
echo "如果第一次装，初始化令牌在日志里: journalctl -u meridian -n 50"

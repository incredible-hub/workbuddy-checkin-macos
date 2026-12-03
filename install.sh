#!/bin/bash
# WorkBuddy 每日签到 Skill · macOS 安装脚本
#
# 一条命令安装：
#   curl -fsSL https://raw.githubusercontent.com/incredible-hub/workbuddy-checkin-macos/main/install.sh | bash
#   curl -fsSL .../install.sh | bash -s -- --launchd     # 同时注册每天的定时任务
#
# 本脚本只下载并安装，不修改系统设置（除非显式加 --launchd）。

set -euo pipefail

REPO="incredible-hub/workbuddy-checkin-macos"
TARBALL="https://codeload.github.com/${REPO}/tar.gz/refs/heads/main"
DEST="$HOME/.workbuddy/skills/workbuddy-checkin"
PY="/usr/bin/python3"

WANT_LAUNCHD=0
for arg in "$@"; do
  case "$arg" in
    --launchd) WANT_LAUNCHD=1 ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) echo "未知参数：$arg"; exit 1 ;;
  esac
done

echo "==> 1/4 检查环境"
[ -x "$PY" ] || { echo "  x 找不到 $PY，请先装 Xcode 命令行工具：xcode-select --install"; exit 1; }
echo "  + python3 $("$PY" --version 2>&1 | awk '{print $2}')"
if [ -d "/Applications/WorkBuddy.app" ] || [ -d "$HOME/Applications/WorkBuddy.app" ]; then
  echo "  + 找到 WorkBuddy.app"
else
  echo "  ! 没找到 WorkBuddy.app，请先安装桌面端：https://www.workbuddy.cn"
fi

echo "==> 2/4 下载"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
curl -fsSL -m 120 -o "$TMP/repo.tar.gz" "$TARBALL" || { echo "  x 下载失败，检查网络"; exit 1; }
mkdir -p "$TMP/src"
tar xzf "$TMP/repo.tar.gz" -C "$TMP/src" --strip-components=1
echo "  + 已下载"

echo "==> 3/4 安装到 $DEST"
if [ -d "$DEST" ]; then
  [ -f "$DEST/scripts/signin.log" ] && cp "$DEST/scripts/signin.log" "$TMP/keep.log" || true
  BACKUP="$DEST.bak.$(date +%Y%m%d%H%M%S)"
  mv "$DEST" "$BACKUP"
  echo "  ! 旧版本备份到 $BACKUP"
fi
mkdir -p "$DEST"
for item in SKILL.md README.md LICENSE MACOS-SETUP.md SECURITY-AUDIT.md scripts references; do
  [ -e "$TMP/src/$item" ] && cp -R "$TMP/src/$item" "$DEST"/
done
if [ -f "$TMP/keep.log" ]; then
  cat "$TMP/keep.log" >> "$DEST/scripts/signin.log"
  echo "  + 已保留原有签到日志"
fi
rm -rf "$DEST/scripts/__pycache__"
echo "  + 已安装"

echo "==> 4/4 自检"
OUT="$("$PY" "$DEST/scripts/workbuddy_checkin.py" doctor 2>&1 || true)"
case "$OUT" in
  *AUTH_READY*) echo "  + 凭据与解密能力就绪" ;;
  *NO_AUTH*)    echo "  ! 没找到登录态。打开 WorkBuddy 桌面端登录一次，再运行："
                echo "    $PY $DEST/scripts/workbuddy_checkin.py doctor" ;;
  *)            echo "  ! 自检未通过：$OUT" ;;
esac

if [ "$WANT_LAUNCHD" -eq 1 ]; then
  echo "==> 注册系统定时"
  bash "$DEST/scripts/schedule.sh" install --time 00:05,09:05,13:05 2>&1 | sed 's/^/  /' || true
fi

echo
echo "装好了。"
echo "  查状态：$PY $DEST/scripts/workbuddy_checkin.py status"
echo "  立即签：$PY $DEST/scripts/workbuddy_checkin.py daily"
echo "  配定时：bash $DEST/scripts/schedule.sh install"
echo "  看记录：tail -f $DEST/scripts/signin.log"

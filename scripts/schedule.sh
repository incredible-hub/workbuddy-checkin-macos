#!/bin/bash
# WorkBuddy 签到 · 系统定时任务管理（macOS launchd）
#
# 用法：
#   bash schedule.sh install [--time 00:05,09:05,13:05]
#   bash schedule.sh status
#   bash schedule.sh remove
#
# 最后一行固定输出 RESULT=<状态>，供 Agent 判断下一步：
#   OK           已注册成功
#   DENIED       系统拒绝注册（缺少权限 / 宿主受限）→ 应降级到 WorkBuddy 自动化
#   UNSUPPORTED  当前平台不支持
#   LOADED / NOT_LOADED / REMOVED   status / remove 的结果
#   INVALID_TIME 时间格式不对

set -uo pipefail

LABEL="com.user.workbuddy-checkin"
PY="/usr/bin/python3"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET="$SCRIPT_DIR/workbuddy_checkin.py"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DEFAULT_TIMES="00:05,09:05,13:05"

cmd="${1:-status}"
[ $# -gt 0 ] && shift

TIMES="$DEFAULT_TIMES"
while [ $# -gt 0 ]; do
  case "$1" in
    --time)   TIMES="${2:-}"; shift 2 ;;
    --time=*) TIMES="${1#*=}"; shift ;;
    *) shift ;;
  esac
done

if [ "$(uname -s)" != "Darwin" ]; then
  echo "当前系统不是 macOS，launchd 不可用。"
  echo "RESULT=UNSUPPORTED"
  exit 2
fi

if [ ! -f "$TARGET" ]; then
  echo "找不到签到脚本：$TARGET"
  echo "RESULT=UNSUPPORTED"
  exit 2
fi

case "$cmd" in
  install)
    entries=""
    old_ifs="$IFS"; IFS=','
    for t in $TIMES; do
      if ! echo "$t" | grep -Eq '^[0-2][0-9]:[0-5][0-9]$'; then
        echo "时间格式错误：$t（应为 HH:MM，多个用逗号分隔）"
        IFS="$old_ifs"
        echo "RESULT=INVALID_TIME"
        exit 2
      fi
      h=$((10#${t%%:*}))
      m=$((10#${t##*:}))
      entries="${entries}		<dict><key>Hour</key><integer>${h}</integer><key>Minute</key><integer>${m}</integer></dict>
"
    done
    IFS="$old_ifs"

    mkdir -p "$HOME/Library/LaunchAgents"
    cat > "$PLIST" <<PLISTEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key><string>${LABEL}</string>
	<key>ProgramArguments</key>
	<array>
		<string>${PY}</string>
		<string>${TARGET}</string>
		<string>silent</string>
	</array>
	<key>WorkingDirectory</key><string>${SCRIPT_DIR}</string>
	<key>StartCalendarInterval</key>
	<array>
${entries}	</array>
	<key>RunAtLoad</key><false/>
	<key>StandardOutPath</key><string>${SCRIPT_DIR}/launchd.out</string>
	<key>StandardErrorPath</key><string>${SCRIPT_DIR}/launchd.err</string>
	<key>ProcessType</key><string>Background</string>
</dict>
</plist>
PLISTEOF

    if ! plutil -lint "$PLIST" >/dev/null 2>&1; then
      echo "生成的 plist 校验失败：$PLIST"
      echo "RESULT=UNSUPPORTED"
      exit 2
    fi

    launchctl bootout "gui/$(id -u)/$LABEL" >/dev/null 2>&1

    if launchctl bootstrap "gui/$(id -u)" "$PLIST" >/dev/null 2>&1; then
      echo "已注册定时任务：$LABEL"
      echo "时间点：$TIMES"
      echo "日志：$SCRIPT_DIR/signin.log"
      echo "RESULT=OK"
      exit 0
    fi

    echo "注册被系统拒（终端缺少权限，或当前宿主环境不允许注册登录项）。"
    echo "plist 已写入：$PLIST"
    echo "请改用系统「终端.app」执行："
    echo "  launchctl bootstrap gui/\$(id -u) \"$PLIST\""
    echo "RESULT=DENIED"
    exit 3
    ;;

  status)
    if launchctl print "gui/$(id -u)/$LABEL" >/dev/null 2>&1; then
      echo "已注册：$LABEL"
      launchctl print "gui/$(id -u)/$LABEL" 2>/dev/null | grep -E "^\s*(state|program|runs|last exit code) " | sed 's/^/  /'
      echo "RESULT=LOADED"
    else
      echo "未注册：$LABEL"
      echo "RESULT=NOT_LOADED"
    fi
    exit 0
    ;;

  remove)
    launchctl bootout "gui/$(id -u)/$LABEL" >/dev/null 2>&1
    if [ -f "$PLIST" ]; then
      rm -f "$PLIST"
    fi
    echo "已卸载：$LABEL"
    echo "RESULT=REMOVED"
    exit 0
    ;;

  *)
    echo "用法：bash schedule.sh {install|status|remove} [--time HH:MM,HH:MM]"
    echo "RESULT=UNSUPPORTED"
    exit 2
    ;;
esac

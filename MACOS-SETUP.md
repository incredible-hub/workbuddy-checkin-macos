# macOS 本地安装说明

本目录是 [zhuoyanzhe/workbuddy-checkin-skill](https://github.com/zhuoyanzhe/workbuddy-checkin-skill) 的本地安装副本，安装于 2026-12-03。

## 已做的本地改动

**给 `scripts/workbuddy_checkin.py` 打了 macOS 补丁。** 原版 `find_workbuddy_runtime()` 只在 `sys.platform == "win32"` 分支里构造候选路径，macOS 上必然抛 `RUNTIME_NOT_FOUND`。补丁增加了 `darwin` 分支，按 `/Applications/WorkBuddy.app/Contents/MacOS/` 下的实际文件名枚举（本机该文件名为 `Electron`，不是 `WorkBuddy`）。

补丁后无需再设 `WORKBUDDY_EXE`。若客户端升级后路径变动，重新检查该函数即可。

## 常用命令

```bash
cd ~/.workbuddy/skills/workbuddy-checkin

/usr/bin/python3 scripts/workbuddy_checkin.py status   # 查状态（只读，最权威）
/usr/bin/python3 scripts/workbuddy_checkin.py daily    # 查状态→未签才领
/usr/bin/python3 scripts/workbuddy_checkin.py silent   # 同上，结果写日志
/usr/bin/python3 scripts/workbuddy_checkin.py doctor   # 离线自检
```

## 记录位置

`scripts/signin.log`，每次运行追加一行「时间戳 + JSON」。

```bash
tail -f ~/.workbuddy/skills/workbuddy-checkin/scripts/signin.log
```

`result` 取值：`CLAIMED` 领取成功 / `ALREADY` 今日已签 / `AUTH_REJECTED` 令牌过期需开客户端。

## 定时任务

WorkBuddy 客户端沙箱禁止在本会话内注册系统级定时器（`launchctl bootstrap` 与 `crontab` 均返回 `operation not permitted`），因此提供两条路径：

**路径 A — WorkBuddy 自带自动化（已建，每日 09:05）**
自动化 ID `169d64ed-58d0-4cd3-ad0d-537fbe68565d`，在客户端「自动化」里可见。每次运行消耗一次模型调用。

**路径 B — launchd 系统级静默（零 Token，每日 00:05 / 09:05 / 13:05）**
plist 已写好在 `~/Library/LaunchAgents/com.txx.workbuddy-checkin.plist`，只需在**终端**里执行一次：

```bash
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.txx.workbuddy-checkin.plist
launchctl print gui/$(id -u)/com.txx.workbuddy-checkin | head -20
```

卸载：

```bash
launchctl bootout gui/$(id -u)/com.txx.workbuddy-checkin
```

启用路径 B 后，可把路径 A 的自动化暂停，避免重复。

## 令牌有效期

脚本**没有**续期逻辑，完全依赖客户端自动刷新。本机 accessToken 有效期 28 天、refreshToken 30 天。
只要 28 天内开过一次 WorkBuddy 桌面端即可持续可用；超过则 `signin.log` 会开始出现 `AUTH_REJECTED`，届时开一次客户端就会恢复。

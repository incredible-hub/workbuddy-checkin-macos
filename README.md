# WorkBuddy 每日签到 Skill（含 macOS 修复）

> 基于 [zhuoyanzhe/workbuddy-checkin-skill](https://github.com/zhuoyanzhe/workbuddy-checkin-skill)（MIT）修改。
> 原版只支持 Windows，本仓库补上了 macOS 的客户端运行时探测，让它在 Mac 上真的能跑起来。

读取本机 WorkBuddy 桌面端的登录态，调用官方签到接口领取「Buddy 加油站」每日积分（100 积分/天，连续第 7 天 1000 积分）。全本机运行，无后端，令牌不落盘。

## 为什么有这个仓库

原版 `scripts/workbuddy_checkin.py` 的 `find_workbuddy_runtime()` 只在 `sys.platform == "win32"` 分支里构造候选路径：

```python
if sys.platform == "win32":
    local = os.environ.get("LOCALAPPDATA")
    candidates.append(os.path.join(local, "Programs", "WorkBuddy", "WorkBuddy.exe"))
    ...
for path in candidates:      # macOS 上 candidates 是空的
    ...
raise AuthError("RUNTIME_NOT_FOUND")
```

这在 macOS 上必然抛出 `RUNTIME_NOT_FOUND`——不是配置问题，是代码缺分支。而且新版客户端的凭据是加密的（`sym-v1` 信封），解密密钥只能由客户端自己的 Electron 原生绑定提供，所以**没有可执行文件就没有密钥来源**，绕不过去。

本仓库加了 `darwin` 分支，按 `WorkBuddy.app/Contents/MacOS/` 下的**实际文件名**枚举。注意 macOS 上这个二进制实测叫 `Electron`（不是 `WorkBuddy`），硬编码名字会踩坑。

### 实测环境

| 项目 | 值 |
|---|---|
| 系统 | macOS |
| WorkBuddy 桌面端 | 5.11.3 |
| Electron | 37.10.3 |
| Python | 系统自带 `/usr/bin/python3`（3.9.6）与 3.13 均通过 |
| 凭据形态 | `sym-v1` 加密信封 |

验证结果：`doctor` → `AUTH_READY`；`status` → HTTP 200；`daily` → `ALREADY`（幂等正常，不重复领取）。

## 安装

### 方式一：一条命令

```bash
curl -fsSL https://raw.githubusercontent.com/incredible-hub/workbuddy-checkin-macos/main/install.sh | bash
```

要顺便注册每天 00:05 / 09:05 / 13:05 的定时任务（零 Token），加一个参数：

```bash
curl -fsSL https://raw.githubusercontent.com/incredible-hub/workbuddy-checkin-macos/main/install.sh | bash -s -- --launchd
```

### 方式二：让 WorkBuddy 自己装

在 WorkBuddy 里发这句话：

```
请帮我安装这个技能：https://github.com/incredible-hub/workbuddy-checkin-macos
```

### 方式三：命令行

```bash
mkdir -p ~/.workbuddy/skills
git clone https://github.com/incredible-hub/workbuddy-checkin-macos.git \
  ~/.workbuddy/skills/workbuddy-checkin
```

### 方式四：下载解压

下载仓库 zip，解压到 `~/.workbuddy/skills/workbuddy-checkin/`。

### 装完自检

```bash
/usr/bin/python3 ~/.workbuddy/skills/workbuddy-checkin/scripts/workbuddy_checkin.py doctor
```

预期输出含 `"result": "AUTH_READY"`。如果报 `NO_AUTH`，说明还没登录过桌面端，打开 WorkBuddy 登录一次即可。

## 常用命令

```bash
cd ~/.workbuddy/skills/workbuddy-checkin

/usr/bin/python3 scripts/workbuddy_checkin.py status   # 查状态（只读，最权威）
/usr/bin/python3 scripts/workbuddy_checkin.py daily    # 查状态 → 未签才领
/usr/bin/python3 scripts/workbuddy_checkin.py silent   # 同上，结果写日志
/usr/bin/python3 scripts/workbuddy_checkin.py doctor   # 离线自检
```

`daily` 的 `result` 取值：

| 值 | 含义 |
|---|---|
| `CLAIMED` | 本次领取成功 |
| `ALREADY` | 今日已签，幂等跳过 |
| `AUTH_REJECTED` | 令牌过期，打开客户端刷新登录态 |

## 签到记录在哪

脚本日志（追加式，每次一行「时间戳 + JSON」）：

```bash
tail -f ~/.workbuddy/skills/workbuddy-checkin/scripts/signin.log
```

历史明细（活跃地图、连签天数、累计积分）在客户端「Buddy 加油站」里看——日志只从你开始跑脚本那天记起。

## 设置定时任务

### macOS（launchd，零 Token）

用仓库自带的管理脚本，它会生成 plist、校验语法、再交给 `launchctl`：

```bash
cd ~/.workbuddy/skills/workbuddy-checkin
bash scripts/schedule.sh install                     # 默认 00:05 / 09:05 / 13:05
bash scripts/schedule.sh install --time 00:05,12:30  # 自定义时间
bash scripts/schedule.sh status                      # 查看当前状态
bash scripts/schedule.sh remove                      # 卸载
```

最后一行输出 `RESULT=OK`（已注册）或 `RESULT=DENIED`（被系统拒）。**返回 `DENIED` 时，plist 其实已经写好了，把提示里那条 `launchctl bootstrap` 命令拿到系统「终端.app」里执行一次即可。**

想手工配置也可以，plist 关键字段如下：

```xml
<key>ProgramArguments</key>
<array>
  <string>/usr/bin/python3</string>
  <string>/Users/你/.workbuddy/skills/workbuddy-checkin/scripts/workbuddy_checkin.py</string>
  <string>silent</string>
</array>
<key>StartCalendarInterval</key>
<array>
  <dict><key>Hour</key><integer>0</integer><key>Minute</key><integer>5</integer></dict>
  <dict><key>Hour</key><integer>9</integer><key>Minute</key><integer>5</integer></dict>
  <dict><key>Hour</key><integer>13</integer><key>Minute</key><integer>5</integer></dict>
</array>
```

加载：

```bash
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.user.workbuddy-checkin.plist
```

多时间点是必要的：电脑休眠或关机时那一刻不会执行，多设几个点，任意一次开机就能签上（脚本幂等，重复跑无副作用）。

如果 `launchctl bootstrap` 报 `5: Input/output error` 或 `operation not permitted`，说明当前终端或宿主缺少权限，换系统「终端.app」再试一次。

### Windows（任务计划程序）

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\install-task.ps1
```

### WorkBuddy 自动化

也可以在客户端「自动化」里建一条每日任务，提示词让它运行 `scripts/workbuddy_checkin.py daily` 并汇报。
这种方式每次会消耗一次模型调用，适合不想碰系统定时器的人。

## 和上游的差异

| 文件 | 改动 |
|---|---|
| `scripts/workbuddy_checkin.py` | `find_workbuddy_runtime()` 增加 `darwin` 分支（约 14 行，已标注 `[macOS patch]`） |
| `MACOS-SETUP.md` | 新增：macOS 安装、日志位置、定时与排错 |
| `README.md` | 本文件，重写以说明 macOS 适配 |

其余文件与上游一致。补丁做了幂等判断，重复应用会跳过。

## 安全说明

- 仓库不含任何密钥或账号信息，只读取运行者本机自己的登录态。
- 网络访问仅发往凭据声明的官方 endpoint（默认 `copilot.tencent.com`），不访问任何第三方。
- 令牌只在内存与管道中使用，不落盘、不回显、不写日志。
- 解密出的 `accessToken` 等同于账号密码。请不要把 `signin.log`、调试输出或任何含令牌的内容贴到公开地方。

## 已知限制

- **令牌 28 天有效，脚本没有续期逻辑**，完全依赖客户端自动刷新。28 天内开过一次桌面端即可持续可用；超过则日志出现 `AUTH_REJECTED`，开一次客户端恢复。
- 签到接口系从桌面端 `app.asar` 逆向所得，**非官方接口**，服务端改版即可能失效。
- 本仓库只补了 macOS 的运行时探测，Linux 仍未覆盖。
- 客户端升级后若可执行文件位置变动，需检查 `find_workbuddy_runtime()`。

## License

MIT，见 [LICENSE](LICENSE)。原始版权归 [zhuoyanzhe](https://github.com/zhuoyanzhe/workbuddy-checkin-skill) 所有。

## 免责声明

本工具为**非官方**项目，与腾讯及 WorkBuddy 无任何隶属关系。其等价操作是「每天手动点一次领取今日礼包」，仅操作本机当前登录用户自己的账户。请勿用于他人账户、批量注册刷分或任何违反 WorkBuddy 用户协议的用途。使用风险自负。

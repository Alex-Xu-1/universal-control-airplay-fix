# universal-control-airplay-fix

Keep **Universal Control** working while one Mac is **receiving AirPlay** audio from another Mac.

[中文说明](#中文说明)

## The problem

You have two Macs that share a keyboard and mouse with Universal Control. In Music (or any app) you AirPlay audio to both Macs at once. As soon as the other Mac starts playing, your pointer can no longer cross to it, and nothing tells you why.

People have reported this on Apple Community since macOS Ventura, and it still happens on macOS 27:

- [Apple Music Airplay Disables Universal Control](https://discussions.apple.com/thread/256052394)
- [Apple Music Airplay turns off Universal Control](https://discussions.apple.com/thread/255003147)
- [Universal Control with audio sharing through Airplay not working after update to Ventura](https://discussions.apple.com/thread/254941833)

AirPlay to a HomePod or Apple TV does **not** trigger it. Only a **Mac acting as the AirPlay receiver** does.

## What is actually happening

Comparing the logs on both Macs shows:

1. When a Mac starts receiving AirPlay, macOS **switches its Universal Control setting off**. It writes `Disable = 1` to
   `~/Library/Preferences/ByHost/com.apple.universalcontrol.<hardware-UUID>.plist`.
   You can watch it happen: the checkbox in **System Settings → Displays → Advanced → "Allow your pointer and keyboard to move between any nearby Mac or iPad"** turns itself off.
2. The receiving Mac closes the Universal Control link. When the sending Mac tries to reconnect, the receiver refuses it with `-6773` (`kPermissionErr`), because the feature is now off.
3. If you turn the setting back on **on the receiving Mac**, the link comes straight back **and AirPlay keeps playing**.

The forums sometimes suggest "toggle Universal Control off and on". That only works if you do it on the **receiving** Mac. Toggling it on the sending Mac does nothing.

## The fix

`install.sh` installs a small launchd agent on the receiving Mac:

- launchd watches `~/Library/Preferences/ByHost`, using kernel file events rather than polling.
- When something in that folder changes, launchd runs a 5-line shell script. If the script finds `Disable = 1`, it writes it back to `false` and logs one line.
- The UniversalControl process picks up the change live, so nothing has to be restarted. The pointer works again about 2–3 seconds after AirPlay starts.

Cost: when nothing changes, it uses **0 CPU and no memory**, because no process is running. Each run takes about 10 ms and peaks at about 2 MB.

## Install

Run this on the Mac that **receives** AirPlay:

```bash
git clone https://github.com/Alex-Xu-1/universal-control-airplay-fix.git
cd universal-control-airplay-fix
sh install.sh
```

No `sudo` is needed. It only touches your own user account:

| File | Purpose |
|---|---|
| `~/.local/bin/uc-keepalive.sh` | the watcher script |
| `~/Library/LaunchAgents/local.uc-keepalive.plist` | the launchd agent, loaded automatically at every login |

macOS may show a "Background Items Added" notification. The agent appears in **System Settings → General → Login Items & Extensions**.

## Check that it works

AirPlay to both Macs, wait a few seconds, then move the pointer across. To see the times the agent has stepped in:

```bash
/usr/bin/log show --last 1h --predicate 'process == "logger" AND eventMessage CONTAINS "re-enabled"'
```

To check the agent's state (`not running` while idle is normal):

```bash
launchctl print gui/$(id -u)/local.uc-keepalive | grep -E 'state|runs|last exit code'
```

## Side effect

While the agent is installed, **you cannot turn Universal Control off** on that Mac, because it is switched back on immediately. Uninstall the agent first if you need it off.

## Uninstall

```bash
sh install.sh uninstall
```

## Tested on

- macOS 27.2 (Apple Silicon) sending, Intel MacBook Pro receiving

If it works or fails on your setup, please open an issue with your macOS versions.

---

## 中文说明

**问题**：两台 Mac 用「通用控制」共享键鼠。在音乐 App 里用隔空播放让两台 Mac 同时播放后，鼠标就移不到另一台 Mac 了。

**原因**：作为隔空播放**接收端**的 Mac，系统会自动关掉它的通用控制设置（写入 `Disable = 1`），也就是「系统设置 → 显示器 → 高级 → 允许指针和键盘在附近任何 Mac 或 iPad 之间移动」这个选项会自己变成关闭。发送端再去连接时，会被接收端拒绝（`-6773 kPermissionErr`）。在**接收端**手动重新打开这个选项，就能恢复，隔空播放也不会中断。

**解决办法**：在接收端运行 `sh install.sh`，会安装一个 launchd 代理。它监控这个设置，一旦发现被关掉，就在 2 秒左右自动重新打开。平时没有常驻进程，基本不占资源。卸载运行 `sh install.sh uninstall`。

**注意**：装了之后，没法在这台 Mac 上手动关闭通用控制。需要关闭的话，先卸载。

## License

MIT

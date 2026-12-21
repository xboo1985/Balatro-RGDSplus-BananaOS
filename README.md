# Balatro RG DS Plus 双屏适配 — BananaOS 0.8.1 分支

针对 **BananaOS 0.8.1 / Anbernic RG DS Plus**（双 1024×768 屏）的 Balatro 双屏适配分支。基于上游 [`LPF970915/Balatro-for-RGDSplus`](https://github.com/LPF970915/Balatro-for-RGDSplus) r4.5 适配包，仅修改 `launch.sh` 的启动层；Lua、payload、recipe 与游戏资源保持字节不变。

> **本仓库及 Releases 不包含 Balatro 游戏本体。** 请自行购买正版 PC 版 `Balatro.exe` 并放入指定目录。任何包含游戏本体的再分发包都不是本项目发布或授权的版本。

## 已验证环境

| 项 | 值 |
|---|---|
| 固件 | BananaOS 0.8.1（Linux 7.2.7-banana，aarch64） |
| 设备 | RG DS Plus，双屏合成 2048×768（上屏左、下屏右） |
| 图形 | 系统补丁 SDL2 offscreen + `SDL_BANANA_PANELS=side` + EGL/GLESv2/gbm |
| 音频 | ALSA + OpenAL-Soft（`ALSOFT_DRIVERS=alsa`） |
| 本体 | `1.0.1o-FULL` 正版 Windows 版 `Balatro.exe` |
| 结果 | 两轮真机 198 s + 65 s，`love_exit_rc=0`，零卡死、零长震 |

## 安装

1. 从本仓库 **Releases** 下载 `Balatro.for.RGDSplus.BananaOS-0.8.1.zip`（约 2.3 MB，仅适配包）。
   GitHub 自动生成的 Source code ZIP 是仓库快照，不是可直接解压的安装包。
2. 升级前备份设备上的 `Ports/BalatroDual/saves/`。
3. 把 ZIP 解压到内存卡游戏数据分区根目录，合并 `Ports/` 文件夹。
4. 只把正版 `Balatro.exe` 复制到 `Ports/BalatroDual/gamedata/Balatro.exe`。
5. 从 Ports 菜单启动 **Balatro for RGDSplus**。首次启动会离线校验本体并生成适配缓存，期间请勿断电或拔卡。

包内已包含 Ports 菜单封面 `Ports/media/box/Balatro for RGDSplus.png`，解压后列表即显示封面，无需手动配图。

目录结构：

```text
内存卡根目录/
  Ports/
    Balatro for RGDSplus.sh
    BalatroDual/
      launch.sh              <- 本分支修改的启动层
      installer/             <- 离线补丁模块（不含游戏本体）
      runtime/               <- LOVE 11.5 ARM64 运行时
      gamedata/
        Balatro.exe          <- 用户自备，本项目不提供
      cache/  saves/  logs/
```

## 本分支相对上游的改动

`launch.sh` 的 BananaOS 分支新增以下启动层设置：

- `SDL_VIDEODRIVER=offscreen` + `SDL_BANANA_PANELS=side`：让系统补丁 SDL2 把双屏呈现为一个 2048×768 GLES 窗口。
- `SDL_AUDIODRIVER=alsa` / `ALSOFT_DRIVERS=alsa` / `BALATRO_DUAL_EVDEV_TOUCH=0`：音频走 ALSA，触摸交给固件 SDL 合成路径。
- `SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS=1`：patched offscreen 后端没有键盘焦点，SDL 2.32 否则会丢弃所有手柄按键事件。
- `SDL_GAMECONTROLLERCONFIG`：从固件 `mod_BananaOS.txt` 读取 `BANANA_PAD_MAPPING_ONE_STICK`，屏蔽空闲的 `ABS_RX/ABS_RY` 幽灵轴，修复按键串键；**不 source 整个 mod 文件**（`set -u` 下未导出的 `DISPLAY_WIDTH/HEIGHT` 会导致退出）。
- `BALATRO_PM_SKIP_RUMBLE=1`：关闭上游 rumble 模块。BananaOS 固件将每帧 `setVibration` 转成 `EV_FF/FF_RUMBLE` → PWM 马达；该路径与 `rumble_enable` sysfs 写入存在内核锁竞态，曾导致整机卡死伴随长震。本分支只做用户态关闭，**不写 sysfs**。
- 启动诊断行输出 `pad_background_events` / `pad_config` / `rumble_skip` / `rumble_sysfs`，便于现场判读。

详细取证、假设排序与三层判据见 [`docs/BananaOS_双屏移植方案.md`](docs/BananaOS_双屏移植方案.md)。

## 卡死问题说明（重要）

上游 rumble 模块默认 `F_RUMBLE=0.7`，游戏每帧调用 `setVibration`；SDL 每次都发 `EVIOCSFF`。固件 `rocknix-singleadc-joypad.c` 的 `rumble_play_effect()` 与 `pwm_vibrator_play_work()` 共用 `joypad->lock`。

- 每帧 FF/PWM 形成概率性竞态；
- 直接写 `rumble_enable=0` 会在**持锁状态下**调用 `cancel_work_sync(play_work)`，而 work 又要同一把锁 → ABBA 自死锁，且发生在启动日志创建之前。

因此本分支只保留用户态 `BALATRO_PM_SKIP_RUMBLE=1`。两轮真机验证全过；如果未来固件修复该锁问题，可重新评估。

## 监测工具

`tools/` 下提供两个只读/运行时工具，用于整机 hang（SSH/ping 全断）时取证：

```sh
# 开机后运行：把静默 hang 变成 pstore 里的 panic（重启后失效）
sh tools/hang_arm.sh

# 启动游戏前运行：设备端每秒心跳，O_SYNC + fsync 落盘
python3 tools/hang_monitor.py --seconds 900 --interval 1 &

# 卡死硬重启后读取
cat /sys/fs/pstore/dmesg-ramoops-*
tail -20 <游戏目录>/logs/hang-monitor.log
```

## 来源与许可

- 原创适配部分 © 2026 Blood_roc，适用 [`LICENSE-Project.md`](ports/BalatroDual/LICENSE-Project.md)：**非商业许可**，不得用于商业行为，不得随游戏本体分发。
- PortMaster 兼容模块：MIT，见 [`LICENSE-PortMaster.txt`](ports/BalatroDual/LICENSE-PortMaster.txt)；来源与第三方声明见 [`THIRD_PARTY_NOTICES.md`](ports/BalatroDual/THIRD_PARTY_NOTICES.md)。
- LOVE 11.5 ARM64 运行时：原文与许可证随 `runtime/LICENSE-love.txt` 保留。
- 本项目不提供 Balatro 游戏本体、美术、音频或原始代码，也不授予任何相关权利。

## 故障排查

见 [`ports/BalatroDual/TROUBLESHOOTING.zh-CN.md`](ports/BalatroDual/TROUBLESHOOTING.zh-CN.md) 与方案文档附录九～十三。

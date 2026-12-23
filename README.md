# Balatro 双机双屏适配 — BananaOS 0.8.1（RG DS + RG DS Plus）

同一份适配包同时支持 **Anbernic RG DS**（双 640×480）与 **RG DS Plus**（双 1024×768），运行 BananaOS 0.8.1。基于上游 [`LPF970915/Balatro-for-RGDSplus`](https://github.com/LPF970915/Balatro-for-RGDSplus) r4.5 适配包：v0.1/v0.2 只修改 `launch.sh` 启动层；v0.3 起按板型动态派生窗口与逻辑视口缩放，并同步重建 SHA-256 寻址的 3 个 Lua 补丁载荷、`recipe.lua`、`build-id.txt` 与校验清单。

> **本仓库及 Releases 不包含 Balatro 游戏本体。** 请自行购买正版 PC 版 `Balatro.exe` 并放入指定目录。任何包含游戏本体的再分发包都不是本项目发布或授权的版本。

## 支持机型与验证状态

| 机型 | 单屏 / 合成窗口 | `RGDS_BOARD` | 缩放 `S` | 手柄映射 | 验证状态 |
|---|---|---|---|---|---|
| Anbernic RG DS | 640×480 ×2 / 1280×480 | `rgds` | `0.625` | `BANANA_PAD_MAPPING`（保留真实右摇杆） | 静态适配 + 离线全量校验 + 虚拟机真实 LÖVE 运行；**尚待真机验收** |
| Anbernic RG DS Plus | 1024×768 ×2 / 2048×768 | `rgds-plus`（默认） | `1.0` | `BANANA_PAD_MAPPING_ONE_STICK`（屏蔽空闲 ABS_RX/ABS_RY） | **v0.3 真机 286 s 通过**（此前 v0.2 两轮 198 s + 65 s）+ 离线全量校验 + 虚拟机真实 LÖVE 运行 |

| 项 | 值 |
|---|---|
| 固件 | BananaOS 0.8.1（Linux 7.2.7-banana，aarch64） |
| 图形 | 系统补丁 SDL2 offscreen + `SDL_BANANA_PANELS=side` + EGL/GLESv2/gbm |
| 音频 | ALSA + OpenAL-Soft（`ALSOFT_DRIVERS=alsa`） |
| 本体 | `1.0.1o-FULL` 正版 Windows 版 `Balatro.exe`（用户自备） |
| 逻辑视口 | 每屏固定 1024×768，按 `S = panel_width / 1024` 等比缩放，输入坐标按 `1/S` 反缩放 |

## 安装与升级

1. 从本仓库 **Releases** 下载 `Balatro.for.RGDS.and.RGDSplus.BananaOS-0.8.1.zip`（约 2.6 MB，仅适配包，不含游戏本体）。
   GitHub 自动生成的 Source code ZIP 是仓库快照，不是可直接解压的安装包。
2. 升级前备份设备上的 `Ports/BalatroDual/saves/` 与 `Ports/BalatroDual/gamedata/`。
3. 把 ZIP 解压到内存卡游戏数据分区根目录，合并 `Ports/` 文件夹（不要先删整个 `BalatroDual`；不要形成 `Ports/Ports/`）。
4. 只把正版 `Balatro.exe` 复制到 `Ports/BalatroDual/gamedata/Balatro.exe`。
5. 从 Ports 菜单启动 **Balatro for RGDSplus**。首次启动会离线校验本体并生成适配缓存，期间请勿断电或拔卡。

包内已包含 Ports 菜单封面 `Ports/media/box/Balatro for RGDSplus.png`，解压后列表即显示封面，无需手动配图。内部目录与存档标识仍为 `BalatroDual` / `balatro-dual`，兼容旧版存档。

```text
内存卡根目录/
  Ports/
    Balatro for RGDSplus.sh
    BalatroDual/
      launch.sh              <- 板型检测与启动层
      installer/             <- 离线补丁模块（SHA-256 寻址 payload，不含游戏本体）
      runtime/               <- LÖVE 11.5 ARM64 运行时
      gamedata/
        Balatro.exe          <- 用户自备，本项目不提供
      cache/  saves/  logs/
    media/box/
      Balatro for RGDSplus.png
```

## 相对上游的改动

启动层（`launch.sh`）：

- `SDL_VIDEODRIVER=offscreen` + `SDL_BANANA_PANELS=side`：系统补丁 SDL2 把双屏合成为一个 GLES 窗口（上屏左、下屏右）。
- `/usr/libexec/banana/board` 动态识别 `rgds` / `rgds-plus`，导出 `RGDS_BOARD`、`RGDS_PANEL_W/H` 作为窗口尺寸唯一来源；诊断行输出 `board=` / `panel=` / `window=`。
- `SDL_AUDIODRIVER=alsa` / `ALSOFT_DRIVERS=alsa` / `BALATRO_DUAL_EVDEV_TOUCH=0`：音频走 ALSA，触摸交给固件 SDL 合成路径（不 EVIOCGRAB、不碰 tpctrl）。
- `SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS=1`：patched offscreen 后端无键盘焦点，SDL 2.32 否则会丢弃所有手柄按键事件。
- `SDL_GAMECONTROLLERCONFIG`：从固件 `mod_BananaOS.txt` 读取映射行。RG DS 保留 `BANANA_PAD_MAPPING`（有真实右摇杆），RG DS Plus 用 `BANANA_PAD_MAPPING_ONE_STICK` 屏蔽空闲的 `ABS_RX/ABS_RY` 幽灵轴，修复按键串键；**不 source 整个 mod 文件**（`set -u` 下未导出的 `DISPLAY_WIDTH/HEIGHT` 会导致退出）。
- `BALATRO_PM_SKIP_RUMBLE=1`：用户态关闭上游 rumble 模块，**不写 `rumble_enable` sysfs**。

Lua 补丁载荷（v0.3 新增，按 SHA-256 寻址）：

- `conf.lua`（`b7ed2df3…`）：窗口尺寸按板型取 `2*RGDS_PANEL_W × RGDS_PANEL_H`。
- `rgds_dual.lua`（`210dcd2d…`）：`S = W / 1024`，`setMode`/`setScissor`/`translate`/`scale(S)` 统一逻辑视口 1024×768/屏，日志输出 `physical=` / `scale=`。
- `rgds_input.lua`（`afc5f796…`）：指针与触摸坐标按 `1/S` 反缩放回逻辑 1024×768。
- `installer/main.lua`、`recipe.lua`、`build-id.txt`、`CHECKSUMS.sha256`、`build-manifest.json` 与 `recipe.id`（`401f43a0…`）同步更新；312/312 安装器离线 materialize 与 53/53 校验全部通过。

## 卡死问题说明（重要）

上游 rumble 模块默认 `F_RUMBLE=0.7`，游戏每帧调用 `setVibration`；SDL 每次都发 `EVIOCSFF`。固件 `rocknix-singleadc-joypad.c` 的 `rumble_play_effect()` 与 `pwm_vibrator_play_work()` 共用 `joypad->lock`。

- 每帧 FF/PWM 形成概率性竞态；
- 直接写 `rumble_enable=0` 会在**持锁状态下**调用 `cancel_work_sync(play_work)`，而 work 又要同一把锁 → ABBA 自死锁，且发生在启动日志创建之前。

因此本分支只保留用户态 `BALATRO_PM_SKIP_RUMBLE=1`。RG DS Plus 两轮真机验证全过；如未来固件修复该锁问题，可重新评估。

## 验证与验收边界

- **离线校验**：`CHECKSUMS.sha256` 53/53；正版 `Balatro.exe` 生成 312/312 文件逐项一致；Lua 括号/语法平衡。
- **QEMU aarch64（BananaOS 7.2.7-banana 内核）**：双板型 `launch.sh` 诊断正确（`rgds panel=640x480 window=1280x480`、`rgds-plus panel=1024x768 window=2048x768`，`pad_background_events=1 pad_config=set rumble_skip=1 rumble_sysfs=untouched`）。QEMU virtio GPU 无真实双 DSI，补丁 SDL2 报 `two panels not found` 属预期。
- **Ubuntu 虚拟机 + Xvfb + 真实 LÖVE 引擎**：RG DS `drawable 1280 480`、`physical 1280x480 scale 0.625`、37.5 fps / 86 drawcalls；RG DS Plus `drawable 2048 768`、`physical 2048x768 scale 1`、32.4 fps / 87 drawcalls；均零 Lua 报错。
- **真机已验证**：RG DS Plus 上运行 v0.3 正式包 286 s（2026-12-23 19:15:59 → 19:20:45，`love_exit_rc=0`，MENU → BLIND_SELECT → 打牌 → SHOP → PLAY_TAROT → MENU，106 次 native 输入事件、27 组 perf/input、平均 43.8 fps、零 Lua 错误、零卡死、零长震、`rumble_enable=1` 未写、pstore 空）；此前 v0.2 基线两轮 198 s + 65 s 亦全过。
- **尚未覆盖**：RG DS 真机双 DSI offscreen 呈现、下屏触摸、真实手柄串键/震动与长时稳定性。**RG DS 首装请在可随时断电重启的环境完成，并按 `logs/` 核对 `board=rgds` / `scale=0.625`。**

完整取证见 [`docs/Balatro_双机适配与虚拟机验证_v0.3.md`](docs/Balatro_双机适配与虚拟机验证_v0.3.md) 与 [`docs/BananaOS_双屏移植方案.md`](docs/BananaOS_双屏移植方案.md)。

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
- LÖVE 11.5 ARM64 运行时：原文与许可证随 `runtime/LICENSE-love.txt` 保留。
- 本项目不提供 Balatro 游戏本体、美术、音频或原始代码，也不授予任何相关权利。

## 故障排查

见 [`ports/BalatroDual/TROUBLESHOOTING.zh-CN.md`](ports/BalatroDual/TROUBLESHOOTING.zh-CN.md) 与方案文档附录九～十三。

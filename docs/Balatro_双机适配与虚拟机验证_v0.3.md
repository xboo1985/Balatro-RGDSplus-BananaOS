# Balatro 双机适配与虚拟机验证（v0.3，2026-12-23）

## 1. 目标与范围

单份适配包同时覆盖 **Anbernic RG DS**（双 640×480）与 **RG DS Plus**（双 1024×768），固件 BananaOS 0.8.1。不覆盖 v0.2、不改掌机现有安装、不改动通用移植框架。

从固件源码确认的硬件差异：

| 项 | RG DS | RG DS Plus | 证据 |
|---|---|---|---|
| 单屏分辨率 | 640×480 | 1024×768 | `rk3568-anbernic-rg-ds.dts` / `rk3568-anbernic-rg-ds-plus.dts` |
| 右摇杆 | 真实右摇杆（`ABS_RX/ABS_RY` 有效） | 无，ADC 多路复用空闲通道（幽灵轴） | `mod_BananaOS.txt` 两套映射 |
| 触屏 | 双 gt911 | 仅下屏 gt911 | DTS |
| 震动内核风险 | 同风险 | 同风险 | `rocknix-singleadc-joypad.c` |

## 2. 适配设计

### 2.1 启动层（`launch.sh`）

```sh
RGDS_BOARD=$(/usr/libexec/banana/board 2>/dev/null || true)
export RGDS_BOARD
if [ "$RGDS_BOARD" = rgds ]; then
    export RGDS_PANEL_W=640 RGDS_PANEL_H=480
else
    export RGDS_PANEL_W=1024 RGDS_PANEL_H=768
fi
...
if [ "$RGDS_BOARD" = rgds-plus ]; then
    BANANA_PAD_KEY=BANANA_PAD_MAPPING_ONE_STICK
else
    BANANA_PAD_KEY=BANANA_PAD_MAPPING
fi
export SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS=1
export BALATRO_PM_SKIP_RUMBLE=1
```

保留 v0.2 已验证的全部开关：`SDL_VIDEODRIVER=offscreen`、`SDL_BANANA_PANELS=side`、`SDL_AUDIODRIVER=alsa` / `ALSOFT_DRIVERS=alsa`、`BALATRO_DUAL_EVDEV_TOUCH=0`、`SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS=1`、`BALATRO_PM_SKIP_RUMBLE=1`，**不写 `rumble_enable` sysfs**（避免 ABBA 自死锁）。诊断行新增 `board=` / `panel=` / `window=`。

### 2.2 SHA-256 寻址的 Lua 补丁载荷

| 文件 | SHA-256 | 改动 |
|---|---|---|
| `conf.lua` | `b7ed2df3d42145c77ac55055b38a43bcb1900d95e30dc3dd91a2f12eff97eddc` | 窗口按 `2*RGDS_PANEL_W × RGDS_PANEL_H` |
| `rgds_dual.lua` | `210dcd2dcdfb50c2bcb32f12ee0014479d8770318938d63ca1e9ac948d15701a` | `S = W/1024`，`setMode` / `setScissor` / `translate` / `scale(S)`，日志 `physical=` / `scale=` |
| `rgds_input.lua` | `afc5f7966818eef53490db94b30dc242e56e1d58d6ea8d570ff5131248f0e189` | 输入坐标按 `1/S` 反缩放回逻辑 1024×768 |

`installer/main.lua`、`recipe.lua`、`build-id.txt`、`CHECKSUMS.sha256`、`build-manifest.json` 同步重建；`recipe.id` = `401f43a05fc63c6f6e7c36d26c2163a89e4cf63822634e3d7830f08ebf2b5a42`。

## 3. 离线与构建校验

| 检查 | 结果 |
|---|---|
| 包内 `CHECKSUMS.sha256` | 53/53 通过 |
| 安装器从正版 `1.0.1o-FULL Balatro.exe` 离线 materialize | 312/312 逐项一致 |
| Lua 括号/语法平衡 | 通过 |
| ZIP 条目数 | 67（含 Ports 菜单封面） |
| ZIP 大小 / SHA-256 | 2,706,489 B / `e02e843ca943131806012a5ed7cba67adbedb9cb03325925f96c8f49d41c03b9` |
| 原 v0.2 包 | 未修改 |

## 4. 虚拟机验证

环境：Hyper-V Ubuntu 22.04（`172.18.74.246`）+ QEMU aarch64 + Xvfb/llvmpipe。

### 4.1 QEMU aarch64：`launch.sh` 双板型诊断

| 板型 | `board=` | `panel=` | `window=` | 手柄/震动 |
|---|---|---|---|---|
| `rgds` | `rgds` | `640x480` | `1280x480` | `pad_background_events=1 pad_config=set rumble_skip=1 rumble_sysfs=untouched` |
| `rgds-plus` | `rgds-plus` | `1024x768` | `2048x768` | 同上 |

真实 LÖVE 安装器 3.5 s 完成 312/312，`ready.txt=401f43a0…`。

> QEMU virtio GPU 无真实双 DSI，补丁 SDL2 报 `SDL_BANANA_PANELS: two panels not found` 属预期；因此游戏本体渲染改用 Ubuntu 虚拟机 Xvfb + 真实 LÖVE 引擎验证缩放与视口，而不是伪造 DSI。

### 4.2 真实 LÖVE 引擎：双板型渲染

| 板型 | `drawable` | `physical` | `scale` | 帧率 / drawcalls | Lua 报错 |
|---|---|---|---|---|---|
| RG DS | `1280 480` | `1280x480` | `0.625` | 37.5 fps / 86 | 0 |
| RG DS Plus | `2048 768` | `2048x768` | `1` | 32.4 fps / 87 | 0 |

音频路径因虚拟机无 ALSA 设备设 `ALSOFT_DRIVERS=null`，仅用于避免 OpenAL 阻塞；真机仍走 ALSA。

### 4.3 验证边界（重要）

虚拟机**不能**覆盖：真机双 DSI offscreen 呈现、下屏物理触摸、真实手柄串键与震动、长时稳定性。

### 4.4 RG DS Plus 真机验证（v0.3 正式包，2026-12-23）

从 Ports 菜单启动（SSH 经 `run-port` 会因固件 DRM master 限制报 `SDL_BANANA_PANELS: can't show a buffer (no DRM master?)`，属预期，必须从菜单启动）：

| 判据 | 结果 |
|---|---|
| 会话 | `logs/20261223-191559-1232.log`，19:15:59 → **19:20:45（286 s）** |
| 启动层 | `board=rgds-plus panel=1024x768 window=2048x768`、`pad_background_events=1 pad_config=set rumble_skip=1 rumble_sysfs=untouched` |
| 安装器 | `status=installed build=401f43a0…`，`ready.txt` 一致 |
| 渲染 | `drawable 2048 768`、`physical 2048x768 scale 1`，27 组 perf/input，平均 43.8 fps（峰值 51.7）、VmHWM 312 MB |
| 交互流程 | 106 次 native 输入事件；MENU → BLIND_SELECT → 打牌 → SHOP → PLAY_TAROT → MENU |
| 退出 | **`love_exit_rc=0`**，无 crash / lua-error（0 错误） |
| 内核/震动 | `rumble_enable=1` 全程未写、无长震、SSH 全程可达、pstore 空、无 panic；sysctl 已 arm |
| 包完整性 | 53/53 OK、0 FAILED；正版 EXE `0d75fe16…93f47` 未变 |

此前 v0.2 基线已通过两轮真机（198 s + 65 s，`love_exit_rc=0`，零卡死、零长震）；v0.3 保留了相同的启动层安全开关并补齐动态视口缩放。

- RG DS：**仅完成静态适配、离线全量校验与虚拟机渲染验证，尚未真机验收**。首装请检查启动日志中 `board=rgds` / `panel=640x480` / `window=1280x480`，运行日志中 `physical 1280x480 scale 0.625`，并保留可随时硬重启的条件。

## 5. 发布元数据

- Git tag：`v0.3-bananaos`
- Release asset：`Balatro.for.RGDS.and.RGDSplus.BananaOS-0.8.1.zip`
- 上游 r4.5 / v0.2 资产保持原样，可继续下载。

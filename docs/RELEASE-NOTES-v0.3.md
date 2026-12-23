## Balatro for RG DS & RG DS Plus — BananaOS 0.8.1（v0.3 双机适配包）

一份 ZIP 同时适配 **Anbernic RG DS**（双 640×480）与 **RG DS Plus**（双 1024×768）。启动时按 `/usr/libexec/banana/board` 自动识别机型，派生窗口尺寸、逻辑视口缩放与手柄映射；RG DS 保留真实右摇杆，RG DS Plus 屏蔽空闲的 `ABS_RX/ABS_RY` 幽灵轴。

**重要：本 Release 不包含 Balatro 游戏本体。** 请自行购买正版 Windows 版 `Balatro.exe`，解压后放入 `Ports/BalatroDual/gamedata/Balatro.exe`。

### 安装

1. 下载 `Balatro.for.RGDS.and.RGDSplus.BananaOS-0.8.1.zip`（约 2.6 MB，仅适配包）。
2. 升级前备份 `Ports/BalatroDual/saves/` 与 `Ports/BalatroDual/gamedata/`；覆盖时合并目录，**不要**删除整个 `BalatroDual`。
3. 解压到内存卡游戏数据分区根目录，合并 `Ports/` 文件夹（含菜单封面 `Ports/media/box/Balatro for RGDSplus.png`）。
4. 只复制正版 `Balatro.exe` 到 `Ports/BalatroDual/gamedata/Balatro.exe`。
5. 从 Ports 菜单启动 **Balatro for RGDSplus**，首次启动离线校验并生成缓存，期间请勿断电。

### v0.3 相对 v0.2 的改动

- `launch.sh`：新增 `RGDS_BOARD` / `RGDS_PANEL_W/H` 板型派生，按机型选择 `BANANA_PAD_MAPPING` 或 `BANANA_PAD_MAPPING_ONE_STICK`，诊断行新增 `board=` / `panel=` / `window=`；保留 `SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS=1` 与 `BALATRO_PM_SKIP_RUMBLE=1`（不写 rumble sysfs）。
- 重建 3 个 SHA-256 寻址 Lua 补丁载荷：`conf.lua`（`b7ed2df3…` 窗口按板型）、`rgds_dual.lua`（`210dcd2d…` `S=W/1024` 等比缩放）、`rgds_input.lua`（`afc5f796…` 输入 `1/S` 反缩放）；同步 `installer/main.lua`、`recipe.lua`、`build-id.txt`、`CHECKSUMS.sha256`、`build-manifest.json`，`recipe.id=401f43a0…`。
- 包内说明 `README.zh-CN.md` / `TROUBLESHOOTING.zh-CN.md` 更新为双机说明。
- 旧版 `Balatro.for.RGDSplus.BananaOS-0.8.1.zip`（v0.2）资产仍保留，随时可回退。

### 校验与验证

- 离线：`CHECKSUMS.sha256` 53/53、312/312 安装器 materialize、Lua 语法平衡、ZIP 67 条目、SHA-256 `e02e843c…1c03b9` 全部通过。
- QEMU aarch64 双板型 `launch.sh` 诊断：`rgds panel=640x480 window=1280x480`、`rgds-plus panel=1024x768 window=2048x768`；`pad_background_events=1 pad_config=set rumble_skip=1 rumble_sysfs=untouched`。
- Ubuntu 虚拟机真实 LÖVE 引擎：RG DS `drawable 1280 480` / `physical 1280x480 scale 0.625` / 37.5 fps / 86 drawcalls；RG DS Plus `drawable 2048 768` / `physical 2048x768 scale 1` / 32.4 fps / 87 drawcalls；均零 Lua 报错。
- 真机：RG DS Plus 已通过 **v0.3 正式包 286 s 实测**（19:15:59 → 19:20:45，`love_exit_rc=0`，`physical 2048x768 scale 1`，106 次输入事件、平均 43.8 fps、零 Lua 错误、零卡死、零长震、`rumble_enable=1` 未写、pstore 空）；此前 v0.2 基线两轮 198 s + 65 s 亦全过。**RG DS 尚未真机验收**，仅完成静态适配、离线全量校验与虚拟机验证。详情见 `docs/Balatro_双机适配与虚拟机验证_v0.3.md`。

### 许可

原创适配 © 2026 Blood_roc，非商业许可，见 `LICENSE-Project.md`。PortMaster 模块为 MIT，LOVE 运行时保留原许可证。本项目不提供游戏本体或任何相关权利。

# common/input — 跨平台手柄输入（namespace `Pad`）

给 Zan 游戏补原生手柄：统一按钮/摇杆 API、热插拔、多手柄、震动、按钮提示图标的布局区分、
`Game.Foundation.InputMap` 对接、老游戏键码桥、即时模式 UI 焦点导航。
**纯游戏侧 Zan 代码**，不改 `zan-lang`：macOS 用 `[DllImport("objc")]` 调 GameController.framework，
Windows / Linux 用 `Interop.Load` + `Interop.Symbol` 运行期加载 XInput / libc。

```
common/input/
  src/        核心库（游戏 build 传这个目录）。不依赖 Gui 包，可单独交叉编译
  kit/        common/kit 的可插适配：KitFocus（焦点按钮/焦点框/提示条）。只有用 Kit 的游戏才传
  tests/      run.sh 无头测试（196 项）；cross.sh 交叉编译检查
  tools/      probe.sh 实机探针 + 焦点格演示窗口
```

> ⚠ 不要把整个 `common/input` 传给 zanc（会把 tests/tools 的 Main 一起编进去），只传 `common/input/src`（和可选的 `common/input/kit`）。

## 各平台状态

| 平台 | 后端 | 状态 |
|---|---|---|
| macOS arm64 | GameController.framework（`MacBackend`，objc DllImport） | **已运行，未接真手柄**：本机没有手柄。已验证 framework 加载、`[GCController controllers]` 轮询、无手柄时 0 个、无 Cocoa 主循环时也不崩；`--publish --link-mode static` 构建正常。按钮/轴映射按 Apple 文档写，**需要接一个 Xbox / DualSense 实测一次**（`./tools/probe.sh`）。 |
| macOS x64 | 同上 | 无头测试在 Rosetta 下通过。交叉编译需 `ZAN_LIB_PATH=$(xcrun --show-sdk-path)/usr/lib`（Zan 的 x64 工具链没带 `libobjc.tbd`）。 |
| Windows x64 | XInput（`xinput1_4.dll` → `xinput1_3.dll` → `xinput9_1_0.dll`，`XInputBackend`） | **未实测**。win-x64 交叉编译通过；macOS 上 Init 安全返回 false。 |
| Linux / Steam Deck | evdev `/dev/input/event*`（`EvdevBackend`） | **未实测**。linux-x64 / linux-arm64 交叉编译通过；ioctl 编码、轴归一化、北/西键映射、忽略列表有单测。 |
| 其它 / 失败 | `NullBackend` | 永远 0 个手柄，游戏照常用键鼠。 |

震动：XInput 有、evdev 有（FF_RUMBLE，未实测）、**macOS 没有**（需要 CoreHaptics + block 回调，`Pads.Rumble` 返回 false）。
Guide/Home 键：macOS 有（`buttonHome`），evdev 有（`BTN_MODE`），XInput 拿不到。

## API 速查

```zan
using Pad;

Pads.Init();                       // 自动选后端；PAD_BACKEND=none|virtual|mac|xinput|evdev 可强制
Pads.Init(new VirtualBackend());   // 注入（测试 / 自动演示）
Pads.Update(dtSeconds);            // 每帧一次，读手柄之前
Pads.Shutdown();

Gamepad g = Pads.Any();            // 所有手柄合并（单人游戏用这个）
Gamepad p2 = Pads.Get(1);          // 指定槽位 0..3（热插拔时其它手柄不挪位）
g.Down(Btn.South) / g.Pressed(Btn.South) / g.Released(Btn.South)
g.LX() g.LY() g.RX() g.RY()        // -1..1，+Y 向下；径向死区 g.stickDeadzone = 0.2
g.LT() g.RT()                      // 0..1；Btn.LT/RT 是 >0.5 的数字化
g.NavDown(Btn.Up) / g.NavPressed(Btn.Up) / g.NavRepeat(Btn.Up)   // 十字键 + 左摇杆，带滞回与连发
g.JustConnected() / g.JustDisconnected() / g.connected / g.name / g.layout
Pads.Count() / Pads.First() / Pads.LastActive()
Pads.Rumble(slot, low, high, seconds)  // slot=-1 全部；自动停；Pads.rumbleEnabled / rumbleScale
```

按钮按**物理位置**命名：`South East West North LB RB LT RT Back Start LS RS Up Down Left Right Guide`。
South = Xbox A / PS × / Switch B。

**提示图标**：

```zan
int lay = Pads.ActiveLayout();          // Layout.Xbox / PlayStation / Switch / SteamDeck / Generic
Glyph.Label(lay, Btn.South)             // "A" / "×" / "B"
Glyph.Ascii(lay, Btn.North)             // 位图字库缺 ×○□△ 时用 "Triangle"
Glyph.Key(lay, Btn.LT)                  // 图集查表键 "xb_lt" / "ps_lt" / "ns_lt" / "sd_lt"
Glyph.Color(lay, b)                     // 圆底颜色
Pads.UsingPad()                         // 玩家正在用手柄？（收到键鼠事件时调 Pads.NoteKeyboard()）
Pads.layoutOverride = Layout.PlayStation;   // 外部告知真实类型（Steam Input / 设置菜单）
Pads.swapConfirm = true;                // 东键确认（日式），影响 ConfirmButton/BackButton/FocusNav
```

### 接 InputMap（语义动作）

每个手柄绑定在 InputMap 里占一个虚拟键码（`PadActions.KeyBase` 以上）并走 `ProcessKey`，所以**键盘与手柄对同一动作是 OR**，不会互相打断，也不会多出边沿。

```zan
InputMap map = new InputMap();
map.BindKey("jump", 32);
PadActions pa = new PadActions(map, -1);          // -1 = 任意手柄；0..3 = 指定槽位（本地多人）
pa.Bind("jump", Btn.South).BindStick("right", Axis.LX, 1).BindStick("left", Axis.LX, -1);
pa.BindStandard("up", "down", "left", "right", "ok", "cancel", "pause");   // 十字键+左摇杆/南/东/Start
// 每帧：map.BeginFrame(); …键盘 map.ProcessKey…; Pads.Update(dt); pa.Update();
map.Pressed("jump"); map.Value("right");          // 摇杆模拟量（键盘按住时为 1.0）
pa.ButtonFor("jump");                             // 提示图标用
```

### 老游戏：键码桥（不用改游戏逻辑）

现有游戏大多在 `IGuiHostLoop.Event(host, kind, code)` 里直接处理键码。`KeyBridge` 把手柄翻译成同样的事件：

```zan
KeyBridge kb = KeyBridge.Default();   // 十字键/左摇杆→方向键(37-40, 带连发)，南→回车13，东→Esc27，Start→Esc27
kb.Map(Btn.West, 72).Map(Btn.North, 80);   // 按游戏改
// Update 里：
Pads.Update(sec);
int n = kb.Collect(); for (int i = 0; i < n; i++) { this.Event(host, kb.Kind(i), kb.Code(i)); }
```

同一键码被多个按钮映射时按引用计数，只发一次按下/抬起。失焦时 `kb.ReleaseAll()` 补发抬起。

### UI 焦点导航（FocusNav / KitFocus）

`FocusNav` 不依赖任何 UI 库：控件每帧登记矩形，方向键在控件间按**空间位置**移动（同行/同列优先），确认键激活，返回键给 `Back()`。
用上一帧的布局导航（即时模式通常做法）；鼠标一动就隐藏焦点框、焦点跟随悬停；第一次按方向/确认只亮出焦点不触发。
控件可带稳定键（`nav.Item("play", …)`），列表增删后焦点不跳。

**换屏**：调 `nav.Reset()`（或 `KitFocus.Reset()`）。自本版本（2026-11-27 修复）起：
- `Reset()` 会作废本帧已读到的确认 / 返回 / 移动，同一帧换屏后新屏控件不会被同一次按键连锁激活；
- `Reset()` 后立刻 `SetFocus(i)` / `SetFocusKey(k)` 有效：焦点记为待定，新屏布局登记出来后落地（越界夹到最后一个）；换屏首帧（还没有布局）按确认不会触发。

> 用过旧版的游戏可以删掉绕行：survivors 的 `Game.navFrozen`（冻结一帧）和"等登记一帧再 SetFocus"都不再需要。保留也不会出错（行为兼容，有回归测试）。

用 `common/kit` 的游戏直接用 `kit/KitFocus.zan`（只读调用 `Kit.Ui`，不改 Kit）：

```zan
// Render 里，Ui.Begin 之后：
KitFocus.Begin(mx, my);
if (KitFocus.Button("play", x, y, w, h, "开始", col, true, 22)) { … }   // 代替 Ui.Button，鼠标/手柄/键盘都能按
int id = KitFocus.Region("card3", x, y, w, h);                          // 牌、格子等非按钮
if (KitFocus.Nav().Activated(id)) { … }
if (KitFocus.Back()) { … }
KitFocus.HintBar(40, 680, Pads.ConfirmButton(), "确认", Pads.BackButton(), "返回");
KitFocus.End();
// Event 里键盘：KitFocus.Nav().FeedKey(code); Pads.NoteKeyboard();
// 换界面：KitFocus.Reset();
```

`./tools/probe.sh` 窗口下半部是一个 2×3 菜单的完整示例；`PAD_PROBE_SHOT=out.bmp ./tools/probe.sh` 用虚拟 DualSense 自动走焦点并截图。

## 接入一个游戏（以 ddz 为例，已在 /tmp 副本里编译验证）

1. `build.sh`：zanc 参数里在 `../common/kit` 后加 `../common/input/src`（用 KitFocus 再加 `../common/input/kit`）。**1 处**
2. `main.zan`：**6 行**
   ```zan
   using Pad;
   KeyBridge kb;                                             // Loop 字段
   Pads.Init(); this.kb = KeyBridge.Default();               // Start
   Pads.Update(sec);                                         // Update，算出 sec 之后
   int pn = this.kb.Collect(); for (int i = 0; i < pn; i++) { this.Event(host, this.kb.Kind(i), this.kb.Code(i)); }
   public void Stop(GuiHost host) { Pads.Shutdown(); }
   ```
3. 这一步之后，游戏里所有"键盘能做的事"手柄都能做（方向/回车/Esc + 自定义 `kb.Map`）。
   **鼠标专属操作**（ddz 的点牌、各种按钮）还需要逐屏把 `Ui.Button` 换成 `KitFocus.Button`、可点区域加 `KitFocus.Region` —— 这是"完全支持手柄"的真正工作量，按屏估算，每屏 5–20 行。
4. 提示文字：键盘提示改成 `Pads.UsingPad() ? Glyph.Hint(Pads.ActiveLayout(), Btn.South, "出牌") : "空格 出牌"`。

## Steam Input 兼容说明

- **Steam Deck / SteamOS**：Steam Input 总是开着，游戏看到的是 Steam 虚拟手柄（evdev，Valve `28DE:11FF`，Xbox 布局）。
  SteamOS 设 `SteamDeck=1`，此时布局报 `Layout.SteamDeck`（A/B/X/Y 与 Xbox 同位）。Steam 同时露出的原始 Valve 硬件节点会被忽略，避免一人两手柄。
- **Steam 设置的 `SDL_GAMECONTROLLER_IGNORE_DEVICES`**（Steam Input 接管的物理手柄 VID/PID 列表）在 evdev 后端里被遵守。
- **Windows**：XInput 看不到 PS / Switch 手柄。商店页要标 PS 支持，就在 Steamworks 后台把 PlayStation / Switch 的 Steam Input 设成**默认开启**（Steam 会把它们虚拟成 XInput 手柄），Xbox 设成"使用游戏原生支持"。
- **图标**：经 Steam Input 虚拟后一律是 Xbox 布局。要显示真实 PS/Switch 图标，需要 Steamworks 的 `ISteamInput::GetInputTypeForHandle`（属于 `common/steam`），拿到后设 `Pads.layoutOverride`。本库只留了这个接口。
- **Steamworks 后台建议**：默认配置选 "Gamepad"（游戏原生 XInput 风格），勾选 "Full Controller Support"前需逐屏完成焦点导航与提示图标（见上文第 3、4 步）。Deck Verified 还要求文字输入时弹出屏幕键盘（`ISteamUtils::ShowFloatingGamepadTextInput`，不在本库范围）。
- **macOS**：Steam 在 macOS 上不虚拟手柄，GameController 直接读物理手柄；布局由 `productCategory` 判断（DualSense/DualShock/Switch Pro/Xbox）。

## 测试

```bash
./tests/run.sh          # 无头：VirtualBackend 注入，196 项（边沿/死区/扳机/热插拔/多手柄合并/连发/震动/布局图标/InputMap/KeyBridge/FocusNav（含换屏回归）/后端纯函数/各平台 Init 安全失败）
./tests/cross.sh        # 交叉编译 win-x64 / linux-x64 / linux-arm64 / macos-x64
./tools/probe.sh        # 实机：开窗显示每个槽位的按钮与轴，按键打印到 stdout，North 键测震动；PAD_PROBE_SEC=秒数 自动退出
```

**接上真手柄实测时**（macOS / Windows / Deck 各一次）：跑 `./tools/probe.sh`，依次按全部按钮、推两个摇杆到四个方向、按北键测震动、拔插一次，
把 stdout 贴进本节，重点确认：南/东/西/北位置是否正确（尤其 evdev 的 PS/Switch 手柄）、摇杆 Y 轴方向（向下应为正）、扳机 0..1。

## 已知风险

- 三个后端**都没有接真手柄跑过**（本机无手柄；Windows/Linux 无机器）。映射按官方文档和内核源码写，最可能出错的是 evdev 北/西键（不同内核驱动约定不同）与老 hid-sony 驱动（右摇杆在 ABS_Z/RZ，未适配）。
- macOS x64 下经 delegate 调 libobjc 会崩（Zan 引擎问题，arm64 正常），因此 objc 改走 DllImport；XInput / libc 仍走 delegate（x64 上调普通 C 函数实测正常，但 XInput 本身未实测）。
- macOS GameController 只在窗口在前台时有输入（系统行为）。
- Windows 从 macOS 交叉编译 GUI 程序时，Zan.Gui 自身报错（`AtomicInt.NativeExchange`，引擎问题，与本库无关）；核心库不依赖 Gui，单独交叉编译正常。
- 键码桥只能覆盖"键盘能做的事"；鼠标专属交互必须逐屏接 FocusNav。

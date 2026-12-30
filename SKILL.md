---
name: drivemaster-cdd5-linear-motor
description: 用 DriveMaster for Rexel（清能德创 CDD5-PN / CoolDrive D5 伺服驱动器）调试直线电机的完整流程、判据与踩坑：串口连接 COM6、恢复出厂、应用向导填电机/编码器参数、寻相（首次默认、失败改换相使能重试）、电机试运行、完成、伺服参数核对，以及配套的本地 PowerShell + Windows UI Automation 操作方法（含可直接复用的脚本）。用户提到 DriveMaster、CDD5、清能德创、CoolDrive D5、应用向导、寻相、直线电机配置/调试/恢复出厂时使用。不适用于高创 CDHD / ServoStudio 2（用 servostudio2-linear-motor）。
agent_created: true
---

# DriveMaster（清能德创 CDD5-PN）直线电机调试

## 适用与前置

- 软件：**DriveMaster for Rexel V2.0.167**（清能德创 CoolDrive D5 / CDD5-PN 伺服驱动器调试工具，WPF）。
- 调试口：驱动器 Type-C/USB 转串口 **CH343 → COM6**，串口参数在软件里选 COM6、**模块地址 0**。
  - DriveMaster 串口协议是**自定义二进制**（`SerialCommu.Contracts.dll`/`dm_ffi.dll`），**不是**高创 VarCom ASCII；对 COM6 发文本（`MOTORTYPE` 等）任何波特率都无应答，别浪费时间。改参数只能走 GUI。
- 驱动器型号示例：`CDD5-010A-PN-RS`（额定 10A，PROFINET 款），软件版本常见 `V3.0.1.00`，参数版本 `1.0.0.7`。
- 配套技能：`windows-ui-automation`（UI Automation 通用规则与 `uia_lib.ps1`；本技能 `scripts/` 里的脚本依赖它，已内置一份 `uia_lib.ps1` 时按 `$PSScriptRoot` 引用）。
- 脚本坐标系：按 **1920×1080、DriveMaster 最大化、中文界面** 校准（用 UIA 的 `BoundingRectangle` 定位）；换了分辨率/布局先用 `dm_pageinfo.ps1`、`dm_content.ps1` 重新确认各控件坐标再改脚本里的 `(x,y)`。

## 铁律（先读）

1. 只用本地 PowerShell + UI Automation（+ 个别必须的 user32 鼠标输入），**不用 computer-use 虚拟桌面、不提权、不装软件**。
2. **每次操作前后读状态验证**：按钮前后 `Enabled`、状态栏 `stateButton.Name`、底部位置/电流/速度；不符即停。
3. **涉及硬件的动作必须先获得用户明确确认**：连接、写入参数、恢复出厂、使能、寻相、试运行、断电保存。
4. **配置新电机的固定顺序**：连接驱动器 → **第一步恢复出厂设置** → 应用向导填参数 → 寻相 → 试运行 → 完成 → 核对参数。
5. 电机参数只按铭牌/规格表填，不沿用上一台；**反电势、电阻、电感都用 L-L（线值）**，动子质量取**线圈组件重量**（不含磁轨 kg/m）。
6. 找不到控件/页面结构变了 → 停下反馈，不盲点坐标。

## 标准流程

### 0. 确认软件与窗口

```powershell
# 列窗口：进程 DriveMaster2，主窗口 WPF，ClassName=Window，标题 "DriveMaster for Rexel V2.0.167"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts\dm_treelist.ps1
```

- 另有 `ServoStudio`（高创 ServoStudio 2）常驻最小化，**不要**让它占用 COM6。
- DriveMaster 主窗口最大化 Rect ≈ `-9,-9 1938×1038`；被最小化（Rect=-32000）时用 UIA `WindowPattern.SetWindowVisualState(Maximized)` 还原。
- 桌面有其他窗口（WorkBuddy 等）盖住时：点击脚本先把 DriveMaster 置前（`SetForegroundWindow` 失败就 `ShowWindow(6)+ShowWindow(3)` 最小化再最大化），并用 `WindowFromPoint` 校验落点 PID 属于 DriveMaster 再发鼠标事件。

### 1. 连接驱动器（需确认）

1. 主窗口 `connectClick`（连接设备）→ 弹出子窗口「连接设备」（位于主窗口 UIA 子树内的 `ControlType.Window`）。
2. 选 `rbConnectOne`（连接单台设备）；串口下拉框**默认可能是 COM21**，用 `ExpandCollapsePattern.Expand()` 列出 `ListItem`，选 **COM6**，`SelectionItemPattern.Select()` 后回读。
3. 模块地址 `Edit` 值保持 `0`；点 `ButtonOK_OnClick`（连接）。对话框关闭即成功。
4. 验证：`ControlRightClick`/`SoftResetClick`/`AxisModeClick`/`HomeClick`/`MonitorClick` 由 Disabled 变 Enabled；底部出现母线电压（约 320V）、电流、位置读数。`EncoderClick`/`FaultClearClick` 可仍禁用属正常。
- 脚本：`dm_connect.ps1 -Stage before|open|inspect|confirm -ButtonAid ButtonOK_OnClick|after`（before/after 看按钮状态；open 打开对话框并 dump；confirm 点确定）、`dm_combo.ps1 -Y <下拉框的 y 坐标> -Set COM6`（展开下拉框、选指定项、回读；连接对话框里串口下拉框 y≈543）、`dm_set_combo_text.ps1 -X -Y -Text`（可编辑下拉框填文字）。

### 2. 恢复出厂（需确认）

1. 左树点 **伺服参数 → 参数编辑**（树节点 `TreeItem` 无 InvokePattern；用 `dm_click.ps1` 在节点 Rect 中心真实单击）。
2. 页面顶部 `Menu` 有 `导出 / 恢复 / 读取 / 清除标记`；`恢复` 是 ExpandCollapse MenuItem。
3. `ExpandCollapsePattern.Expand()` → 出现子菜单 `恢复当前值` / `恢复所有值`。
4. 调 `InvokePattern.Invoke()` 点 **`恢复所有值`**。
5. 无确认弹窗；数秒内驱动器软复位。判据：日志 `CommuQuality ignored start … reason=SoftReset` → `reset finished!`（约 5–8 s）；状态栏最终出现 `告警：电机未寻相`。
- 脚本：`dm_factory_reset.ps1`（自动展开菜单、点恢复所有值、轮询状态并打印日志尾）。
- 恢复出厂会清 EEPROM：设备型号/名称等被清，日志会出现 `产品型号解析失败，DI、DO、高低压类型和驱动器最大电流可能会解析异常` —— 属正常提示。之前配的电机/编码器/限位等全部回默认。

### 3. 应用向导（需要用户给出电机规格 + 编码器规格）

左树点 **向导 → 应用向导**（`dm_click.ps1`），页面出现新页签「轴1-应用向导」，共 14 步；`下一步`/`上一步` 是底部 Button（Name=下一步，Rect≈1725,906，可 `InvokePattern.Invoke()`）。每步用 `dm_content.ps1` 读字段值。

| 步 | 页面 | 操作 |
|---|---|---|
| 1 | 设备信息 | 只读（设备名称 CoolDrive D5、型号 CDD5-xxx-PN-RS、版本、序列号等）→ 下一步 |
| 2 | 控制接口 | 控制接口 `(E, 总线型)`、电机运动类型 `(12, 直线电机)`（默认已是） |
| 3 | 驱动器 | 主电源 220V/50Hz、能耗制动电阻、过流保护阈值/额定电流（一般保持默认） |
| 4 | **电机** | 逐项填（见下方“电机页字段”）。型号可编辑下拉框填型号名（如 `BFMA06030`） |
| 5 | **编码器** | RadioButton `AB增量脉冲型` / `BISSC`；`线性编码器分辨率` 单位 **nm**。例：1 µm → 填 `1000` |
| 6 | 指令参数 | 电子齿轮比 1:1、分频输出（默认） |
| 7 | 速度限幅 | 正向/反向最大、最高速度、失速/跟随误差阈值（默认；最高速度与第4步“最高速度”联动） |
| 8 | **位置限幅** | **定位完成阈值** 单位 PosUnit(脉冲)：直线电机填 **10 脉冲 × 分辨率** 对应的脉冲数（1 µm → **10**）。判定时间 1 ms 等默认 |
| 9 | 电流限幅 | 正/反向出力 3000‰、电机最大电流、实际最大输出（自动按电机额定/最大换算） |
| 10 | IO | DI/DO 映射（默认） |
| 11 | 控制参数 | 负载惯量比 100%、自动刚度模式、刚度等级 14、电流增益系数 1000（默认） |
| 12 | **寻相参数** | 磁极相位角检测方式 `常规检测方式`；增量编码器霍尔信号检测开关 `禁止霍尔信号检测`；AB 正交脉冲相位关系 `正转时A脉冲超前B脉冲90°`；**动力输出换相设定 默认 `禁止`（首次寻相保持默认）** |
| 13 | **寻相检查** | 见第 4 节 |
| 14 | **运动方向/电机试运行** | 见第 5 节；最后点 `完成` |

#### 电机页字段（第 4 步）与填写口径

| 页面字段（Edit/Combo 坐标相对固定，可用 `dm_set_edits.ps1`） | 示例值（BFMA06030） | 来源/口径 |
|---|---|---|
| 电机型号 (527,203) | BFMA06030 | 铭牌 |
| 电机类型 (627,305) | (12, 直线电机) | 下拉 |
| 极对数 (1152,305) | 1 | 直线电机一般 1 |
| 额定电流 (627,350) | 2.1 Arms | 持续电流 Ic (Arms) |
| 最大电流 (1152,350) | 6.3 Arms | 峰值电流 Ip (Arms) |
| 线绕组电阻 (627,395) | 9.6 Ω | Rm Ω L-L |
| 线绕组电感 (1152,395) | 36 mH | L mH L-L |
| 反电势系数 (627,440) | 41 V/(m/s) | Ke Vpeak/m/s L-L |
| 电机磁极间距 (1152,440) | 30 mm | 磁极距 N-N 2τ |
| 最高速度 (627,485) | 1000 mm/s | 规格表未给时保留现值并告知用户 |
| 额定推力 (1152,485) | 105 N | 持续推力 Fc |
| 最大推力 (627,530) | 270 N | 峰值推力 Fp |
| 动子质量 (1152,530) | 0.7 kg | **线圈组件重量 Mc**，不带磁轨 |
| 允许过载倍数/时间/热时间常数 (627,641 / 1152,641 / 627,686) | 200% / 10 s / 1100 s | 默认；实际最大出力由 最大电流自动换算 |

- 修改方法：UIA `ValuePattern.SetValue()`，改完立刻读回比较；下拉 Edit 用可编辑 ComboBox（`dm_set_combo_text.ps1`）。
- 向导**没有**「推力常数」输入框 → PNU 6279 直线电机推力常数保持 0；需要的话告诉用户可手填 `50000`（50 N/Arms）。

### 4. 寻相（第 13 步，电机会动，必须确认）

**顺序（重要）**：第一次寻相用**默认寻相参数**（第 12 步 动力输出换相设定=`禁止`）→ 点 `开始寻相`。
- 若失败，状态栏变 `故障：磁极定位错误`（日志 `寻相结束:故障:[0xFF05]-磁极定位错误 … 相序错误`），向导会自动退回第 12 步 →
  在第 12 步把 **动力输出换相设定** 从 `禁止` 改为 **`使能`**（下拉项 `(1, 使能,...)`，`dm_set_phaseswap.ps1`）→ 下一步回第 13 步 → 再点 `开始寻相` 重新寻相。
- 成功判据：状态栏最终变 **`正常`**，页面出现 **`驱动器寻相完毕`**，`下一步` 按钮由 Disabled 变 **Enabled**。
- 寻相过程状态序列（正常）：`告警：更改了重上电有效参数` → `初始化状态：PROFINET芯片接口初始化` → `告警：电机未寻相` → 约 20–25 s 后 `正常`。日志：`****开始寻相****` → `Step 1 控制权切换DriveMaster → Step 2 软复位 → Step 3 写试运行参数 → Step 4 伺服使能 → ****寻相结束:驱动器寻相完毕****`。
- 脚本：`dm_phase_start.ps1`（点 `开始寻相` 按钮 Rect 1079,248 162×38 并每秒轮询 stateBar/下一步/弹窗；含超时 70s）。
- 寻相后点 `下一步` → 向导自动再做一次软复位（~4–6 s）→ 进入第 14 步（期间页面短暂显示 `软复位中`/`轴1正在读取参数...`，等 8–10 s 再读）。

### 5. 试运行与完成（第 14 步，电机会动，必须确认）

- 页面「电机试运行」：`速度目标值`（默认 10 mm/s）、`寻相状态`（复位后先显示 未寻相）、按钮 `伺服使能` / `正向` / `反向` / `完成`。
- 按 `伺服使能`（InvokePattern 可用）：约 4 s 内 `寻相状态` 变 **`已寻相`**、stateBar `正常`、控制模式 PV/PV、PWM输出使能；按钮变 `伺服禁止`，正向/反向 Enabled，完成/上一步 Disabled。
- **正向/反向按钮是「按住点动」**：`InvokePattern.Invoke()` 不产生运动（无日志、位置不动）。必须真实**鼠标按下→保持→松开**（`dm_hold_jog.ps1`：user32 `mouse_event` down/up，先 `SetProcessDPIAware()`、校验落点 PID；期间 UIA 轮询速度/位置，超位移保护自动松手）。
  - 实测：按住 ~0.9 s → 速度升到 ~12.9 mm/s、位置 0.0090→9.085 mm、电流峰值 ~0.18 A、状态正常；松手后停住（`速度 0.00`）。
  - 注意：UIA 单次轮询 ~0.7–1 s，位移保护会滞后，行程留足余量；发现异常立即松开鼠标（脚本 finally 里必松开）。
- 按 `伺服禁止` 撤使能：PWM输出封锁、电流 0.000 Arms、位置保持、完成/上一步重新 Enabled。
- 按 `完成`：向导页签关闭，回到伺服参数页；Home 页 当前故障/当前告警 应为 `---`。
- 脚本：`dm_step14.ps1 -Do enable|off|forward|reverse|finish`（enable/off/finish 用 InvokePattern；forward/reverse 仅占位，点动用 `dm_hold_jog.ps1`）。

### 6. 完成后核对参数（必须）

- 页面：**伺服参数 → 参数编辑**（树节点点击）。左侧 `ListBox`（Aid=`listMenu`）分类：所有/驱动器/PROFINET/电机/编码器/…；选中分类后 `DataGrid`（Aid=`listSvrModel`）用 `ScrollPattern` 滚完收集行（脚本 `dm_param_scroll.ps1 -Cat motor|encoder|position`）。
- 期望值（BFMA06030 实测）：

| PNU | 名称 | 当前值（期望） | 默认值 | 单位/说明 |
|---|---|---|---|---|
| 6005 | 定位完成阈值 | **10**（=0.01 mm） | 256 | PosUnit=1 µm |
| 6017 | 编码器通用设定 | 0x00000100 | 同 | |
| 6018 | 磁极相位角检测设定 | **0x00010004** | 0x00010000 | 寻相/换相使能后变化 |
| 6020 | 线性编码器分辨率 | **1000** | 1000 | nm (=1 µm) |
| 6028 | 磁极相位角检测设定2 | **0x00010000** | 0 | |
| 6037 | 电机磁极相位角 | 3140 | 3140 | 0.001 rad（≈3.14 rad）寻相结果 |
| 6040 | 直线电机磁极间距 | **30000** | 30000 | µm (30 mm) |
| 6041 | 电机线绕组电阻 | **9600** | 30300 | mΩ (9.6 Ω) |
| 6042 | 电机线绕组电感 | **36000** | 20800 | µH (36 mH) |
| 6043 | 直线电机动子质量 | **700** | 10000 | mkg (0.7 kg) |
| 6044 | 直线电机反电势系数 | **41000** | 31200 | mV/m/s (41) |
| 6045 | 电机极对数 | 1 | 1 | |
| 6046 | 电机最大出力倍数 | **2571** | 3000 | ‰（自动=最大推力/额定推力=270/105） |
| 6047 | 电机最大电流 | 3000 | 3000 | ‰（3×2.1=6.3 A） |
| 6048 | 电机额定电流 | 2100 | 2100 | mArms |
| 6049 | 直线电机额定推力 | **105000** | 80200 | mN (105 N) |
| 6050 | 直线电机最高速度 | 1000 | 1000 | mm/s |
| 6051 | 电机类型 | 0x000C | 0x000C | 12=直线电机 |
| 6052 | 电机热时间常数 | 1100 | 1100 | sec |
| 6279 | 直线电机推力常数 | 0 | 0 | mN/Arms（向导未填；可手填 50000） |

- 注意「配置」类树页面（位置限幅/电机参数/…）与「参数编辑」**共用同一个文档页签**：打开配置页会替换掉伺服参数页签，核对时需再点一次 参数编辑。
- **定位完成阈值**也可以/更推荐在 **应用向导第 8 步**直接填 `10`（脉冲）；若在「配置→位置限幅」页改：该页显示 mm，填 `0.01` → 点左下 `写入`（`dm_set_one.ps1` + `dm_press_named.ps1 -NameHex '\u5199\u5165'`）→ 再核对 6005=10。恢复出厂会把该值打回 0.256 mm，重配后别忘重设。
- 若写入时页面被切到别的页面（如 PN 参数设置，它的 `写入` 按钮在同位置），会写到别的页去——点写入前先 `dm_content.ps1` 确认当前页标题就是「轴1-位置限幅」。

## 常见故障与处理

| 现象 | 原因/处理 |
|---|---|
| 寻相失败 状态栏 `故障：磁极定位错误`；日志 `[0xFF05] 磁极定位错误 故障码:相序错误` | 电机动力线相序不符：第 12 步把 **动力输出换相设定=使能**（驱动器内部换相）后重新寻相即可（实测有效）；也可物理对调 U/V/W 两相 |
| 寻相没反应/位置不动 | 确认点的是真按钮（Rect 1079,248）；状态栏是否卡在 故障→软复位 阶段（等 6–10 s）；`开始寻相` Enabled 才点 |
| 试运行点 `正向` 无反应 | 该按钮是按住点动，InvokePattern 无效 → `dm_hold_jog.ps1` |
| 状态栏 `告警：更改了重上电有效参数` | 改了重上电生效的参数，正常；向导里的 `下一步`/软复位会生效 |
| 日志 `产品型号解析失败…` | 恢复出厂清 EEPROM 后出现，正常提示 |
| `连接设备` 里串口号是 COM21/COM17 | 手选 COM6（3 个候选：COM21/COM17/COM6） |
| 寻相后页面又显示 `未寻相` | 下一步的软复位后正常现象；使能后即变 `已寻相` |

## BFMA06030 规格（示例电机，有铁芯非冷却型）

| 项目 | 值 | 项目 | 值 |
|---|---|---|---|
| 绕组方式 | C1 | 峰值推力 Fp | 270 N |
| 持续推力 Fc | 105 N | 峰值电流 Ip | 6.3 Arms |
| 持续电流 Ic | 2.1 Arms | 电阻@25℃ Rm | 9.6 Ω L-L |
| 电感 L | 36 mH L-L | 反电势常数 Ke | 41 Vpeak/m/s L-L |
| 推力常数 Kf | 50 N/Arms | 磁极距 N-N (2τ) | 30 mm |
| 线圈允许最高温 | 130 ℃ | 线圈组件重量 Mc | 0.7 kg |
| 磁路重量 Mw | 2.5 kg/m | 磁吸力 Fa | 0.4 kN |

## 脚本清单（scripts/）

| 脚本 | 用途 |
|---|---|
| `uia_lib.ps1` | UIA 基础库（读状态/定位/Invoke/Value/Select/Expand） |
| `dm_treelist.ps1` | 列左树节点（x,y,状态,文字） |
| `dm_click.ps1` | DPI 感知的 user32 真实左键/右键点击（置前、WindowFromPoint+PID 校验） |
| `dm_pageinfo.ps1` / `dm_content.ps1` | 当前页可见控件+文本 / 输入框值+标签（紧凑） |
| `dm_next.ps1` | 点向导「下一步」 |
| `dm_connect.ps1` / `dm_combo.ps1` / `dm_set_combo_text.ps1` | 连接流程、下拉框选择/读选项、可编辑下拉框设值 |
| `dm_factory_reset.ps1` | 恢复所有值 + 状态轮询 |
| `dm_set_edits.ps1` / `dm_set_one.ps1` | 按坐标批量/单个填 Edit 并回读 |
| `dm_set_phaseswap.ps1` | 第12步 动力输出换相设定 → 使能 |
| `dm_phase_start.ps1` | 点开始寻相 + 状态轮询 |
| `dm_step14.ps1` | 伺服使能/伺服禁止/完成（Invoke） |
| `dm_hold_jog.ps1` | 按住正向/反向点动（带位移保护） |
| `dm_press_named.ps1` | 按名称（\u 转义）点任意按钮并读结果 |
| `dm_param_scroll.ps1` | 伺服参数→选分类→滚动收集全部行（motor/encoder/position） |
| `dm_param_search.ps1` / `dm_param_search2.ps1` | 参数搜索框调试用（注意：搜索框 SetValue 不一定触发过滤，以 `dm_param_scroll` 为准） |

所有脚本用法：`powershell.exe -NoProfile -ExecutionPolicy Bypass -File <路径> -参数 ...`；脚本只写 ASCII，中文用 `[regex]::Unescape('\uXXXX')` 生成。

## 参考

- `references/session-2026-12-30-cdd5-bfma06030.md` —— 本次完整实测记录（时间线、状态数值、日志、踩坑与修复）。

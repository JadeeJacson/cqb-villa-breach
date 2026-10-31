# 画质与性能设置层（2026-10-27）

## 这是什么

一层**表驱动**的画质与性能选择层：玩家从主菜单右栏或暂停菜单底栏打开
→「画质与性能」，先挑一档预设（极致性能 / 低画质 / 中 / 高 / 最高画质 / 自定义），
再单独调任意一项。改动**立刻生效**并自动存档。

实现只有四个文件：

| 文件 | 职责 |
| --- | --- |
| `scripts/core/graphics_settings.gd` | 设置表（SCHEMA）、六档预设、运行时落地、跨图适配、存档。autoload 名 `GraphicsSettings` |
| `scripts/ui/graphics_panel.gd` | 面板本体（表驱动生成）。主菜单与暂停菜单共用同一份实现 |
| `tests/verify_graphics_settings.gd` | 契约套件（74 项断言），另有 `tests/shot_graphics_panel.gd` 出图工具 |
| `tests/verify_graphics_maps.gd` | **跨地图实测套件**（192 项断言）：逐张图启动，断言设置真的落到那张图 |

存档写 `user://graphics_settings.cfg`（**独立文件**：不动 `user://settings.cfg` 的既有格式）。
档名由逐项真值反推 —— 玩家手改过任何一项，档位就落回「自定义」。

## 三条设计纪律

1. **默认档逐字等于本层落地前的观感。** 「高」档的每一项都对着当时的出厂值写：
   MSAA 4×、各向异性 8×、阴影贴图 4096、**投影灯数「跟随场景」**、引擎遮挡剔除开、
   房间剔除关、房间灯限流关、远景敌人 15Hz。没有这一条，这一层就成了「随手把别人的验收改掉了」。
2. **「跟随场景 / 跟随项目」是默认值。** 作者写的值在**第一次见到那张图时**抓一次存为基准，
   玩家切到别的预设再切回来时，**回到作者写的那一份**，而不是停在别人的选择上。
3. **只改运行期内存值，绝不 `ProjectSettings.save()`。** 玩家的选择不回写工程文件。

## 预设对照

| 项 | 极致性能 | 低画质 | 中 | 高（默认） | 最高画质 |
| --- | --- | --- | --- | --- | --- |
| 渲染分辨率 | 50% | 80% | 100% | 100% | 100% |
| 放大算法 | FSR 2 | FSR 2 | 双线性 | 双线性 | 双线性 |
| 垂直同步 | 关 | 开 | 开 | 开 | 开 |
| 帧率上限 | 不限制 | 不限制 | 不限制 | 不限制 | 不限制 |
| MSAA | 关 | 关 | 2× | 4× | 8× |
| TAA / FXAA | 关 / 关 | 关 / 开 | 关 / 关 | 关 / 关 | 开 / 关 |
| 各向异性 | 关 | 2× | 4× | 8× | 16× |
| VRS | 开 | 开 | 关 | 关 | 关 |
| 阴影 | 关 | 开 | 开 | 开 | 开 |
| 软阴影过滤 | 极低 | 低 | 低 | 跟随项目 | 极致 |
| 阴影贴图 | 1024 | 2048 | 4096 | 4096 | 8192 |
| 同时投影的灯 | 0 | 1 | 3 | **跟随场景** | 8 |
| 平行光阴影 | 极低 | 低 | 低 | 跟随项目 | 极致 |
| SSAO | 关 | 关 | 开 | 跟随场景 | 开 |
| 辉光 | 关 | 开（弱） | 开（0.32） | 跟随场景 | 开（0.50） |
| 雾 | 关 | 关 | 跟随场景 | 跟随场景 | 跟随场景 |
| 体积雾 / SSR | 关 / 关 | 关 / 关 | 关 / 关 | 关 / 关 | 开 / 开 |
| 色调映射 | 跟随场景 | 跟随场景 | 跟随场景 | 跟随场景 | 跟随场景 |
| 引擎遮挡剔除 | 开 | 开 | 开 | 开 | 开 |
| 房间剔除 / 灯限流 | 关 / 开 | 关 / 关 | 关 / 关 | 关 / 关 | 关 / 关 |
| 低处理器模式 | 开 | 关 | 关 | 关 | 关 |
| 颗粒 / 暗角 | 关 / 关 | 弱 / 弱 | 标准 | 标准 | 标准 |
| 敌人视觉剔除 | 20 米 | 30 米 | 不剔除 | 不剔除 | 不剔除 |
| 敌人表现 LOD | 开 | 开 | 开 | 开 | 开 |
| 远景敌人刷新率 | 4 Hz | 6 Hz | 10 Hz | 15 Hz | 30 Hz |

「同时投影的灯」默认是**跟随场景**而不是写死 4 盏：别墅正位本来就有自己的限额 4 盏，
商场与北仓本来是全灯投影 —— 写死一个数就等于替那几张图改了一件事。

## 32 项设置逐项

- **显示与分辨率**：渲染分辨率 / 放大算法 / 垂直同步 / 帧率上限
- **渲染与抗锯齿**：MSAA / TAA / FXAA / 各向异性过滤 / VRS
- **阴影**：阴影总开关 / 软阴影过滤 / 阴影贴图尺寸 / 同时投影的灯 / 平行光阴影 / 平行光阴影精度
- **环境效果**：SSAO / 辉光 / 辉光强度 / 雾 / 雾浓度 / 体积雾 / 屏幕空间反射 / 色调映射
- **性能预算**：引擎遮挡剔除 / 房间遮挡剔除 / 房间灯限流 / 低处理器模式 / 胶片颗粒 / 暗角
- **敌人与骨骼**：敌人视觉剔除距离 / 敌人表现 LOD / 远景敌人刷新率

每一项都有自己的说明文字（鼠标移到控件上会显示在面板里）。

### 一项被删掉：SSAO 质量（2026-10-27 实测）

Godot 4.7 的 `Environment` **已经没有 `ssao_quality` 属性**。实测
`ClassDB.class_get_property_list("Environment")` 里只有 `ssao_enabled / radius /
intensity / power / detail / horizon / sharpness / light_affect / ao_channel_affect`；
质量挪到了 `RenderingServer.environment_set_ssao_quality(quality, half_size,
adaptive_target, blur_passes, fadeout_from, fadeout_to)` —— 那是个**渲染服务器级**的调用，
还要一并写五个**读不回来**的采样参数。

摆一个「只改质量、实际会把采样参数一起改掉」的假旋钮给玩家，比不给更糟，所以这一项删了。
设置项从 33 项变成 **32 项**。

### 三个「面板上有、引擎里没落点」的项（2026-10-27 补齐）

逐项核对引擎 API 时发现三个旋钮其实没落地，已修：

| 项 | 之前的毛病 | 现在的落点 |
| --- | --- | --- |
| FXAA | 只写了工程设置 `rendering/anti_aliasing/quality/screen_space_aa` —— 那只对**新建**视口生效，运行期不落地 | `Viewport.screen_space_aa`（`SCREEN_SPACE_AA_FXAA`） |
| VRS | **完全没落地**，改了不起任何作用 | `Viewport.vrs_mode`（关闭 / 纹理分级 / XR）。4.7 的枚举只有这三档，所谓「几档」由 `vrs_texture` 的渐变决定，所以选项收敛成**关闭 / 开启**两档 |
| 低处理器模式 | **完全没落地** | `OS.set_low_processor_usage_mode()`。4.7 的 `OS.LowProcessorMode` 枚举没有暴露给 GDScript，只剩 int；实测 `0` = 不进入低处理器模式，`1/2/3` 都进入，取最温和的 `1` |

回归里现在逐项断言这三位的**可观测结果**（`vp.screen_space_aa`、`vp.vrs_mode`、
`OS.is_in_low_processor_usage_mode()`），不是断言「代码里写过」。

## 跨地图：适配到什么程度（2026-10-27 实测）

七张图逐张实跑（`tests/verify_graphics_maps.gd`，192 项断言全过，引擎错误 0）。
**入口一律走玩家真正走的那条路**：正位四张图走 `main.tscn`（北仓与商场在 `main.gd` 里
重定向到各自的正式关卡场景），经典三张图走 `legacy_*_mission.tscn`。

| 图 | 入口 | WorldEnvironment | 阴影预算节点 | 房间灯限流机制 | 房间遮挡剔除机制 |
| --- | --- | --- | --- | --- | --- |
| 别墅 · 正位 | `main.tscn`（任务 0） | 有（`villa_living_builder`，ACES） | **有**（外景 builder 自带） | 无 | 无 |
| 北仓 · 重置 | `main.tscn` → `depot_reset_mission.tscn` | 有（`depot_reset/geometry`，FILMIC） | 无 → 设置层补一个 | 无 | 无 |
| 商场 · 重制 | `main.tscn` → `mall_reset.tscn` | 有（`mall_reset_runtime`，FILMIC） | 无 → 设置层补一个 | 无 | 无 |
| 双环旅馆 | `main.tscn`（任务 2） | 有（`level_sample_builder`，FILMIC） | 无 → 设置层补一个 | 无 | 无 |
| 经典 · 老夜栖旅舍 | `legacy_motel_mission.tscn` | 有（`level_builder`，FILMIC） | 无 → 设置层补一个 | **有** | 无 |
| 经典 · 老北仓 | `legacy_depot_mission.tscn` | 有（`level_builder`，FILMIC） | 无 → 设置层补一个 | **有** | 无 |
| 经典 · 老商场 | `legacy_mall_mission.tscn` | 有（`level_builder`，FILMIC） | 无 → 设置层补一个 | **有** | 无 |

### 结论：三句话

1. **全局项在七张图上全都生效**：分辨率缩放 / 放大算法 / VSync / 帧率上限 / MSAA / TAA /
   FXAA / 各向异性 / VRS / 阴影总开关 / 阴影贴图 / 软阴影过滤 / 平行光阴影 / 颗粒 / 暗角 /
   引擎遮挡剔除 / 敌人视觉剔除 / 敌人表现 LOD / 远景敌人刷新率。
   跨图回归验的就是「玩家的选择**换图之后还在**」。
2. **环境项在七张图上全都生效**（每张图都有 WorldEnvironment），「跟随场景」回到的是
   **那张图自己的作者值**：别墅 SSAO 开 + 辉光开 + ACES，商场 SSAO 开 + 辉光开 + FILMIC，
   北仓/双环旅馆/经典三张是各自作者写的 FILMIC 值，老三张还带雾。
3. **两项是「图自带机制」，地图没有就是没有**：
   - **房间灯限流**只对三张经典图生效（它们有 `LightBudget` 节点，灯也编进了 `villa_lights` 组）。
   - **房间遮挡剔除**在**当前七张图上一张都不生效** —— 建这个节点的 `level_builder` 现在只服务
     `--legacy-villa` 的老别墅，正位图不走它。制作人早已判它关，这项默认关着。
4. **面板在七张图上都够得着**：每张图的暂停菜单都是自己 `new` 出来的
   （`main.gd` / `depot_reset/mission.gd` / `mall_reset/mall_reset_interface.gd` 各一份），
   所以「设置层接好了」不等于「玩家在这张图上能打开它」。跨图套件逐图查了暂停菜单里
   确实有「画质与性能」入口。

### 为什么不能一律「补节点」

- **房间剔除**要收集该场景的 `Furniture/Props` 房间数据，只有老别墅那套 builder 产出这些容器；
  在别的图上补一个节点，它什么都剔不到。
- **房间灯限流**会把停电变体故意关掉的灯重新点亮 —— 黑色 out 的玩法会坏。
- **阴影预算**则相反：别墅外景本来就有限额 4 盏，商场/北仓本来全灯投影。
  所以采「**地图自带优先、没有才补、跟随场景不补**」：默认档逐字等于每张图今天的样子。

## 跨图适配是怎么做到的（三个坑）

这一层是全局的，但图各有各的机制与生命周期。三处必须显式处理：

1. **`current_scene()` 在新场景的 `_ready` 期间还是上一张图**（Godot 先 `add_child` 再改
   `current_scene`）。谁在新场景的 `_ready` 里调 `apply_scene()` 而不传场景，
   就会把设置落到刚被换掉的那张图上 —— 所以 `apply_scene/apply_budgets/apply_environment/
   apply_actors` 都接受一个可选的场景参数，`main.gd` 传 `self`。
2. **`main.gd` 对北仓·重置与商场·重制是「换完场景直接 return」**，建关路径根本走不到
   `apply_scene()`。所以 autoload 实例侧自己盯着两件事：`_process` 里比对场景是否换了
   （换了就重落一遍），以及 `node_added` 命中 `WorldEnvironment` / 阴影预算节点时延一帧重落。
3. **Godot 的实例 id 是回收复用的**。环境项的「作者值基准」如果存在静态字典里拿实例 id 当键，
   上一张图的环境被释放后，下一张图的环境很可能拿到同一个 id，基准就串台了
   （实测：双环旅馆拿到了北仓的基准，色调映射显示 FILMIC）。基准改存在**节点自己的 meta** 里，
   生命周期跟着节点走。

另外：**别墅的 `ShadowLease` 会自己把软阴影过滤提到 SOFT_HIGH、阴影贴图钉到 4096**，
离场时还原。玩家在面板里选的值必须压过它 —— 所以每帧对一次账：引擎里的活值与我们写下的
值不一致，就说明是**地图自己**改的，按玩家的选择重新落回去，并把活值记成「这张图的作者值」
（「跟随项目」回到的正是它，而不是工程出厂值）。

## 敌人与骨骼：开放了什么，为什么有些没开放

生产里的敌人/队友/人质用的是 `HumanoidRig`（Node3D 关节树）套一个带
**Skeleton3D + AnimationPlayer** 的蒙皮角色（`scripts/characters/locomotion/gameplay_rig.gd`）。
骨骼开销有两个面：GPU 侧的蒙皮与 draw call，CPU 侧的骨骼推进与 IK 解算。

| 旋钮 | 作用面 | 为什么不碰判定 |
| --- | --- | --- |
| 敌人视觉剔除距离 | GPU：超出距离的敌人**只藏外形**，蒙皮与 draw call 直接省掉 | 只写 `MeshInstance3D.visibility_range_end`。碰撞体、命中框、AI、弹道一概不动 |
| 敌人表现 LOD | CPU：远处且静止的敌人降低骨骼推进频率 | 沿用既有 `character_update_budget.gd` 的 tier 机制：移动、交战、瞄准、被抓的一律全速 |
| 远景敌人刷新率 | CPU：只调 tier 1（远离镜头 + 真的不动 + 不在画面里）的推进间隔 | tier 2（被缚/被铐）恒定 4Hz，不给降 |

**故意没开放的**：被缚敌人的骨骼刷新率。`gameplay_rig.gd` 的 `update()` 注释记着一条
已回退的实验 —— 敌人姿态降频会通过**命中框陈旧**改变弹道判定，破坏 hitscan 与全局流的
确定性。「打断腿谈判术」要的就是命中框准，所以那一档不给玩家降。

同理没开放的：渲染方法（Forward+ / Compatibility）与线程模型。它们在引擎启动期决定，
运行期改会让已加载的材质与着色器跟设置对不上 —— 这比不给玩家调更糟。

## 验证

```bash
python tests/run_regression.py --godot <godot> --output F:\Dev\Projects\game-lab\_scratch\regress\<名字> \
  --suites graphics_settings graphics_maps ui
```

- `graphics_settings`（74 项）：设置表结构 / 六档预设覆盖 / 默认档口径 / 运行时落地 /
  环境「跟随场景」往返 / 敌人旋钮不碰判定 / 存档往返 / 面板排版。
- `graphics_maps`（192 项）：逐张图启动七张图，验「签名跨换图存活」与「跟随场景回到
  那张图的作者值」，外加阴影预算、敌人视觉剔除、灯限流与房间剔除开关的送达情况。
  定位单图问题时可以只跑几张：`-- --maps=depot_reset,motel_ring`。
- `ui`（37 项）：两个入口都能打开那一层，面板排版 0 违规。
- `compile`（136 项）：新脚本进 parse 清单。

**headless 证不了什么**：dummy 渲染器量不出画面与帧率。面板出图要用有窗口的跑法：

```bash
godot --path . res://tests/shot_graphics_panel.tscn
```

出图落在 `F:/Dev/Projects/game-lab/_scratch/graphics_panel_*.png`（六个分组各一张，
落盘前先过一遍 `ui_kit.audit()`）。

**尚未实测**：各档在 RTX 4060 上的真实帧率与观感差，以及双环旅馆补了等价环境之后的
实际观感差。这一层把旋钮和落地路径铺好了，档位之间的实际收益仍要实机跑过才能定名。

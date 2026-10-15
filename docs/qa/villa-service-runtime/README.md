> 最新恢复/完整切片回归检查点：见 `../villa-runtime-current/README.md`。当前重新实跑 204/0、旧策略基线 188/0，新策略 Low 的服务翼 339/0、QA 起居翼 291/0，预览输入 14/0。以下保留此前阶段原文和失败记录；不得将此前“最新”段落当作本阶段状态。

> 新阶段提示：局部壁灯策略已接入服务翼，Low 改为保留必要阴影。下列 204/188 是旧检查点成绩，当前修改尚未整体重跑；最新隔离实测和范围见 `../villa-light-isolation/README.md`。

# 服务翼 Godot 原生接入检查点

## 最新状态（本段优先于下方中间记录）

Godot **4.7.2.stable.official.ed1daf0bf**，Linux。重建完成后重新导入，再运行 round5/round6；最终 round6 **204 checks / 0 failed / exit 0**，无 ERROR、SCRIPT ERROR 或 WARNING。round5 的 5 个音频实例退出警告仍保留：测试收尾改用原生产 AudioManager.stop_all() 并等待两帧，未删声音或改生产音频脚本。

- 新增 10 个真实 glTF 模块、69 个网格、28,656 三角形、1,290,348 字节。导入包围盒、共享 PBR/VS_Counter、35 个壳体/地板与运行碰撞对应检查通过。
- 实际生产 Door 的 7 扇新门：关门物理射线阻挡，原生产开门动画后放行；保留旧 p.entry，共 8 扇。锁前/后/侧入口时，实际输入驱动的 Player 各 180 帧都被挡住。
- 5 条路线双向：10 次原生产 Player 输入驱动；20 次原生产 Buddy motor（左右避让各一轮）。导航查询只接受真正抵达目标的路径；房间、落脚支撑及半径 .34m 完整身体足迹都检查。Buddy 未触发 unstuck，未缩胶囊、未改避让/到达策略、行走途中不传送。
- 旧起居翼独立验证 `verify_villa_art.tscn`：**188 checks / 0 failed / exit 0**。仅该切片回归，不是全游戏 745 项回归或四张生产图验证。
- 源另进程重新打开：232 个可编辑服务翼网格、15 张使用中贴图已打包，无外部链接。当前 blend SHA256 `95c97fac38fd53830d5410e457d9ad6258c1d57b2d09e6332545524ba029598d`。原生二进制与 PNG 保存在本轮附件，不是 Git LFS。
- 完整 glTF 有限值/法线/UV/索引/访问器/指纹与破损反例重新通过；静态包络也重跑。这些报告本身不代表游戏通过，游戏证据在 round6/coverage.json。

## 实际渲染检查

原生 Godot **Forward+ / Vulkan / llvmpipe 软件渲染**，8 张实际视口 960×540 PNG 已逐张查看：厨房 Balanced/Low/关灯/手电、设备间、车库、水槽、上层柜前。不是 Blender 图，也不是硬件 FPS。`captures.json` 记录机位/渲染器/开关，`visual-review.json` 记录每张 SHA256 与具体观察。PNG 在本轮附件 ZIP，未假称通过文本工具将 PNG 入 Git。

画面可显示真实模型、PBR、关灯和手电变化；Balanced 有家具/门叶/管线阴影。设备管线阴影仍偏硬/锯齿。**Low 沿用原 Base 策略，关闭除 MoonWindow 外的世界灯阴影，有隔墙串光风险，不作为无漏光验收。**上层柜前机位未覆盖灯后侧/隔墙受光面，日志里的壁灯漏光尚未充分复现，绝不标修复。原生截图为现有生产武器视图，不改人物 agent 的资产。

渲染日志中的缺 icon.svg 是本沙箱未恢复该原文件；不是新运行脚本错误。之前 X11 缺 libXcursor 导致首轮原生渲染无法启动，安装后重跑成功；不以失败轮当成功。沙箱仍缺完整主场景和仓库原字体，故不验收菜单、Esc、中文 UI、发行包。

## 复现与边界

完整仓库运行：

```bash
godot --headless --path . res://tests/verify_villa_service.tscn
godot --headless --path . res://tests/verify_villa_art.tscn
godot --path . res://scenes/dev/villa_service_slice.tscn
# 有图形显示服务时，不加 --headless：
godot --path . res://tests/shot_villa_service.tscn -- --output-dir /outside/repo/service-shots
```

预览 F1/F2/F3 为前/后/侧入口位置重置（只供调试，不是任务入口选择系统），F6 实用灯，F7 Balanced/Low；门交互 F，手电 L。新增预览未进入主菜单，没有敌人/任务循环、失败恢复和发布包验证。构建失败状态有代码提示，但本轮尚未通过原生 UI 注入失败验收。人物分支、main 与旧生产图未修改，PR 保持草稿。

运行依赖是从固定 main 原样恢复的部分文件；本地字体与导入缓存不发布。测试里锁闭入口的 reports.passed=false 是预期反例（不能通过），不是漏报失败。以断言总数和原始记录核对。

## 中间过程（历史记录，非最终状态）

# 服务翼 Godot 接入 / 中间检查点

代码检查点 `279b7ec` 后在 Godot 4.7.2 Linux 原生运行。保留失败，不沿用旧会话数字。

- 初轮：JSON 浮点与 Array.has 的类型严格性导致门参数拒绝；改为明确数值检查和小容差。
- 第二轮：Blender .001 名称在 Godot 中规范化为 _001；按真实节点名匹配，仍要求唯一身份与毫米级 AABB。
- 第三轮：7 扇真实门的阻挡/动画通过，但厨房东通道经导航体素侵蚀断开，4 个往返方向失败。未把邻近断头路径当连通。另发现新统计调用不能把旧门隐藏的 PrimitiveMesh 当 ArrayMesh 访问；仅统计真实导入叶片。
- 岛台本体西移 0.5m（3.6→3.1），配件全部改为本体相对坐标；同步重建原生源与导出。
- 强化：前/后/侧入口封闭时实际输入驱动 Player 均被挡；终点按完整身体足迹进到目标房间，不接受 Buddy 在门边一米到达策略带来的假通过。未修改 Player/Buddy 参数或碰撞层。运行目标与生成入口单独在 runtime JSON，不声称已是生产任务。
- round4 是导出完成前对新碰撞/导航的中间结果：204 项零失败，但有 ObjectDB 清理警告；不能当最终视觉/资产验收。必须等待重建结束并重新导入重跑。

运行依赖经 GitHub MCP 从 main e1126c5 原样恢复；不是完整 git clone。仓库字体未恢复，沙箱仅以系统 NotoSans 临时满足 UI preload，未提交或修改 UI 脚本。因此这轮不验收字体/中文排版/主菜单；缺生产主场景，也不声称 Esc 返回已验收。原生 .blend 通过本地 .gdignore 避免误当运行资产导入，本地字体和导入缓存不提交。

所有结果是无敌人的独立服务翼验证，非敌人战术、任务通关、整栋完成、Windows/4060性能或发行包验收。最终重跑和逐图检查尚待附加。上层漏光未标修复。

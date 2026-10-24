# R3 验收记录

本目录对应 R3 行动接入、后门净空、界面及导出修复。操作和边界见 [MALL-RESET-R3](../../../MALL-RESET-R3.md)。

## 最终结果

官方 Godot **4.7.2.stable.official.ed1daf0bf**；引擎二进制 SHA-256 `cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4`。

| 套件 | 通过 |
|---|---:|
| runtime_integration | 496 |
| actors_integration | 12 |
| player_stairs | 12 |
| buddy_stairs | 12 |
| combat_integration | 9 |
| menu_entry | 6 |
| release_flow | 27 |
| production_entry | 8 |
| 合计 | **582** |

两轮均 0 失败、0 引擎错误。`normal/` 和 `clean-source/` 保存原始日志和 manifest；十个核心源文件指纹一致。无 `.godot` 和新增模型衍生贴图的源码快照先重导入，再运行；该快照不是从远端全仓 fresh clone。最终界面显隐修正后再次复跑；更早一次 clean-delivery 已从无缓存开始完成导入和同样 582 条测试。

`source-sha256.json` 补充所有本轮代码/配置/测试文件指纹；不包含本目录自引用。不要把 headless 的 build_ms、固定步长或流程等待时长当作性能数据。

## 具体覆盖与未覆盖

- 496 条运行时检查含全部商店后门双向站立胶囊扫掠：店内 2m 到门外 0.6m；门外楼梯可合法转弯，不声称所有门后直行 2m 都应无障碍。
- 玩家与真实 Buddy 的六段楼梯双向移动；生产门与子弹命中盒。
- release_flow 用实际 `Enemy.arrest()` 完成九名嫌犯上铐，实际 Evidence.take 及物理出口判据；不等于手动玩完整交火/喊话/按键上铐流程。出口步骤由程序设置玩家位置。
- production_entry 从真实 main 场景切入困难/双人/雨夜/每日固定种子，确认 14 名嫌犯和真实菜单返回；不代表所有难度乘时段组合都做人工通关。
- 旧商场分数、成就和进度未迁移；新记录独立，尚无新图等级校准。
- 并非全仓库旧 verify/ops/UI 套件验收；未合并并行 main。

## 导出门禁

最终 PCK 在空 `--path` 下检查三份 JSON、九份来源 SHA 和八份导入 PackedScene 资源存在，日志 `r3-acceptance-export-check.log`。不使用源码目录做包检查，以免本地文件回退掩盖漏包。未验证浏览器 Web/Windows 成品或完整打包运行通关。

## 可视 QA

1280×720，六个第一人称空间机位和八个 UI 状态逐张查看，源截图只记录 SHA，不提交 PNG。Linux/Xvfb/Mesa llvmpipe/OpenGL Compatibility，不是 RTX 4060 或 Forward+。软件 GL 的 vsync 不支持警告保留在日志，不篡改为 GPU 验收结果。

入口、门头、透明中庭、天窗和后门净空均核对；四层示意图图例/任务标记无重叠；暂停/地图隐藏背景 HUD；失败/成功结算不再残留相矛盾 HUD。

`11-debrief-layout-win.png` 是**合成成功数据的排版截图**（arrests=6），不是正常标准难度实际通关记录；实际通关门禁以 release_flow 原始日志为准。截图不用于敌人清场或性能证明。

## 修复前失败保留

`earlier-failures/` 保留本轮已修复失败：类型推断编译失败、引用不存在的 atrium 房间、测试树 ALWAYS 继承导致暂停不冻结、生产入口测试根节点随切图释放、隔离 PCK 缺八份 glTF 原始字节、门槛短扫掠漏掉门后货架。均先修复代码/场景/导出再复跑，没有把它们算成通过。

货架失败日志为新增服务门检查的红灯版本（468 通过/12 失败）；最终扩展至全部 16 扇商店后门双向检查，496 条运行时检查全绿。暂停界面目视发现背景 HUD 叠字后，补显隐逻辑并重新生成八个 UI 状态；最终 582 条再次运行。

## 尚需实机签字

RTX 4060 笔记本 Forward+ 帧时/温度/显存，人工完整交火通关，Windows/Web 可执行发布包，全仓库集成回归与最终商业级美术/灯光/声学。保持 draft，不将自动化或软件渲染冒称这些已完成。

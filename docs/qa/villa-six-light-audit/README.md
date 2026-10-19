# 六盏剩余无阴影灯：真实遮挡诊断与命名修复

输入基线 `b3bad42ffa1480a11453abc94441e41101f7c62a`，Godot 4.7.2 / Forward+ / Vulkan / llvmpipe。只推进现有灯光，不修改新房间、人物/武器、公共 shell、发布模型/贴图、旧生产 Base 或主入口。新材质/灯具造型、管线投影改善、菜单恢复与任务链不在本检查点验收内。

## 实证方法

通过实际服务翼 Builder 装配原始发布 glTF/完整 PBR 和灯节点，再在 QA 隔离入口隐藏完整场景，仅显示复制的真实目标遮挡网格和原真实灯节点。核对导入世界 AABB 与 authored metre/Y-up 参数；接收面中心和四角到光源的线段必须穿过该不透明网格的 AABB。接收面是明确标注的中性测光仪器，不是替代墙体或发布家具，绝不进入生产别墅。

每灯七态：关灯、原 authored 无阴影 Balanced/Low（明确反例）、实际新策略 Balanced/Low（无手动开启阴影）、隐藏真实墙/顶板的失效对照、真实墙前正向照明。原位置、颜色、能量、范围、衰减、base_shadow 均核对不漂移。固定独立相机 640×360，显式 Dummy 音频；不是人工游玩、音频、全楼或硬件性能验收。

## 保留失败

第一轮 `164 checks / 1 failed / exit 1`：GardenLow 接收面中心射线从窗口绕过 LivingWestB，故无效；未把它归为该灯已确认穿实墙，也未把阴影无效果解释为修复失败。原图/源/log/captures 原样保留。

第二轮更正 GardenLow 接收面位置和大小，新增四角射线，`188/0 / exit 0`。候选阴影手动施加，仅证明可行性，不冒充实际接入。测光判定 v1 的前侧阈值用绝对亮度，导致六个“前侧替换关灯图”反例未被拒绝（12/18）；保存 metrics-rejected-v1，改为相对关灯基线的增量。修正后 18/18 反例均拒绝。

第三轮使用实际新策略且断言保护名单命中、无手动阴影覆盖，`212/0 / exit 0`，日志无 ERROR/WARNING。全部六灯测光通过，18/18 错误反例拒绝（未修候选、死接收面、前側黑图）。42 张实际策略图逐一与第二轮已按原尺寸七态拼图查看的对应图比较，42/42 解码像素一致；参照关系、SHA256 和观察见 round3/visual-review.json。GardenLow 增量很弱，仅支持仪器测得的有限位置直射，不能夸大为肉眼明显缺陷或完整庭院影响。

## 本次测量

中央 60% 接收面图像转线性光亮度，关灯基线均约 `0.0003254`。这是 QA 仪器读数，不是画质分数、物理照度或 FPS。

| 灯 | 实际网格 | 原 Balanced | 原 Low | 新策略 Balanced / Low | 隐藏网格 |
| --- | --- | ---: | ---: | ---: | ---: |
| LivingFloorLamp | CeilingLiving | 0.0155947 | 0.0153343 | 0.0003254 / 0.0003254 | 0.0155947 |
| EntrySconce | EntryWest | 0.0618612 | 0.0605755 | 0.0003254 / 0.0003254 | 0.0618612 |
| GallerySconce | GallerySouth | 0.1119710 | 0.1097715 | 0.0003254 / 0.0003254 | 0.1119710 |
| StairSconceA | StairEast | 0.1404026 | 0.1377962 | 0.0003254 / 0.0003254 | 0.1404026 |
| StairSconceB | StairEast | 0.1528412 | 0.1500626 | 0.0003254 / 0.0003254 | 0.1528412 |
| GardenLow | LivingWestB | 0.0007556 | 0.0007058 | 0.0003254 / 0.0003254 | 0.0007556 |

## 修复边界与预算

仅在服务翼 preview 的独立 `villa_light_policy.gd` 将六个已实证名称加入保护名单，连同此前两盏上层灯共 8 个具名 guard。不挪灯、不减能量/范围、不改 authored shadow 元数据；Low 保留几何遮挡，只减少 SSAO/glow。不是“对所有无阴影灯开阴影”：新房间/未知灯不在名单内，独立未知灯反例保持无阴影，allowlist 单元 `96/0`。

当前完整服务翼的所有 15 盏世界灯因此均具阴影（原 7 + 已验证 8）；QA 起居翼新策略 11/11。相比上阶段 15/9、11/5 开销增加，**未通过硬件性能认证，也不声称符合旧 Low 单月光阴影预算**。旧生产 Base/旧起居翼 preview 原策略仍不变。

## 当前完整切片回归

| 入口 | checks / failed | exit |
| --- | ---: | ---: |
| verify_villa_art | 188 / 0 | 0 |
| verify_villa_art_guarded_low | 299 / 0 | 0 |
| verify_villa_service | 204 / 0 | 0 |
| verify_villa_service_guarded_low | 347 / 0 | 0 |
| verify_villa_service_preview_input | 14 / 0 | 0 |

每条入口独立，不加总为全游戏。服务翼的门与实际 Player 10/Buddy 20 次路线、旧起居翼 Player 12/Buddy 24 次路线仍按原 fixture 运行；Low QA 覆盖真实节点反复切换后同样通行，输入 fixture 使用 viewport 分发而非人工物理键盘。以 regression-summary 和原日志为准。

输入首轮虽为 14/0、exit 0，但退出时出现 2 个 ObjectDB 泄漏 WARNING；后续有干净轮次也有同一警告。详细复查最终定位泄漏对象为 AudioStreamWAV / AudioStreamPlaybackWAV（4 个），证据全部保存于 regression/input-recheck。两个无节流 headless 帧可能在音频混音线程释放播放引用前结束，不能把短暂未复现标为修复。

仅修改 QA 输入 fixture：stop_all 和两帧之后增加 0.2 秒真实时间等待，不修改生产 AudioManager/人物/武器或关闭实际动作。随后五次新跑均 14/0、exit 0、无 ERROR/WARNING（其中两次 verbose），见 regression/input-cleanup/summary.json。这是该 QA 退出清理的重复验证，不是生产音频输出/整个游戏生命周期已修复。

## 完整家具画面

新策略 14 张真实 640×360 完整视口按四张原尺寸拼图逐图观察，exit 0、无 ERROR/WARNING；实际相机 transform/FOV、当前相机身份与 15/15 灯节点计数见 integrated/captures.json，每图 SHA256/观察见 integrated/visual-review.json。这里不沿用前一阶段 960×540 图作为新代码画面成绩。

落地灯、玄关灯、廊道灯、两段楼梯灯、完整起居翼家具、Balanced→Low→Balanced 和真实生产手电均有新帧。灯罩未让整灯熄灭；落地灯新增的天花环形遮光边界很明显，仍需后续造型/阴影边界改善。设备间管线投影锯齿/波纹仍在，本批没有改善该项。

庭院完整场景机位只拍到外墙/邻窗，未拍到灯具本体，明确覆盖不足，不拿它验收庭院美术或漏光。GardenLow 的弱直射结论仅来自前述有效实墙/测光板/关灯/隐藏墙对照。之前两盏上层灯壳体 Low 偏黑仍待改善。本阶段不是全楼无串光或最终画质通过。

## 复现

```bash
godot --headless --editor --path . --import
godot --headless --path . --script res://tests/light_audit/verify_allowlist.gd
godot --audio-driver Dummy --path . --resolution 640x360 res://tests/light_audit/six_lights.tscn -- --output-dir /outside/repo/six-lights
python tools/check_villa_six_light_audit.py --integrated --captures /outside/repo/six-lights --report /outside/repo/metrics.json
godot --headless --path . res://tests/verify_villa_service.tscn
godot --headless --path . res://tests/verify_villa_art.tscn
godot --headless --path . res://tests/verify_villa_service_guarded_low.tscn
godot --headless --path . res://tests/verify_villa_art_guarded_low.tscn
godot --headless --path . res://tests/verify_villa_service_preview_input.tscn
```

完整家具下的新保护名单画面已另存 integrated，不能用仪器图替代整体画面验收。主菜单/Esc、失败恢复、任务链、全游戏745、四生产图、Windows/4060、新 Low 性能、最终灯具造型和全楼无串光均未验收。本批不扩新房间；其他 agent 独立负责。

## 最新 main 的并行协作边界

最后通过 GitHub MCP 单独读取 main ref，发现已推进到 `eb34bcca743e33a148e8719768083d887ddb3574`，提交说明为合入人物 V2 站立脚部接触样例并保留已合入武器工作。PR 的旧 base 快照不能当作 main 最新 HEAD。

本阶段测试运行的是 PR #3 分支的恢复工程，不是最新 main 整合工程；没有合并/rebase main，也没有覆盖人物或武器分支。上述通过数字、指纹核对与画面仅适用于本批 PR fixture，不声称验证 main 上最新人物/武器集成。下一批先读取最新 main 差异，协调共享接口和测试文件，再决定如何更新依赖，保留本检查点。

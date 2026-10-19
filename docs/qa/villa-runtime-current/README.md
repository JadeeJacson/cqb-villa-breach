> 后续六灯具名遮挡修复与新回归：见 `../villa-six-light-audit/README.md`（本批服务翼15/15、QA起居翼11/11，新Low预算未认证）。以下保留 b3bad42f 阶段的原始15/9、11/5成绩和限制，不当作后续代码的新测试。

# 完整运行依赖恢复与当前回归检查点

本阶段输入是 PR #3 的 `d136cf86`。通过已授权 GitHub MCP 的逐文件下载链接恢复并核对 Git blob 指纹，不是完整 Git clone，没有恢复 Git 历史或旧会话二进制备份。Godot 4.7.2 官方发行包经发行摘要校验；Blender 4.5.3 LTS 从发行镜像下载并核对 SHA256。真实仓库字体、icon、主场景、核心脚本和发布 glTF 已恢复；不用占位家具或字体冒充原资产。

## 本阶段新实测

| 入口 | checks / failed | 范围 |
| --- | --- | --- |
| verify_villa_service.tscn | 204 / 0 | 当前发布服务翼、新默认 Balanced；实际 Player 10 次 / Buddy 20 次双向路线与锁闭入口反例 |
| verify_villa_art.tscn | 188 / 0 | 当前旧起居翼原 Base 策略基线；实际 Player 12 次 / Buddy 24 次路线 |
| verify_villa_service_guarded_low.tscn | 339 / 0 | 完整服务翼实际灯节点反复 Balanced/Low，最后在 Low 做完整门/通行回归 |
| verify_villa_art_guarded_low.tscn | 291 / 0 | QA 专用起居翼新策略，最后在 Low 做完整门/通行回归；不改变旧生产策略 |
| verify_villa_service_preview_input.tscn | 14 / 0 | 真实预览构建/导航，viewport 分发 F6/F7、生产 Player 手电与内存重绑定 |

以上均 exit 0，原生日志无 ERROR/WARNING。`regression-summary.json` 记录每轮命令、范围与日志指纹；不得加总成“全游戏通过”。继承式 QA 先保留旧起居翼原策略的断言，再通过专用 hook 施加新策略进行通行。旧预算断言只代表旧 fixture，不代表新策略的硬件预算。

完整服务翼 Balanced/Low 实际为 15 盏世界灯、9 盏阴影灯；QA 起居翼新策略为 11/5。四次质量切换核对实际灯节点、必要阴影和 authored 参数不漂移。旧 Base/旧起居翼预览未改。新 Low 的硬件开销仍未验证。

发现并修复服务翼独立预览提示：原来写死“手电 L”，实际生产默认动作绑定为 T。现在提示读取真实 InputMap，门交互与手电提示均跟随绑定；没有修改 GameState 默认键位、Player、Buddy、人物或武器资产。输入用 viewport 分发，不冒充人工手动游玩或物理键盘测试。

## 原生画面：本阶段新检查

最终第四轮 20 张真实 960×540 完整视口均已逐张检查（五张原尺寸四帧拼图），含完整厨房/设备间/车库/水槽、起居翼家具/吊灯罩、上层两壁灯正反侧、Balanced→Low→Balanced 与生产手电。机位、实际相机 transform/FOV、当前主相机、15/9 灯光策略见 `captures-round4.json`；每图 SHA256/观察见 `visual-review-round4.json`。

最终轮使用独立 QA 世界相机，保留真实发布家具/灯具和生产 Player 手电，只在截图 fixture 禁用武器子视口叠层与动态 FOV。它是场景美术检查，不是带武器人工游玩、人物成果或武器渲染验收。固定构图切换未再观察到前轮漂移；不要求返回图逐像素相同。

失败不覆盖：首轮 exit 0 但无音频设备导致 ALSA ERROR/WARNING。第二轮显式 Dummy 后日志干净，但缺实际相机记录，起居翼返回构图不一致。第三轮记录/断言 transform/FOV 后仍有可见构图差异，且武器叠层遮挡中央，故拒绝作为严格相机对照。此前把中央黑块归为灯壳的观察撤回，修正写入原 review 的 `review_correction`；所有原图/日志保留。第四轮独立相机、禁用 QA 武器叠层后完成检查，exit 0、无 ERROR/WARNING；Dummy 不是音频验收。

设备间管线投影仍有明显锯齿/波纹，两盏真实小壁灯壳体在 Low 正面仍偏黑；未做灯壳造型改善或最终画质验收。墙后机位没有有效漏光接收面和关灯/移墙反例，因此不扩大之前两灯隔离结论，更不宣称全楼无串光。其他六盏原无阴影灯尚未逐个排除问题。没有验证 Windows/4060 或新 Low 硬件性能。

## 可编辑 Blender 源：新重建副本，不是找回旧二进制

从发布材质 glTF 中提取 15 张已处理 JPEG，逐一核对来源清单的 SHA256/长度。原始下载缓存未找回。仅在仓库外隔离目录执行原生成器，得到新的起居翼/服务翼 `.blend`；另进程重新打开服务翼，232 个服务翼可编辑网格、15 张使用中贴图已打包，无外部链接。

新服务翼 blend SHA256 为 `60ba503dd148f53319a7a1e9491b7a035c772d003b7a0177bc43d06c9f364c7b`；不是此前 `95c97...` 文件。Blender exporter 从发布记录的 4.5.49 变为重建环境的 4.5.48。重导出的 41 个 glTF 无字节级一致项，排除 generator 字段后仅 14 项 JSON 一致；其余差异仅做首个差异分流，详见 `source-export-diff-findings.json`；部分内嵌 buffer 不一致，尚未完成几何/材质等价审核。原样保留对比记录 `source-runtime-reproduction.json`，**不把重建副本替换成发布资产，不宣称字节级可复原或重建导出已通过游戏验收**。发布运行 glTF 未覆盖。

## 复现

```bash
godot --headless --editor --path . --import
godot --headless --path . res://tests/verify_villa_service.tscn
godot --headless --path . res://tests/verify_villa_art.tscn
godot --headless --path . res://tests/verify_villa_service_guarded_low.tscn
godot --headless --path . res://tests/verify_villa_art_guarded_low.tscn
godot --headless --path . res://tests/verify_villa_service_preview_input.tscn
godot --audio-driver Dummy --path . --resolution 960x540 res://tests/shot_villa_service.tscn -- --output-dir /outside/repo/full-shots
```

## 保留的失败与未验收范围

直接 HTTPS Git 下载因沙箱无 Git 凭据失败；MCP 单文件读取 10 MB 字体失败后，改用工具返回的真实下载链接恢复。部分旧临时链接下载失败，失败日志原样保留；辅助 tests/tools、tests/support、scripts/lab 的补充文件并未全部恢复。它们不在上述实际运行入口依赖中；仍不冒称完整仓库快照。

没有改 main、人物 agent 分支、旧生产 Base、旧预览策略或生产主入口。不验收主菜单/Esc 回退、失败恢复、中文排版、敌人任务、全游戏 745 项、四生产地图、Windows/4060、硬件 FPS、发行包、其他楼层/庭院。本阶段回归及视觉证据推草稿 PR 检查点后，再继续其余灯具、菜单恢复与任务链；后续房间/楼梯/庭院须先核对既有平面图，按模型、材质、碰撞、门、导航、照明一批一验。

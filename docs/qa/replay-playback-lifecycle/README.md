# P17 — 回放失效布局的失败关闭与原子性

## 当前范围

基线 PR56 HEAD `5cafd83f97e2ae2d1ea89251f1655fd9857c1b50`。仅修改生产 `scripts/replay/live_visual_track.gd`、专项 runner，新增原生反例和 Python 门禁；保持唯一分支，不修改 main、默认开关、玩法、模型、存档、精度或格式预算。

本轮用户授权是“完成所有阶段内容后提交到 main”。授权不等于 A–H 已完成；本次仍是可恢复切片，不能合并冒充整体交付。

## 复现与根因

真实 Skeleton3D/Node3D 被缩骨、增骨、改名或释放后，旧解码器只检查字节布局，没有预检整个播放目标。缩骨可能返回成功且部分更新；增骨越界；后面的节点被释放时，前面的变换已写入；整个木偶释放后仍访问骨架。源骨架只查数量，漏过数量不变的改名。

新增整布局有效性预检，早于解压及任何目标写入；保存源/副本各自 `Skeleton3D.get_version()`，捕获骨骼身份变更。播放不读取源对象，因此源 actor 释放后仍能播放有效的独立木偶。布局失效只拒绝，不偷偷自动重建/丢帧后称为成功；显式 build 可恢复。dispose 清理新数组。

**边界**：官方 4.7.2 get_version 不是所有拓扑的版本——不涵盖 rest/父骨修改。此修复不支持完整动态附件/布娃娃拓扑、材质/网格替换或独立文件，不把校验拒绝等同支持动态拓扑。没有新增逐骨 rest/parent 扫描。官方源码核对入口：`godotengine/godot` 的 `4.7.2-stable/scene/3d/skeleton_3d.cpp`，add_bone/set_bone_name/clear_bones/get_version 与 set_bone_parent/set_bone_rest 分开核对。

## 本轮实际结果

官方 Godot **4.7.2.stable.official.ed1daf0bf**，Linux headless，合成原生节点/骨架；不是主游戏或画面验收。

| 运行 | 检查 | 失败 | 引擎错误 | 警告 |
| --- | ---: | ---: | ---: | ---: |
| 原专项基线 p17-baseline-real | 4350 | 0 | 0 | 0 |
| 原源码 + 新反例 p17-red | 23 | 8 | 3 | 0 |
| 修复后 p17-green | 23 | 0 | 0 | 0 |
| 修复后兼容 p17-compat | 4350 | 0 | 0 | 0 |
| 最终源码 p17-final-lifecycle | 23 | 0 | 0 | 0 |
| 最终源码新进程/独立用户目录 p17-final-repeat | 23 | 0 | 0 | 0 |
| 最终源码兼容 p17-final-compat | 4350 | 0 | 0 | 0 |

最终 Python 门禁11个测试通过，含退出码/超时/缺失与重复标记/不符覆盖/引擎错误/显式失败反例；旧4350计数不降低。4350多为90帧×12个164骨骼合成actor逐字节及双向解码，并非4350种玩法。

先从 /data 符号链接运行旧 runner 时，`Path(__file__).relative_to(ROOT)` 报错，未进入测试；失败日志独立保留，不算通过。runner 现 resolve __file__；之后通过 /data 入口的所有新跑均有效。新增 --lifecycle 模式保持旧默认兼容套件不变，单独要求精确23项。

原始配对 capture 计时留在兼容 summary，不作跨轮性能因果结论；本片不是性能优化，没有满足0.3ms的声明。回放默认关闭不变。

## 重现

```sh
python tests/replay_live/run_visual_isolated.py --godot /path/to/Godot_v4.7.2-stable_linux.x86_64 --lifecycle --output /outside/source/new-lifecycle
python tests/replay_live/run_visual_isolated.py --godot /path/to/Godot_v4.7.2-stable_linux.x86_64 --output /outside/source/new-compat
python -m unittest discover -s tests/tools -p test_visual_lifecycle_runner.py -v
```

每次独立临时项目、独立XDG用户目录，导入和日志在工程外；新 GDScript UID 由引擎正常导入生成后保留。`final-source.json`是最终源指纹；red对应旧生产源及当时runner分别保存为*.txt，哈希与red summary相符。

## 当前未结与恢复

本沙箱只恢复了专项依赖，不是完整仓库；终端设备授权发起但截至本片提交准备仍未完成。GitHub MCP 签名资源读取和普通文件提交可用；不读取/复用连接凭据、不重试已知workflow403，签名URL和设备码不入仓。

本片**未新跑主游戏 compile/ui/verify/ops/buddy、生产回放255项、训练27项**，不借P16数字当本轮实测。完整工程恢复后先跑生产回放影响面及门禁；生产性能/文件/声画/动态拓扑、全战术教学与模式、人物精确参考重制、Windows4060和盲测继续按总规划，不删范围、不标全部完成。

回退：普通 revert 本片提交即可恢复旧生产文件/runner并移除新增专项；不影响玩法/资源/存档。仍 Draft，不强推，不合并 main。

## 推送后远端核对与真正的当前 main

源码已提交 `ef71e63ee1eea2c17b76ffb2c7d641209e60bf5c`；5份修改/新增源文件Git blob均与实际最终测试文件相同，生产原UID不变，见 remote-source-verified.json。

直接查询main得到 `543d890e98d05d990b89b7c9043fae7a64b7630f`，不是PR正文/base快照里的 `251ab161a22d90067a42e77ee4f45f38293beb73`。已读取该main的README/FEATURE-MAP；其中人物/楼梯、手枪/匕首、M870、北仓和商场后续工作必须保留，不能拿PR56旧树覆盖。其Windows导出等记录是其他工作线历史成果，本片未重跑、不冒领，也不继续声称全仓没有任何Windows产物。

下一整合切片先恢复真实git检出，在本分支普通整合最新main，逐文件处理共享main/UI/测试/角色的交叉影响，再跑合并态影响面。当前本片未做该整合，GitHub mergeable_state=unknown，不擅自称dirty已解除或可合并。当前main的严格布娃娃/旧综合等记录与PR56自己的绿灯属于不同源码，不能互相销账。未修改main。

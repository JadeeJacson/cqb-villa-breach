# A–G + 扩展线：唯一执行账

产品总规划：https://app.notion.com/p/111d75c6a23d451096652e09d0b8a8d7
完整仓库镜像：`docs/MASTER-PLAN-2026-10-23.md`
唯一Draft PR：https://github.com/JadeeJacson/cqb-villa-breach/pull/56

## 授权与基线

- 制作人授权完整推进，阶段性成果及时提交；只开一个PR，后续全部追加同一分支。
- 基线main：`251ab161a22d90067a42e77ee4f45f38293beb73`。
- 分支：`feat/cqb-complete-execution-20261023`；普通增量提交，不强推、不覆盖并行修改。
- A 整合正确性；B 别墅；C 人物；D FPS武器；E 战术；F 流程/UI；G Windows试玩；H 交互/门候选/物理/布娃娃增量/回放/导演/体验/推广复用。逐条范围、依赖、验收均在总规划。
- 规划已完整落页不等于A–H全部实施。B/C/D/E/H尚未新增生产交付；历史已有功能不重做、不冒领本轮成果。

## 已推送检查点

| 编号 | 状态 | 提交/证据与边界 |
| --- | --- | --- |
| P00 | 规划/唯一PR完成 | `304ce7b`初始执行账；Notion完整A–H规划；PR56，未开第二PR |
| P01 | 引擎恢复完成；完整工程受阻 | 官方Godot4.7.2 Linux已下载并对官方SHA512校验，版本4.7.2.stable.official.ed1daf0bf；源文本按Git blob核验；私仓本地git缺认证，返回的raw下载不可用，无完整资产/工程 |
| P02 A/F启动链 | 代码+限定测试已提交；整体验收待做 | `8950e75`：任务/op/难度/地图变体/seed变化不能从旧地图直接开局；重复启动、daily重载、重载错误封口 |
| P03 G构建工具 | 工具已提交；无真实游戏包 | `c58c60b`：保留Web，增加Windows x64内嵌PCK、失败关闭导出脚本与证据；后续补隔离模板复制/哈希，避免XDG隔离后模板失踪 |
| P04 A1命中框 | 代码+原生物理测试已提交；伤害全链待做 | `f187a43`：关闭monitorable不足以退出射线，现延迟关闭专用层并可重新启用；不改普通胶囊层 |
| P05 完整工程CI | 权限阻断，未启用未运行 | workflow写入403；整批失败未生成新commit，后将惰性配置和阻断记录普通提交。本地仅YAML解析，不能当作CI通过 |
| 最终Windows/朋友验收 | 未执行 | 需完整工程、官方模板、Windows4060目标机和陌生玩家；不能在Linux隔离测试上签字 |

## 实际测试（仅本轮影响面）

- 启动纯策略：57检查/0失败。
- 生产main实际启动路由方法＋场景效果替身：修复前28/23失败，修复后28/0；不是完整main编译/地图/UI验收。
- 完整生产Hitboxes＋真实Area3D/PhysicsRay＋合成骨架：修复前75/21失败，修复后75/0，引擎错误0。覆盖6/12框、前后目标、关闭/重开、武器层mask、旧节点布局和释放meta。不是生产模型动作对齐、Enemy胶囊、伤害链或整局验收。
- Python工具门禁46通过：原runner16＋启动6＋Windows16＋命中框8；不是46个游戏场景。
- Windows preset经官方引擎ConfigFile原生解析；工具单测使用合成PE/模板，不是可运行Windows产物。
- 当前部分工程尝试构建明确失败：`project.godot missing`；无exe，无Windows/硬件验收。
- 首次启动夹具类型命名、首次ConfigFile夹具Variant推断均曾出错，修正后重跑；没有用它们伪造游戏修复。QA README记录边界，原始通过/失败证据在`docs/qa/cqb-execution-20261023/`。

## 恢复入口与回退

```bash
python -m unittest discover -s tests/tools -v
python tests/mission_launch/run_isolated.py --godot /path/to/godot4.7.2 --output /outside/project/fresh-launch
python tests/hitbox_lifecycle/run_isolated.py --godot /path/to/godot4.7.2 --output /outside/project/fresh-hitbox
# 完整检出后才有意义；本轮尚未执行：
python tests/run_regression.py --godot /path/to/godot4.7.2 --suites compile mission_launch ui verify ops buddy --output /outside/project/fresh-impact
```

Windows构建入口和未做条件：`docs/release/WINDOWS-PLAYTEST.md`；CI惰性示例和授权阻断：`docs/ci/README.md`。所有日志/存档在工程外，恢复后生成UID需正常提交。每个生产修复可按上述独立commit正常revert；不强推或合成历史。只恢复所需影响面，不因接手全量重跑已验收基线。

## 仍未关闭的债务与下一关

- legacy verify 804/3（举枪胸口伤害、IR40迫降、普通AR对照）仅历史文档数字，本轮未完整复测，不因局部命中框测试变绿就销账。退出警告、逮捕超时分别保留。
- UI画面、生产人物参考重做、精选武器/附件、别墅读图和任务、战术协同、扩展线均继续按总规划验收；不能以接口/文档替代游戏完成。
- 本轮没有完整游戏compile/UI/verify/ops/buddy结果；GitHub普通代码写入可用≠本地git认证≠workflow写入权限。
- 下一关：提供含资产的完整已认证检出（或完整工程包用于运行测试），或通过批准的GitHub授权补齐workflow写权限，使同一PR取得完整工程影响面证据；不要把凭据贴进聊天。参考源、目标机和朋友验收仍按总规划独立补齐。
- PR保持Draft，不声称任务全部完成、不自动合并。无后台代理继续执行A–H的承诺。

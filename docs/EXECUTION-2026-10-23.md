# A–G + 扩展线：唯一执行账

产品总规划：https://app.notion.com/p/111d75c6a23d451096652e09d0b8a8d7
完整仓库镜像：`docs/MASTER-PLAN-2026-10-23.md`
唯一Draft PR：https://github.com/JadeeJacson/cqb-villa-breach/pull/56

## 授权与基线

- 制作人授权完整推进，阶段性成果及时提交；只开一个PR，后续全部追加同一分支。
- 基线main：`251ab161a22d90067a42e77ee4f45f38293beb73`。
- 分支：`feat/cqb-complete-execution-20261023`；普通增量提交，不强推、不覆盖并行修改。
- A 整合正确性；B 别墅；C 人物；D FPS武器；E 战术；F 流程/UI；G Windows试玩；H 交互/门候选/物理/布娃娃增量/回放/导演/体验/推广复用。逐条范围、依赖、验收均在总规划。
- 规划已完整落页不等于A–H全部实施。B/C/D/E与其余H生产整合尚未新增交付（H5独立模块/实验室进度见下方P06/P07）；历史已有功能不重做、不冒领本轮成果。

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


## 制作人后续指示：先完成不依赖阻断的可交付切片

按“你有完整权限，或先做你能制作完的”继续，不再把完整检出/CI权限作为所有制作的前置。没有开新PR、没有反复重试403、没有改默认游戏入口。

### P06 H5 快照回放核心：完成独立模块

- 普通增量提交`53c76fbc0e50d39e66ac0c511638777eae44493e`，远端recorder blob`47ac91a0b46d9285a441bc11c7093c0d9400a5f9`与实际测试源码一致。
- 五个真实GDScript模块：严格格式/量化、8秒环形＋前置关键帧、数据播放器、有界压缩存取、视觉木偶；没有autoload/AI/伤害/评分/声音单例依赖。
- 实测最终核心10153/0，60秒30对象1800采样、50次随机seek独立对照、文件往返/损坏、预算/身份/拷贝隔离等；之前Parse Error和2281失败红样本原始日志保留。

### P07 H5 可操作回放实验室：完成独立入口

- 普通增量提交`823e57ae254e70e7b406d0f072c913fe6ac202e1`；新增`start-replay-core-lab.bat`、`scenes/labs/replay_core_lab.tscn`和`docs/REPLAY-CORE-LAB.md`。
- 六个合成胶囊，支持播放/暂停、0.25–4倍速、真实采样前后逐帧、时间轴拖动、压缩保存/加载；错误加载保留当前播放；marker按固定bytes恢复，不执行对象/游戏事件。
- 全新隔离工程统一runner：核心10153/0，实际场景39/0，原生图形41/0，0引擎错误；工具单测58通过。最初信号版、鼠标测试屏外失败、图形缺依赖失败全部保留。
- 原生Viewport鼠标事件验证前两次play/pause，其余控件信号接实际回调；960×640最小窗口布局检查；最终截图已经目检并以base64＋SHA256文本存仓，不混淆PNG/网页/AI图。
- 图形来自官方Godot4.7.2、Amazon官方Xvfb/libXcursor、Mesa llvmpipe软件GL；保留一个V-Sync warning，Dummy音频。不是Windows/4060/真实听感。
- 核心采样本机均值259.96μs/峰值1854μs（不含调用方采集），环形编码841980B/压缩57542B；峰值仍不满足每帧0.3ms，未验15分钟整局文件与生产骨架payload。
- .bat未在Windows执行；完整主游戏compile/verify/ops/UI/buddy本片未跑、不冒签。主游戏采样/死亡入口、生产骨架/声画适配、自由镜头/整局回放仍是H5后续，不把模块完成等同整线完成。

### 恢复与回退

```bash
python tests/replay/run_isolated.py --godot /path/to/godot4.7.2 --output /outside/source/fresh-replay --render
python -m unittest discover -s tests/tools -v
```

不需要主游戏assets/autoload的独立测试路径已真实验证；图形需Xvfb/libXcursor/Mesa。证据入口`docs/qa/replay-core/README.md`，源码指纹/退出码`summary-with-lab-final.json`，无需借用历史结果。P07可正常revert移除实验室，P06核心仍可用；P06也为独立新增文件可回退。当前PR保持Draft，后续仍只追加PR56。


## P08–P10 制作人“继续优化完善，打磨”

- P08 `622c469732148c06cefc91f2c8eeff1be1337f95`：真实旧实现39检查/17失败→39/0，修正慢速分割时间漂移、使用64位边界；没有改变文件schema或放宽容差。
- P09 `4b137b5839cb5127e5b4365a76d500596f6b95fe`：按真实关键帧到期调度清理，身份native正则。5组AB/BA交替原生A/B，全部36000样本、10进程与源码/快照SHA保留；compact/pose_2k优化后中位172/178μs、最大1534/1757μs。仍未达0.3ms峰值目标；只测record_frame、不含生产骨架采集，云端共享CPU。
- P10 `d5be238c2610bef0234ec8b14750cd0308b0191c`：场景局部快捷键，真实按键分发10/5→10/0；显式中断保存恢复17/0，拒绝覆盖有效目标，损坏原件保留.corrupt。受信任单进程目录，不保证并发锁/掉电耐久。rename失败回滚只审阅未动态注入。
- 最终同源码全新隔离Godot4.7.2：核心10153/0、契约289/0、精度39/0、恢复17/0、快捷10/0、实际场景46/0、原生图形48/0；均exit0、引擎错误0，图形1个V-Sync警告。Python工具59通过。960×640真实原生截图已目检，按钮/快捷提示/时间轴和6木偶可见。
- 首次契约Unicode parsing error、快捷fixture Parse Error/超时124与有效红样本均保留，不算通过；runner现在明确拒绝Unicode解析错误。重置后缺Xvfb的预检也留账，经官方系统包安装再实际渲染，没有拿headless冒充图形。
- 本轮没有新PR、没有重试既有403、没有改默认游戏入口；仍Draft，不自动合并。最新完整证据入口`docs/qa/replay-polish/README.md`，原始截图/基准以明确base64＋sha保存。主游戏/真实死亡和骨架/Windows/4060/盲测未完成，旧红不销账。


## 前三阶段执行状态（P11）

- 用户要求依次完成：①真实工程验证与基础故障；②真实死亡回放接入；③别墅任务和完整流程骨架。此为本轮执行范围，不是三个已完成阶段。
- 已提交`5f375bae413982c04796843276a7395ee5acb59f`：生产GameManager取消旧死亡回调、begin清旧失败原因、finish幂等封口。真实全文GameManager/EventBus运行，周边依赖显式fixture；原生14检查10失败→14/0，最终复验14/0，均0引擎错误。11份测试/runner/UID远端blob及生产manager blob已核对。
- 证据`docs/qa/stage123/README.md`，全部红绿日志与源指纹留存。不是主游戏compile/verify/UI/ops/buddy通过，历史伤害三红未销账。
- 完整工程/资产恢复需要终端私仓读取授权；已从官方cli/cli发布安装GitHub CLI 2.103.0并核对官方SHA256，发起设备登录、等待用户自己浏览器确认。MCP仍是普通读写通道；不提取MCP凭据、不重试workflow403、不向仓库写设备码或token。
- 授权后先完整检出同一分支/资源、核对SHA，再跑真实影响面并解决伤害红项；之后接正式人物骨架/死亡回放，最后逐区路线/各模式任务与教程靶场流程。未拿胶囊实验室或接口文档冒充后两阶段完成；没有后台自动完成的承诺。


## 前三阶段本轮检查点（P12–P14）

- 官方终端授权已成功，完整私仓/资产已检出，旧“待授权/缺资源”阻塞已解除。
- 同一Draft PR56：P11 `5f375ba` 回合生命周期；P12 `330b7bc` UI审计；P13 `ce9bb10` 真实训练闭环与显式自选骨骼回放。18份生产/测试源码远端blob已核对。
- 最终编译77/0、UI22/0、真实回放255/0、训练27/0；0引擎错误和警告。训练使用真实生产机制，不计生涯，可跳过/暂停/重置/菜单重入/按当前配置进入正式任务。
- 正式全别墅四模式81/0；全路线92次Player+92次Buddy，462/1→462/0；最后红项只修测试驾驶员开门位移后重新寻路，不改碰撞/门状态/速度/终点/帧数时限。动态错叶反例6/0，侧门三次独立双向复测各12/0。
- 正式三轮实战连续获胜：27/0，409.99秒，在原480秒守门内；全部B1/1F/2F、实际弹药、活动AI、F/V交互和证物/撤离，没有隐藏传送。其他正式遮挡/侧锁/扫掠/初闪/视模/自主AI/失败重试菜单全部通过。分组验收，不宣称单次全量全绿。
- 独立legacy玩法230/0、队友72/0，但旧综合verify仍786检查/14失败/1引擎错误，低于802最低覆盖。第一阶段未结，历史伤害红项不借新绿灯销账。
- 真实回放采集1968骨骼、30门、2人质；无伤害/AI/计分副作用。原型CPU开销远超0.3ms，默认关闭并明确高开销；文件可移植、全量特效/音频/附件拓扑和目标机验收未结。原生图形180秒超时，无有效截图。
- 第三阶段本轮基础闭环已制作与实跑，但全战术教学、全模式完整实战和陌生玩家盲测未结；整体前三阶段没有标成全部完成。所有红绿证据：`docs/qa/stage123/final/README.md`；P13细节：`docs/qa/stage123/production/README.md`。


## P15 继续执行：视觉回放序列化生命周期与分配优化

- 同一Draft PR56；只改单一生产文件及独立验证，不改默认开关/地图/FPS/verify，不自动合并。
- 重复build释放旧木偶/布局；骨骼增减显式拒绝；连续Float32/Int32预分配，保持v1逐字节兼容、精度与预算。
- 同一真实Godot隔离契约：旧生产4350检查/6失败、3引擎错误、3警告→新生产4350/0、0错误、0警告；Python门禁11通过。12×164骨骼的90帧新旧payload逐字节一致、编解码双向兼容；不是4350种功能或生产整局。
- 全部探索、红绿、两次冷启动及原始配对时间样本与来源指纹入仓：`docs/qa/replay-live-serialization/README.md`。中位局部改善，峰值抖动仍在；不宣称0.3ms或实际战局14–33ms问题已解决，回放仍默认关闭。
- 本轮恢复后完整检出和终端认证丢失；设备授权等待超时，MCP仍能提交。未新跑完整compile/ui/verify/ops/buddy或真实回放255项，第一阶段786/14/1债务不销账。分析线索写入QA，未凭阅读改旧断言。
- PR状态仍Draft/open/unmerged且mergeable_state=dirty；不新开、不自动合并、不假称可发布。恢复资产后先实跑本片生产影响面和旧综合失败，再补第二阶段性能/文件/图形。第三阶段基础闭环历史验收保留。

# P02：行动选择与实际世界一致性

## 发现与修复

基线 main 251ab161 在 `_ready` 构建地图、烘焙、刷怪、setup导演，之后才显示菜单。菜单可改变mission/op/difficulty/level_variant，但普通 `_on_menu_start(false)` 直接 `_start_run()`，未重建现场。原 `_enter_menu` 还会在现场生成后重抽pending_seed，使元数据与真实布点种子失配。

修复：构建开始前捕获五字段（地图/玩法/难度/时段/种子），开局比对；变化则保留选项重载并自动开局，未变化仍走快速路径。每日保留按当天种子重建。未ready、非菜单及重复请求不产生副作用；直接开局调用同样防旧世界；reload失败清除自动/在途标记并进入既有失败恢复。玩家开局才消费的装备/FOV/搭档设置不误触发地图重建。

## 本轮实际验证

官方 Godot `4.7.2.stable.official.ed1daf0bf`；官方SHA512-SUMS匹配后运行。

- 原生纯策略：57检查/0失败。
- 从生产main提取**实际路由方法体**，只将场景重载/Player创建的外部效果替换为夹具：基线28检查/23失败/0引擎错误，修复后28/0/0。不是把修复逻辑在测试里重写一遍。
- 原runner门禁单测16通过；新门禁单测6通过（含多组缺完成/重复完成/报错/覆盖不足/非零/超时反例）。
- 首版夹具曾因嵌套类Tree与Godot原生类重名解析失败并超时；这是夹具错误，修名SceneEffects后重跑，原失败记录未解释为产品通过。

命令：

```bash
python3 tests/mission_launch/run_isolated.py --godot /path/to/godot-4.7.2 --output /outside/project/launch
python3 tests/run_regression.py --godot /path/to/godot-4.7.2 --suites compile mission_launch --output /outside/project/launch-full
python3 -m unittest discover -s tests/tools -p 'test_mission_launch_gate.py'
```

第一条本轮已执行；第二条是完整工程恢复后的生产门槛，**本轮未执行**。基线反例可用 `--main-source /path/to/251ab161-main.gd`，预期exit1。普通Godot套件的mission_launch已登记；新增脚本及测试加入compile_probe，UID由官方引擎隔离导入生成。

## 验收边界

这是纯策略及实际方法体/依赖替身的原生测试，**不是完整main场景编译或四图实战验收**。本环境直接git私仓读取缺认证，MCP提供的raw下载链接实取HTTP失败；仅所需源文件经MCP文本恢复并按Git blob SHA核对，不声称完整clone。官方引擎正常，不以其他版本替代。

完整工程compile/UI/verify/ops/buddy、真实画面、目标Windows4060、三条历史伤害红与逮捕/退出问题仍未验收；不借用历史通过数。此提交没有修改UI布局、伤害、地图、角色或存档格式。

## 回退与下一步

本片独立普通提交可revert；保留规划和唯一PR。下一阶段补Windows可重复导出入口，再接完整流程；全工程测试必须在恢复全部依赖后执行，不让隔离绿灯冒充全游戏绿灯。

## P03 Windows交付工具

详见`docs/release/WINDOWS-PLAYTEST.md`。13个Python单测通过；原生ConfigFile验证通过；部分工程导出预检明确失败（project.godot missing）。无真实Windows包、游戏运行或硬件验收声明。

## P04 A1 命中框生命周期：原生物理负例→修复

完整生产`Hitboxes`脚本加载到官方Godot4.7.2，使用真实Area3D/CollisionShape3D/PhysicsRayQueryParameters3D。HumanoidRig/姿势为测试替身：覆盖无骨架6框、合成骨架12框、活体命中、禁用后射线穿到后方、武器层mask、全部框层/重叠状态、重复关闭、重新开启、旧节点布局无meta、已释放meta。修复前75检查/21失败/退出1；修复后75/0/退出0；两次引擎错误0。

原因：monitorable不阻止直接物理射线。set_active现在延迟关闭专用碰撞层，开启时还原32，不改变普通胶囊/墙/门的层。没有重排生产碰撞层。测试对象是完整生产Hitboxes文件，不是手抄待测方法；仅骨架替身，无模型/动画对齐、Enemy胶囊、伤害链、主游戏/Windows验收。不能据此关闭历史804/3三个红项，也不保证尸体所有物理几何均不挡枪。

复现：
```bash
python tests/hitbox_lifecycle/run_isolated.py --godot /path/to/godot4.7.2 --output /outside/project/fresh-hitbox
# --source /path/to/old/hitboxes.gd 可复现修复前负例
python -m unittest discover -s tests/tools -v
```

8个证据解析器负例/正例单测加入后，本轮工具单测合计43通过（16原runner＋6启动门禁＋13Windows工具＋8命中框门禁）；不是43个游戏场景。

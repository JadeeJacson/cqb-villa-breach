# CP1 生产回归检查点（WIP，未完成全部计划）

运行输入：main `5edcd0b4bc5ed749314e109552e0e1b5e893e743`；计划提交 `98ac832d1c77fd3c2f9f87502dbf2c198416e14d`。保留原 project.godot 与默认 scenes/main.tscn、真实 autoload 和实际 Enemy/Hostage/Buddy/Player/Weapon。没有使用最小替代工程。

引擎：官方 Godot 4.7.2.stable.official.ed1daf0bf Linux x86_64；官方 ZIP SHA256 `cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4`。

## 当前本轮结果

- 官方 run_regression.py 的 import 与 compile 通过：72 个编译目标，0 failure / 0 engine error / 0 warning。不是声明所有可选实验室逐个运行通过。
- production_death_presenter：29 checks / 0 failed，生产 Enemy/Hostage/Buddy 的死亡交接、幂等、出生帧死亡、武器释放、退休后角色保留通过；搭档完整救援中断还未验收。
- 新 surrender_hitscan.tscn，第3次运行：180 checks / 0 failures，退出0，无 ERROR/WARNING。真实 Player 世界、Weapon._fire_bullet、物理射线、Hitboxes、damage、ROE、Enemy 原生物理更新；地面/3.6m楼板/上铐后三个样本，每个8次非致命命中，然后真实手枪继续射击致死并进入生产 presenter。根节点不下沉。
- 测试将 Enemy 在 _ready 后设置为500HP，仅为延长非致命连击；未改生产伤害、武器参数或正式角色血量。跳过键鼠、弹药、后坐力，仅覆盖射线之后链路，不等同完整人工实玩。确定性夹具抑制随机反水/视觉唤醒；不替代捡枪移动测试。
- 独立工程副本仅将 stun dispatcher 恢复旧 `_move(0, delta)` 路径作为负对照：180 checks / 34 failures，地面和二楼逐枪下沉；上铐早退样本不下沉。测试能捕捉已修复的原问题。正式工程未撤销#59，也未推送反例代码。
- 严格 verify_ragdoll 当前复现：389 checks / 10 failures；5个样本超过2cm代理穿插，并未自然稳定。
- 严格 verify_arm_clearance 当前复现：28 checks / 2 failures。backpedal_front_hit forearm_L/pelvis=0.0437435m、stairs_oblique_front_hit=0.0461685m，均 worst_frame=61，deep_frames=1。这些是待修失败，不包装为通过。

## 全次数与未验证项

导入attempt1/2因恢复资源缺口失败；attempt3编译基线通过。首次hitscan夹具在Enemy._ready前设置HP，被正常配置覆盖，并遇未导入FPS资源，180/36失败；修正初始化后attempt2断言180/0但因missing interface报错，整套仍失败；补齐武器/瞄具/hands_v3资源并import-attempt5后attempt3才为有效通过。attempt4导入发生于第二次弹道前。失败日志保留在工作区，相关指纹在 evidence.json。

verify/ops/ui/buddy/blood第一轮已启动，但早于全部FPS资源恢复；不得把其后续结果无条件算为有效通过。正式别墅第一轮遇缺失bedroom基规格导致 base_changed_regenerate_full_spec，尚未验收。需要补齐原始数据后重跑，不能改hash门槛或重生成规格掩盖缺口。

下一步：完成A3捡枪/救援边界、A4正式任务；修复B类严格失败后跑23受控套件；C/D/E仍未完成，Windows/RTX4060无目标设备。历史7985/0与443ms不是本轮新成绩。

## 复现

```sh
godot --headless --editor --import --quit --path .
python3 tests/run_regression.py --godot /path/to/godot --suites compile --output /outside/project/compile
godot --headless --fixed-fps 60 --path . res://tests/character_gameplay/surrender_hitscan.tscn
godot --headless --fixed-fps 60 --path . res://tests/character_gameplay/production_death_presenter.tscn
```

本检查点只新增测试和证据，不修改运行代码/默认入口/存档。回退只需revert本提交，不要回退#59或#55。

# 手枪外观与滑套表现 V1

## 范围与状态

原创黑色聚合物服务手枪游戏外观。模型、分件、语义接口、滑套往复/空仓挂机的独立表现已制作。后续按用户要求，已接既有第一人称导演与 V4 双手动作首版，详见 `WEAPON-PISTOL-FPS-V1.md`；**生产代码已接线，但完整游戏、最终手指贴合和实机验收未完成**。接管时使用本 PR 手枪外观；不改弹药/弹道/伤害数据、地图、存档或默认入口。

分支 `feat/weapon-pistol-model-20261022`，Draft PR #58。实际起始父提交 `251ab161a22d90067a42e77ee4f45f38293beb73`；制作期间 main 前进到 `f97cc07af8884dd13e36e7654250d251531307de`，通过普通 merge 同步，合并提交 `03300f4e3160599f628d82190658a892e2a65ed1`。没有 force-push、合入其他 agent 功能分支或合并本 PR。

## 模型与分件

- 56 网格 / 10,292 三角形 / 5 个语义模块；4 个自包含 glTF：`core`、`slide`、`barrel`、`magazine`。
- `core` 保存枪身/握把、镂空护圈、扳机、控制件及全部语义树。滑套、枪管、弹匣由专属加载器挂到原节点，无静默补锚点。
- 5 个模块：枪身、滑套、外观枪管、弹匣、控制件。每个独立活动件以局部变换驱动，不写枪械整体姿态。
- 米制、Godot +X 右 / +Y 上 / -Z 枪口，根与 `WPN_Body` identity。原生源轴为 Blender +X 右 / +Y 枪口 / +Z 上。
- 仅有原创外部可见结构、PBR 微纹理、后部防滑槽、握把点纹、销钉和机械瞄具。没有功能性内部机械、制造图纸、品牌或铭文。
- 当前为完整外观候选而非最终写实精品：独立 UV/磨损/法线烘焙、LOD、材质合批和最终材质精修未完成。

## 锚点与附件

精确局部变换见 `assets/models/weapons/realism_v1/pistol/interface.json`，命名空间 `realism-pistol-v1`。

| 接口 | 所属 | 用途 |
| --- | --- | --- |
| WPN_Grip_R / WPN_Support_L | WPN_Body | 手枪双手接触参考；FPS 适配器已用于 V4 目标解算，最终皮肤贴合未验收 |
| WPN_Magwell / MagazineSeated / MagazineOut | WPN_Body | 可拆弹匣接口；Out 为美术展示位，不是已验收换弹路径 |
| WPN_MagazineGrip | WPN_Magazine | 副手抓匣参考 |
| WPN_Muzzle | WPN_Barrel | 枪口权威位置，随外观枪管运动 |
| WPN_EjectionPort | WPN_Slide | 随滑套；局部 +X 为抛壳方向 |
| WPN_ChargeHandle | WPN_Slide | 手拉滑套的接触参考，不是第二个活动件写入者 |
| WPN_OpticSocket | WPN_Slide | 共享附件 identity 安装，随滑套运动 |
| WPN_SightRear / WPN_SightFront | WPN_Slide | 机械瞄准线 |

无枪托、无可见选择杆，分别明确 `not_applicable`，不创建假节点。可见往复件使用 `WPN_Slide`；不伪造步枪枪机或 AK 拉机柄。

默认 `none`；兼容共享 `sq01_frameless` / `sq02_thinframe`。枪身只含低矮安装轨；没有把共享 AK 顶轨或一份瞄具模型复制入本枪目录。拒绝 `embedded`、未知 ID 和缺插槽请求；失败保留已有附件。光学脚本/几何/Shader 均原样复用目录。

## 活动件与接线契约

- `pistol_component_motion.gd` 只保存视觉状态，无弹量权威。
- `confirmed_shot(ammo_after)` **只能在 Weapon 确认打出一发后调用**；正常射击往复复位，末发到后位后保持挂机。没有定时自动解锁。
- 装入弹匣本身不会解锁；在真实换弹提交之后，由对应时间轴的滑套释放标记调用 `release_after_commit(ammo_now, true)`。空匣/未提交释放被拒绝。
- `sample_magazine(p)` 由调用方时间轴驱动，不另跑换弹结算计时器。
- 独立模型 lab 可用 `reset_from_weapon(ammo_now)` 复位。正式 FPS 适配器额外保存已提交未放套状态；切枪、死亡、取消不能仅因 ammo>0 就清除该锁，见后续 FPS 契约。
- `pistol_model_view.gd` 只写滑套/外观枪管/弹匣局部变换。枪身最终姿态仍留给既有 pose pipeline，不能与旧导演同时抢写节点。
- 独立 lab 有明确的 3 发 **演示弹量**，不代表生产 Weapon 已接入。`R` 仅演示提交后的释放，不是完整手部换弹动画。

## 观察与重建

入口 `scenes/labs/pistol_model_lab.tscn`，或 `start-pistol-model-lab.bat`。1/2 左右、3 顶部、4 三分之四、5 机械 ADS、6 红点 ADS；Space 演示射击，R 演示已提交换弹/释放，M 拆匣，C 取消复位，F1/F2/F3 切附件。

```sh
blender -b --factory-startup --python tools/art/build_realistic_pistol.py -- "$PWD" /data/weapon-qa/pistol-delivery
python tools/art/validate_realistic_pistol.py "$PWD"
python tests/test_pistol_static.py
godot --headless --audio-driver Dummy --path "$PWD" --editor --import --quit
godot --headless --audio-driver Dummy --path "$PWD" --script res://tests/verify_pistol_model.gd
# 必须有真实图形环境；输出放仓库外。
PISTOL_CAPTURE_DIR=/data/weapon-qa/pistol-frames godot --audio-driver Dummy --path "$PWD" --script res://tests/rec/pistol_shots.gd
```

生成器只保存 `*.generated.blend`，不覆盖手工源。原生源单独交付，未建立/验收二进制 Git LFS 链。原生二进制、工具、缓存、截图、参考图与用户存档不入源码仓库。

## 第一人称准备与下一门槛

已提供实际相机的机械瞄具和 SQ02 光学视角、68° FOV 候选、300mm 眼距候选、双手/弹匣锚点与活动件表现接口；投影测试覆盖 60/68/80° 与 16:9/4:3。这里只证明瞄准线投影不漂移，不证明手部接触、遮挡或完整 ADS 已通过。

上述为模型阶段准备。后续 FPS 阶段已制作专属 profile/空仓与战术时间轴、V4 双手和既有导演事件接线，并运行受影响基础/V4 套件；详见 `WEAPON-PISTOL-FPS-V1.md` 和 `qa/weapon-pistol-fps-v1/README.md`。真实库存/弹道仍需完整游戏联测，不能用替身测试替代。新枪加载必须零锚点 fallback。

专项结果、失败记录、工具来源与边界见 `docs/qa/weapon-pistol-v1/README.md`。Windows/RTX 4060、性能、完整游戏、第三人称/世界掉落均未验收。

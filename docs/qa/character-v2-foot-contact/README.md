# 人物 V2：站定脚接触小片

基准：远端 main `b4889297e2d3ecf9ac008feb6901c4999ddc9f1f`，独立分支 `feat/character-v2-foot-contact`。不修改原 v2 / v2_authoring_probes 交付，不改生产 Enemy/Buddy/Hitboxes、地图、枪械、project.godot；不带回关闭的 PR #2；服务翼 PR #3 保持独立。

## 实现前冻结的门槛

第一小片仅制作双脚站定的重心转移/轻度屈膝，4 秒循环；不做步态、站蹲转换、举手跪下或完整换弹。原生 IK 目标保留固定支撑，骨盆做连续转移，下腿/踝及混合权重靴筒随实际解算变化。不是通用运行时接地系统。

- Blender 世界 Z=0 为地面，Godot 对应 Y=0；不能升降地面追踪鞋或隐藏网格。
- 实际鞋面/靴筒/鞋底的最深穿地 ≤1 mm。
- 每只鞋 10 个原始平底支撑顶点（包含后跟和前掌），最大离地 ≤2 mm，水平漂移 ≤2 mm。
- 按半帧采样检查；鞋顶点连续位移 ≤20 mm/半帧，腿末端接缝 ≤6 mm。
- 另检查循环端点、真实裤脚/靴筒、至少正/侧/后/脚近景关键帧及连续播放；数值通过不能替代逐图检查。
- 穿地 10 mm 和横移 10 mm 两类真实蒙皮反例必须拒绝。资源/动作/骨架不兼容继续显式失败。

## 本轮实现前基线（不是沿用旧成绩）

固定 Blender4.5.4 LTS / MPFB2.0.18 commit d0a32e57... 重建原生源和上一片三段烘焙；旧 `authoring_body_foot_probe` 实际鞋顶点 97 个整数/半帧采样：每侧504鞋顶点、10支撑顶点，最深穿地58.12 mm，最大支撑离地22.61 mm，最大支撑水平漂移42.24 mm。三个接触门槛均失败；完整结果 `reports/baseline.json`，原始收尾日志 `runs/baseline.log`。该旧练习不修改。

## 当前状态

新站定动作已制作/烘焙并完成下述本片Linux独立验收；远端审计和普通merge状态以PR #6为准。不是完整人物/游戏/硬件验收，不称GitHub CI通过。

| 本轮输入/门禁 | 成绩 |
| --- | --- |
| 原生四链重建 / 另开蒙皮 / 全身控件 | 33/0、14/0、211/0，原始收尾JSON/log保留 |
| 新控件→164变形骨烘焙 | 97姿态，最大矩阵误差1.43e-6，rest误差0 |
| 新烘焙源重开接触 | 193整数/半帧，1008鞋顶点＋20平底支撑顶点；最大漂移0.0041mm、最大离地0.5005mm，穿地/横移10mm反例拒绝 |
| 新原生编辑源重开 | 8/0；308驱动、四链IK和原始动作关闭两开关回放保留；整数/半帧与烘焙最大矩阵组件差1.43e-6 / 8.13e-5 |
| 干净Godot交付 | 最终1111/0；九模块SHA，缺模块/缺动作/错inverse-bind均拒绝 |
| Godot连续两循环 | 60Hz、481姿态、2263/0，最大支撑漂移1.80mm、离地1.03mm，无鞋面/鞋底穿地、循环位置误差0 |
| 实际图形 | 12关键帧＋1背景诊断＋8时间序列联系表逐张记录；全身/脚各481帧两循环 |

Godot导入插值导致漂移大于Blender源，门槛未放宽；不能把接近2mm的Godot结果说成绝对零脚滑。固定地格/地面不随脚运动。鞋身/前掌不主动抬起，脚踝对胫骨角度通过原生腿IK变化，靴筒维持shin/foot混合；这是一个双脚支撑片段，不是通用接地或脚底滚动系统。

连续图形为AnimationPlayer 60Hz离线推进，2×4秒，每帧实际渲染；不是12关键帧拼出的假录像。目检使用15Hz抽帧联系表逐格查看，不宣称人类实时窗口观看。完整PNG帧仅本地保留，逐帧指纹入仓；标准HTML嵌入压缩MP4可在本地浏览器打开，录像与源PNG不混称逐字无损。

### 制作与运行命令

先按制作README恢复固定Blender4.5.4/MPFB2.0.18、四张纹理、foundation/build/native/full-authoring链；保留art_sources/.gdignore。随后仓库根执行：

```sh
"$BLENDER" -b --python-exit-code 1 --python art_sources/characters/v2/tools/bake_authoring_probes.py
"$BLENDER" -b --python-exit-code 1 --python art_sources/characters/v2/tools/test_foot_contact.py -- --baseline
"$BLENDER" -b --python-exit-code 1 --python art_sources/characters/v2/tools/bake_foot_contact.py
"$BLENDER" -b --python-exit-code 1 --python art_sources/characters/v2/tools/test_foot_contact.py
"$BLENDER" -b --python-exit-code 1 --python art_sources/characters/v2/tools/test_foot_contact_native.py
python art_sources/characters/v2/tools/package_gltf.py art_sources/characters/v2/runtime/foot_contact.glb assets/characters/v2_foot_contact
python art_sources/characters/v2/tools/accept_foot_contact.py --godot "$GODOT" --project . --evidence /path/to/contact-qa
"$GODOT" --path . res://scenes/labs/character_v2_foot_contact_lab.tscn
```

两循环数值补验：设置CQB_CONTACT_TWO_CYCLES=1和CQB_CONTACT_REPORT，再运行tests/character_v2_foot_contact_probe.tscn；完成标记2263/0。测试不引用生产autoload，在独立临时工程执行；主游戏全量未运行。

原生源foot_contact.authoring.generated.blend含EDIT_standing_weight_shift控件动作和全部原始动作；Body_FK=1/Limb_IK=1用于本片，播放旧动作必须两者=0。目标依旧ready初始化，不新增自动匹配。单写入者的独立foot_contact.generated.blend只含新clip烘焙，去掉残留约束以免删除驱动后冻结FK影响；前者保留原生Rig。手工精修另存非generated名。

### 本轮失败/诊断保留

- 私有Git直接clone无凭据，改由现有GitHub连接恢复选定文件并验证blob，未克隆完整历史；不推本地合成提交。
- Blender官方下载主站Cloudflare403，NLUUG官方镜像恢复同版；初缺libGL，系统依赖恢复。
- 首版使用animation_data_clear误删原生驱动，烘焙最大组件误差0.251；改为只清action并独立烘焙单写入者。其后constraints.clear API不存在，改逐项remove；原失败日志保留。最终另开源核对308驱动全部保留，不能把早期候选当原生Rig通过。
- 穿地反例误用root局部Z（实际不对应世界向下），反例未拒绝；改世界矩阵平移后两类真反例正确拒绝，失败日志保留。
- Godot循环旋转首版29项误报：acos(dot(q,q))对同一float32四元数也报约0.001rad，位置相同；改符号不敏感弦长求角，保留原0.0001rad门槛及失败日志。
- 侧/后上方暗区用独立平地背景对照：来自既定WorldEnvironment暗背景，弧形背景没有覆盖该区域，不是人物黑网格；未全局补光/隐藏角色，诊断图保留。
- 连续目检图首次字体路径缺失，修复用已安装字体；不是动画失败。
- GitHub Checks本轮403，未经平台CI验收；所有图形V-Sync警告保留。

袖口/肩领/裤脚仍粗糙，不做整套美术；本片无新明显贯通破口，未为美术债而重做鞋服。真实站蹲、举手跪下、持枪/换弹、游戏事件/命中区/布娃娃/LOD/生产整合未验收。并行服务翼#3和枪械#5不改。

环境从缺失缓存恢复；通过连接下载的部分远端文件按 Git blob 校验，未克隆私有 Git 历史，不推本地合成历史。Blender 官方主下载站 Cloudflare 403，改用 NLUUG 官方镜像的同版包。人体基础是 MPFB CC0，插件 GPL 与数据许可分开。`.blend` 仅 `.generated.blend` 重建，不宣称完整 LFS 二进制链；Windows4060/真实音频/主游戏全量回归均不在本片已验收范围。


图形复查（已有显示环境，Linux可先启动Xvfb并设置DISPLAY；显式Dummy音频）：

```sh
python art_sources/characters/v2/tools/capture_foot_contact.py --godot "$GODOT" --project . --evidence /path/to/graphic-qa
python art_sources/characters/v2/tools/build_foot_contact_review_sheets.py --evidence /path/to/graphic-qa
```

脚本只录制/生成联系表，不自动将manual reviewed置true。实际观看者必须逐张记录观察，关联源PNG/包装SVG/录像及运行日志指纹。截图不是最终美术/硬件认证。

终端日志入仓仅规范化CR/换行与行尾空白，诊断文字/失败不删；原始本地日志字节指纹和入仓指纹见 reports/log-normalization.json。视频编码日志不是引擎门禁成绩。


## 发布前并行协调

初始基准b4889297不改写。发布前远端main已到1304eb8（PR #5普通merge）；只读取并完整保留其计划/重构追加记录，再追加本人物记录。枪械模型/接口/证据不改，本片不接入它做换弹。远端逐blob/子树指纹结果见remote-delivery-audit.json；本片测试仍为独立人物夹具，不冒称合并后的主游戏全量回归。

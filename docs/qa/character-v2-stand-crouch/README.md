# 人物 V2：站立↔蹲下独立转换

初始远端main：eb34bcca743e33a148e8719768083d887ddb3574。独立分支feat/character-v2-stand-crouch。只做这一组转换；不改站定接触样板、旧v2/authoring资产、枪械/地图/生产Enemy/Buddy/Hitboxes。并行服务翼PR #3不动，武器PR #5成果保留。

## 实现前冻结

- 从原生全身控件制作stand_to_crouch、crouch_to_stand，各2秒；原地、双脚支撑，不靠瞬移或隐藏网格。两clip在同一站/蹲端点连接，分开关键帧，不拿旧独立蹲循环当转换。
- 骨盆下降0.25–0.32m；低点两膝实际弯曲45–130度，膝不碰地；上体适度前倾、双手随上体路径运动，不接训练枪或最终枪械。
- 沿用实现前真实鞋面/鞋底顶点门槛：最深穿地≤1mm，后跟/前掌支撑点最大离地/水平漂移各≤2mm，腿链接缝≤6mm。地面固定，不逐帧移动地面或演员节点抵消误差。
- 24fps整数/半帧和Godot60Hz采样；实际手腕每半帧位移≤30mm，鞋顶点每半帧≤20mm，任意骨连接点单步≤30mm。实际衣裤、靴筒目检；不能只看骨骼位置。
- clip连接处所有164骨位置差≤0.1mm、旋转差≤0.0001rad；近端速度检查：连接前后每1/60秒骨点位移≤3mm，避免端点突然跳动。
- 缺模块/缺动作/错inverse-bind必须明确拒绝；真实下移/横移10mm反例必须拒绝。原164骨rest/inverse-bind不变。
- 至少正/侧/后、低点膝踝/裤脚/双手近景和连续转换序列逐图查看；穿插/破口不得用自动化通过掩盖。记录失败、环境/图形警告；不是最终美术、深蹲训练标准、任意运动地面或生产状态机验收。

## 开工状态

先测旧ready_idle/crouch_ready独立循环及直接切换的基线；新转换尚未实现。验收结果只在实际执行后追加，不沿用PR #6的计数。固定Blender4.5.4、Godot4.7.2、MPFB2.0.18；源二进制仍无完整LFS链。


## 本片最终实现与恢复后复验

以上“开工状态”保留为先测后做的历史记录。现在独立转换双clip已实现，验收范围如下；远端提交/合并状态以PR #8与remote-delivery-audit.json为准。

| 输入/门禁 | 本次恢复后实际执行 |
| --- | --- |
| 原生控件→变形骨烘焙 | 各49姿态；最大整数矩阵误差约1.79e-6，rest不变 |
| 另开原生与烘焙源 | 18/0；308驱动/四链IK保留，原动作关闭两开关回放保留；整数/半帧实际鞋顶点检查及世界下移/横移10mm反例均拒绝 |
| glTF九模块恢复 | 九份SHA-256与远端b5a1ce41完全一致；原164骨rest/inverse-bind精确一致 |
| 干净隔离Godot | 4846/0，1008鞋顶点/20支撑点、60Hz、481采样；缺模块/clip/错误inverse-bind反例明确拒绝 |
| 实际Godot接触/转换 | 无穿地，最大漂移0.646mm、离地0.825mm，接缝0.027mm；骨盆降280mm、两膝90.8度；近衔接单步0.319mm、循环位置差0 |
| 自然自动播放回调 | 3/0；492帧，完整两循环顺序正确；最大骨点步长7.38mm |
| 实际图形 | 11关键帧＋8联系表逐图审查；全身/脚各481帧连续真实渲染，HTML压缩MP4与完整逐帧SHA索引 |

原生/烘焙半帧矩阵组件差最大0.000387，整数约1.79e-6；旋转组件不是米，不称“半帧误差0.387mm”。接触与路径另按真实变形顶点/骨点度量。两clip用五次ease、0速/0加速度端点；控件层保留全部原生约束，独立烘焙层删除约束确保AnimationPlayer唯一写入。固定root下移1.5mm只是一次性静态源鞋底校准，各帧相同，不逐帧移动演员或地面掩盖接触。

### 观察与复跑

固定工具链和上游安装按制作README；本次从既有buddy_v2.animation-authoring.generated.blend缓存恢复，不宣称空源目录全链重建。生成器只写*.generated.blend，手工精修另存新名，二进制LFS链仍未完成。

```sh
"$BLENDER" -b --python-exit-code 1 --python art_sources/characters/v2/tools/baseline_stand_crouch.py
"$BLENDER" -b --python-exit-code 1 --python art_sources/characters/v2/tools/bake_stand_crouch.py
"$BLENDER" -b --python-exit-code 1 --python art_sources/characters/v2/tools/test_stand_crouch.py
python art_sources/characters/v2/tools/package_gltf.py art_sources/characters/v2/runtime/stand_crouch.glb assets/characters/v2_stand_crouch
python art_sources/characters/v2/tools/check_stand_crouch_contract.py
python art_sources/characters/v2/tools/accept_stand_crouch.py --godot "$GODOT" --project . --evidence /path/to/crouch-qa
"$GODOT" --path . res://scenes/labs/character_v2_stand_crouch_lab.tscn
```

独立lab可拖转/滚轮/Space暂停/B骨骼/1或2选clip，默认animation_finished自动双向衔接；实际回调测试tests/character_v2_stand_crouch_playback.tscn，环境变量CQB_CROUCH_PLAYBACK_REPORT指定报告路径，用--headless --max-fps 60运行。数值接触测试已经手动逐帧采样，回调另验以免只测capture手动切换。

图形隔离工程不带生产autoload，只复制本片资产、scripts/characters/v2、对应scenes/labs和tests并用最小project.godot。Linux可xvfb-run -a运行capture_stand_crouch.py --godot "$GODOT" --project /path/to/isolated-project --evidence /path/to/evidence，再运行build_stand_crouch_review_sheets.py --evidence同路径。录制是离线60Hz时间推进，不是实机帧率；联系表15Hz抽样裁剪/缩放且JPEG90交付，PNG主帧只在本地，全部逐帧SHA入仓；关键帧SVG无损嵌PNG，HTML嵌MP4为压缩录像，不冒称无损/每帧人工细查。

### 失败、环境恢复与范围

基线旧独立ready/crouch并无站蹲过渡，直接切换骨盆(0,0.16,-0.31)m；微量2mm支撑离地超门槛保留在baseline.json，未降低阈值。先前测试/合同/图形失败日志保留原runs，不以最后一次通过抹去。

环境切换后未提交录像/目检归档丢失，故重新重建/重跑/录制并重新目检。私有git clone因无凭据失败，使用已有GitHub连接恢复完整文本及九模块精确重建，未克隆完整Git历史、未推合成历史。再次缺libGL、XCursor导致启动失败，原错误日志与依赖恢复记录见runs/recovery；失败图形回退Wayland也失败，不算成功验收。成功图形全部有V-Sync不支持警告，使用Dummy音频。

袖口/肩领/裤脚切边、膝后硬折与靴筒重叠仍是样板粗糙处，未以修美术扩范围；没有用隐藏衣鞋或旧节点人掩盖。空持枪手位不验握枪/瞄准/换弹，没替换生产人物。主游戏全量、Windows/4060、真实音频、任意地形接地、举手跪下、武器事件/弹药、命中区/布娃娃/LOD未验收。Checks403且零commit status pending，不称平台CI通过；服务翼和枪械成果不变，普通merge不绕保护。

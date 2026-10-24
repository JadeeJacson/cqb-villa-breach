# Pistol V1 专项 QA

## 结论

原创外观、语义分件、独立滑套循环/末发挂机表现通过本轮静态与专项引擎检查。**不等于正式 V4 第一人称、生产射击/弹药/换弹、最终写实美术或 Windows/4060 通过。**

- 模型：56 网格、10,292 三角形、5 语义模块；4 自包含 glTF。
- 静态：10,842 checks / 0 failed，包含逐三角形和逐属性检查，不是 10,842 种功能。
- Python：4 tests / 0 failures，其中 1 正常资源与 3 损坏资源反例（越界索引、零面积、NaN）。
- Godot：59 checks / 0 failed；最终日志无 Parse/Script/运行时错误。
- 图形：实际 Godot 18 PNG；Linux llvmpipe 软件渲染，1280×720，Compatibility/OpenGL，Dummy 音频。保留 V-Sync 不支持警告；不是实时 FPS 或目标 GPU 验收。

## 工具与环境

原目录无 Blender/Godot/gh，无本地完整仓库/CLI GitHub 凭据。本轮经 GitHub MCP 读取指定文档、生成器、目录与共享依赖；本地是针对性还原的制作文件，不冒称完整 clone/本地 main checkout。分支与提交全部通过 MCP 普通增量操作。

- Blender `4.5.3 LTS` / `67807e1800cc`，Linux x64；Berkeley Blender 发布镜像：https://mirrors.ocf.berkeley.edu/blender/release/Blender4.5/blender-4.5.3-linux-x64.tar.xz 。包 SHA256 `975c58fcb244273838534bba771e64ad87739216b0f9b39a888531a49a72d845`，与项目已登记的该版本校验值一致。官方主站返回 403，未换用新版。
- Godot `4.7.2.stable.official.ed1daf0bf`，来自 https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_linux.x86_64.zip 。下载包本轮 SHA256 `cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4`；这是实测文件指纹，不冒称另做签名认证。
- 首次 Blender 因缺 libGL 启动失败；安装系统图形依赖后重试。工具和包均在仓库外。
- 新脚本 `.uid` 来自该 Godot 的隔离工程导入，未手造或重写既有 UID。

## 执行与覆盖

实际路径 `/data/cqb-villa-breach` 为制作目录；`/data/weapon-qa/godot-project` 为隔离专项工程，仅复制本枪与未修改的共享资产依赖，无生产 autoload/默认场景。

```sh
/data/weapon-tools/blender-4.5.3-linux-x64/blender -b --factory-startup \
  --python /data/cqb-villa-breach/tools/art/build_realistic_pistol.py -- \
  /data/cqb-villa-breach /data/weapon-qa/pistol-delivery
python /data/cqb-villa-breach/tools/art/validate_realistic_pistol.py /data/cqb-villa-breach
python /data/cqb-villa-breach/tests/test_pistol_static.py
/data/weapon-tools/Godot_v4.7.2-stable_linux.x86_64 --headless --audio-driver Dummy \
  --path /data/weapon-qa/godot-project --editor --import --quit
/data/weapon-tools/Godot_v4.7.2-stable_linux.x86_64 --headless --audio-driver Dummy \
  --path /data/weapon-qa/godot-project --script res://tests/verify_pistol_model.gd
DISPLAY=:88 LIBGL_ALWAYS_SOFTWARE=1 PISTOL_CAPTURE_DIR=/data/weapon-qa/renders-final-fixed \
  /data/weapon-tools/Godot_v4.7.2-stable_linux.x86_64 --audio-driver Dummy \
  --rendering-method gl_compatibility --path /data/weapon-qa/godot-project \
  --script res://tests/rec/pistol_shots.gd
```

覆盖：单位根/锚点父级与位置、全部资源可解码、索引/UV/法线、零面积；none/SQ01/SQ02、embedded/未知/缺插槽拒绝与失败原附件保留；缺合同项/错误抛壳口反例；枪口随枪体、抛壳口随滑套；正常往复、末发挂机、禁止定时解锁、空匣/未提交释放拒绝、已提交显式释放、弹匣移出/复位、空仓取消与带弹复位；30/60/120/240Hz 终态一致；60/68/80°、16:9/4:3 机械瞄准线投影。投影/终态检查不代替完整动作视觉和生产输入检查。

## 重试与失败保留

- 第一版静态：14,566/948 failed，Boolean/倒角退化三角形；不是引擎导入失败。
- 第三版：13,360/1 failed，剩余极小面经 glTF 浮点量化退化；修复源网格并重建，没有放宽验证器零面积门槛。
- 第四版：12,284/0；第五版：10,236/0（修正大块枪身轮廓和握把开口，删除悬空背带纹理条）；第七版：10,840/0（增加拇指凹面、修正后部防滑槽）。
- 最终平面法线修正：10,842/0，仍为10,292三角形。次数/检查数变化来自实际拓扑和属性记录，不沿用旧计数。详见 `static-attempts.json`。
- 初次逻辑专项 48/0；增加合同缺项/错误变换与 FOV/宽高比检查后 59/0；最终资源再跑59/0。
- 首次图形编译因动态 view 的 `optic` 类型推断失败，显式声明修复；环境反射枚举拼写不符，经实际 ClassDB 查询修复。之后图形捕获各18帧完成，未把失败轮算通过。
- 目检发现滑套大平面法线伪影、初版拆匣不在镜头内；分别修正法线/检查相机后重拍。旧轮仅在仓库外保留，不把最好的一帧代替整个动作。

## 空目录重建

另外创建 `/data/weapon-qa/rebuild-project`，从相同独立生成器完整运行，静态同为10,842/0。

`interface.json` 逐字相同；节点树/材质/纹理/属性定义、几何位置/法线/索引精确一致。4个glTF的实际UV有约1e-7级插值差异（逐 accessor 差异见 `rebuild-accessor-comparison.json`），因此buffer与文件SHA不相同，build-report中的指纹自然不同。**可重建不等于已实现逐字节确定性。** 未用哈希相同的假结论掩盖差异。

## 逐图检查（构图与活动件可读性，不是最终美术签收）

| 图像 | 本轮观察 |
| --- | --- |
| left | 整枪轮廓、护圈开口、握把与底板可读；无剪裁；该侧光较暗但并非纯黑掩盖 |
| right | 枪身、金属滑套和抛壳窗可区分；没有铭文/商标 |
| top | 顶部瞄具座/后缺口/前准星/抛壳开口可见，无重复轨 |
| threequarter | 握把后侧、凹面、防滑槽与开口可读；修复大平面法线伪影 |
| fps_iron | 前准星与照门中心对齐；无手部，枪握把下缘为此构图有意出框 |
| fps_optic | 使用共享 SQ02，真实镜片红点居中；不宣称生产ADS/手部接触通过 |
| locked | 滑套保持后位，外观枪管露出，枪体没有随之整体移动 |
| mag_out | 修正镜头后完整枪体和独立弹匣均入镜，二者分离可见 |
| cycle_00 | 静止前位，作为循环起点 |
| cycle_01 | 滑套开始后移，枪体未动 |
| cycle_02 | 后移中，枪管露出增加 |
| cycle_03 | 后移峰值，无爆开/丢件 |
| cycle_04 | 开始回程，滑套与瞄具座一起移动 |
| cycle_05 | 回程中，枪体/弹匣仍稳定 |
| cycle_06 | 继续回程，枪管外露减少 |
| cycle_07 | 接近前位，无零件漂移 |
| cycle_08 | 接近复位，与前位结构一致 |
| cycle_09 | 回到起点，端点一致 |

18张最终图的SHA在 `frame-fingerprints.json`；原图/慢放GIF/原生blend单独交付，不把临时截图或二进制渲染塞进仓库。慢放GIF只取真实Godot正常循环帧，**不是实时速度、完整枪声/枪口焰或生产游戏录像**。

## 未验证与回退

- 正式 P-17 / Weapon / 状态机 / V4 双手未接线；未实现完整双手换弹动画或游戏弹药提交联测。lab演示弹量和按钮释放不替代这些门槛。
- 未验证腰射/冲刺/切枪/死亡的正式手臂构图、精确接触/骨长/缩放误差、近墙/近裁剪组合、第三人称/掉落、听感。
- 本枪资产加载器无补锚点fallback；现有生产导演未动，不能因此称其旧fallback已清零。
- 既有 realistic_weapons / square_reflex / fps_director / 基础与V4手臂换弹套件本轮未重跑：共享实现、旧枪、手臂和换弹构图未修改；本轮仅用专属套件验证新资产与原样复用的附件安装路径。以后正式接线需跑对应受影响套件。
- 主游戏全量compile/verify/ops/UI/buddy未运行；无完整clone，不宣称全项目成功。平台CI状态另外记录，不借用本地绿灯。
- Windows/RTX4060/帧时间完全未测。56网格尚未做LOD/合批优化。
- 回退：关闭PR或删除本PR新增手枪专属文件。未改生产共享文件、默认入口或存档；只保持Draft，等待制作人评审。

# AR / AK 写实外观候选 V1：实测与限制

基准 main 1304eb8bffd908ca9b92a6009300907b64a226ad；独立 feat/weapon-model-realistic-ar-ak，PR #7 提前保存范围/来源，随后普通增量提交。旧 carbine_v1 Demo 保持，人物/服务翼并行文件、生产武器与规则不动。候选未宣称最终照片级/AAA 或生产接入完成。

## 本轮实际交付检查

|检查|当前结果|独立空源重建结果|
|---|---|---|
|Blender 4.5.4 LTS 独立重开 AR 源|763 / 0|763 / 0|
|Blender 独立重开 AK 源|451 / 0|451 / 0|
|Godot 4.7.2 干净无 autoload 项目，实际模型/材质/UV/法线/锚点/分件/按键|2478 / 0|2478 / 0|
|Xvfb 实际图形同套件|2478 / 0|未另跑冷源图形（冷源做实际 headless 导入/检查）|
|逐图目检|12 张分别打开并记录|不借此宣称冷源另拍 12 张|

Source 检查包括闭合/正体积/退化面/单位/保存 Empty、packed 图像、UV 与25个真实表面 BVH 分离采样。引擎检查读取实际 ArrayMesh、索引/三角形、法线/UV、PBR/纹理、包围盒；真实 Input 事件切两种枪与六视角、装拔/复位/运行帧动画。移动握点、缺锚点、错误焊接层级、未知枪型及缺资产均拒绝，不回退方块。

验收由外部超时、进程退出码、全日志引擎错误、唯一完成标记及覆盖数共同判断。最终实际计数下降是删除10个悬空 AK 握把装饰网格；所有剩余网格保留同样的逐面检查与25个分离样本，不降低容差、不跳失败样本。

本次当前/空源重建的12个 glTF/接口文件字节相同，见 reports/rebuild-comparison.json。这仅描述本次实际输入对比，不承诺所有机器/Blender版本或.blend逐字节确定。

## 失败、修复与警告

- clean-01 首次复制缺 family 目录直接 FileNotFoundError，未算测试通过；保留记录，修正逐目标 mkdir。
- AK 原薄板两面退化；AR 布尔开孔 n-gon 在真实导出后出现3个零面积三角形，之后源共线切孔面仍单独失败。固定显式三角化/溶解冗余共线顶点，保留真实失败报告，修后源和引擎均重验。
- 一次 AR 枪托孔在拓扑清理后闭合失败，改变孔位后源重验。没有用引擎通过掩盖源失败。
- 预览反射枚举两次 Parse Error（REFLECTED_SOURCE_SKY / REFLECTED_LIGHT_SOURCE_SKY），native 超时且失败；实际 ClassDB 查询为 REFLECTION_SOURCE_SKY，修正。相关日志保留，不以退出0当绿灯。
- 首轮图金属过黑/边高光过强；按涂层/裸钢区分材质，并使用真实预览环境反射。护木三角明暗破面、枪托锁扣/AK后瞄支座缺连接、AK握把悬空细线均在逐图发现后修正或移除，重拍重看。
- 所有实机图与图形测试为 Linux Mesa llvmpipe Compatibility 软件渲染、1600×900、Dummy 音频，V-Sync 不支持驱动警告保留。不是 Windows / RTX4060 / 真音频或 FPS 验收。
- 本轮未读 GitHub CI；此前 Checks API 403 不是本轮成功证据，不宣称平台 CI 通过。没有完整 Git LFS 二进制提交/拉取链。

views/*.svg 只是实际 Godot PNG 的标准无损内嵌包装；不是新绘制示意图，不当运行时模型。visual-review.json 有每张原 PNG / SVG 指纹与分别观察。细节图仅在专用 SubViewport 内裁掉非焦点部分，不与 UI 重叠；全景包含完整枪体与完整分离弹匣。

## 仍未验收 / 下一步

这些是按照片观察重做的外观候选，尚需制作人确认方向。木纹仍规律平铺、轮廓细节与材质尚可继续精修；独特 UV/磨损/烘焙法线、LOD/合批与预算、正式附件/ADS光学、独立拉柄动作未完成。AK 展示只作美术分离，非真实装入动作。

人物手指、贴肩、眼瞄、完整换弹/抓取/reparent/事件与生产第一/第三人称整合未验收；主游戏 verify/ops/UI/Buddy 全量未跑，不挪用旧绿灯。未改变射击/弹药/伤害/背包/交互、骨架/Enemy/Buddy/Hitboxes、地图/任务/主入口/project.godot。

可重现命令在 art_sources/weapons/realism_v1/README.md，参数/尺寸在 docs/WEAPON-REALISM-V1-INTERFACE.md，照片来源/许可在 REFERENCES.md。

## 当前最新：手臂 Revision 3（Draft PR58）

输入50c0f9e，main普通同步67987a9→父849b72e。低肘+前臂分支+V4匣袋供弹口向上+袖子体积。八组最终实际专项通过；新arms6089/0、原refiner30/0。详见 `../weapon-pistol-fps-v1/revision3/README.md`。完整游戏/Windows/目标GPU未验收，仍Draft不合并。此处新增概述，以下为历史记录。

# Pistol V1 恢复入口

- Draft PR #58；分支 `feat/weapon-pistol-model-20261022`。
- 初始实际父提交 `251ab161a22d90067a42e77ee4f45f38293beb73`；普通同步 main 的提交 `03300f4e3160599f628d82190658a892e2a65ed1`，对应main `f97cc07af8884dd13e36e7654250d251531307de`。
- 读取 `docs/WEAPON-PISTOL-V1.md` 与本目录 README；以远端最新分支为准，不从旧分支接手。
- 模型阶段历史：56网格/10292三角形；静态10842/0，Python4/0（3负例），Godot59/0，实际图形18张。不是后续 FPS 接线结果。
- 后续 FPS 阶段直接父提交9fad43db6effea6ffdd8fbd44487ac4bb88e3985，已普通同步 main e482cf62a4b650019571d5e2a146c75b42ee831c。第一人称/V4双手动作首版代码已接线，姿态62/0、导演104/0、手枪721/0、基础与V4换弹各4172/0；库存/弹道使用替身，未完成完整游戏验收。
- 重建与操作命令见说明；工具、原生blend、截图/参考图均在仓库外，不提交缓存/凭据。
- 当前入口：`docs/WEAPON-PISTOL-FPS-V1.md`、`docs/qa/weapon-pistol-fps-v1/README.md`。下一步逐指贴合、越顶放套遮挡/动作衔接精修，再做完整游戏与目标平台联测；不要宣称所有手部最终完成。枪身外层仍只有 pose pipeline 写入。
- Windows/4060、完整游戏、最终美术、二进制LFS仍未验收；重建UV浮点差异已披露。
- 不自行合并PR，保持Draft；不force-push、不合并其他agent功能分支。

- Revision 2：用户要求手枪右下、右虎口握持、AK比例/位置修正。编辑基线527daa5；已普通同步main5879a22，实际提交父b1e928c。手枪hip(+50,-35,-30)mm，手枪专属拇指/掌部数据；AK V4整体前60mm、无缩放。受影响六套件全过，新增构图878/0。当前QA入口 `docs/qa/weapon-pistol-fps-v1/revision2/README.md`；保持Draft，完整游戏/最终皮肤接触仍未验收。

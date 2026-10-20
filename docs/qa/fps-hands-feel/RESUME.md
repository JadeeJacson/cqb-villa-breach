# FPS hands / reload-feel · 最新恢复索引

分支 `feat/fps-hands-feel-20261020`，Draft PR https://github.com/JadeeJacson/cqb-villa-breach/pull/38 。**从CHECKPOINT-7.md开始；CHECKPOINT-6是已拒收完整包绕的历史候选，不要覆盖本轮拇指收敛和导轨尾端构图。**

## 当前冻结候选

- 用户边界：拇指只到护木上沿、不完全包住；上导轨靠玩家端出现在画面下沿；枪指向屏幕中心略下。
- 仅改grip_L三根拇指骨旋转。掌根profile、四掌骨、其它手指、右手/持匣shape、standoff、所有glTF/rest/骨长/缩放不改；新增严格hash/作者重建测试。解析两段reach+根节轴向补偿与子节反向补偿均为离线作者阶段，运行时不优化网格。
- 腰射原点(.045,-.15072,-.12)m、Rx=-.02rad。真实投影：导轨后端y=.9196，前端参考瞄点y=.5745，枪管方向远点y=.5130。FOV75及ADS原端点不变；底部HUD移至顶部，不遮导轨后端。
- 原H1/H2/H3十二门槛全通过，掌根/掌心/掌部穿入三个状态均通过，拇指上沿/不跨侧检查通过；Python22、构图/支持1755、换弹4172、时钟83、动作曲线14646均0失败。
- 本轮真实静态图和3.6秒108帧战术换弹短片已生成并随会话交付。短片0个IK/请求失败、库存总数73；默认平滑运动保留，无新动作曲线修改。

## 必须保留的警告

仍是待用户确认预览，不是自然握形/完整F1美术定稿。原其它手指局部相交/解剖限制、低模手套折面及袖口开口尚待单独精修；数值接触不等于整片皮肤贴合或自碰撞证明。曾发现“拇指没穿但受混合权重影响的wrist顶点穿3.53mm”，已拒收，不能只运行拇指审计；本轮整手/掌根与拇指必须一起检查。不要继续把拇指扭到完全跨侧包绕。

无音效、未接生产Player/真实库存，未做Windows/目标硬件/全量生产回归；不合并main。保留Draft。

报告以thumb-edge-开头。CHECKPOINT-6/heel-和更早preview-都是历史；最终作者输入输出为thumb-edge-authoring.json，边界为thumb-edge-boundary.json。相机/姿态截图和视频不作为二进制提交，仅会话附件与报告hash。

环境：逐文件恢复的最小第一人称工程，不是全量clone。Godot4.7.2.stable.official.ed1daf0bf，Linux Compatibility/Mesa llvmpipe/Xvfb；引擎/隔离project.godot/缓存不提交。先核对远端HEAD，只做范围内修改，不force-push，阶段及时提交。

# CP1 UI回归阻塞修复

在原主游戏的verify_ui中实测发现：主菜单Timer没有visible属性，Ui.audit递归在此处报SCRIPT ERROR。此前21/0断言不能代表通过，runner正确判红。

最小修复：仅CanvasItem检查visible；非视觉Node继续遍历其子树，既不读不存在的属性，也不漏审其可见文字后代。没有改界面样式、排版阈值或默认入口。

补充3项针对性测试：普通Node/Timer不截断审计、其下越界文字仍报错、隐藏CanvasItem子树仍忽略。首次新夹具使用8x8框，但Label自动撑开最小尺寸，因此未触发预计的撑破判据，24/2，记录保留；改为明确超出屏幕右边缘的夹具，不修改被测审计规则。

最终原run_regression门禁：compile72/0，ui24/0，均退出0、engine_errors0、warnings0。此前单独修复后原ui21/0也通过。见evidence/ui-audit-final-summary.json、ui-audit-final.log。

本次只修复长任务A4发现的实际运行审计错误，不代表整个人物/布娃娃计划完成。可单独revert此提交，不影响#55/#59。

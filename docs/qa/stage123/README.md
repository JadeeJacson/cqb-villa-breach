> 最新状态：完整授权/资产阻塞已解除。P12–P14最终实测与未结项见 `final/README.md`。下文为P11历史检查点，不代表当前资产状态。

# 前三阶段执行：P11 回合生命周期修复

基线c139f99，唯一PR56。已复现并修复：死亡慢动作回调永久残留会跨局重复结算/提前终止下一局，begin不清上局显式失败原因，_finish未封口导致重复结果/排名写入。

实际生产GameManager全文不改造地运行，EventBus也是当前生产全文。GameState/AudioManager/Scenarios/Enemy是明确隔离fixture；Enemy fixture存为.gd.fixture，只在临时工程复制为.gd，防止在完整工程污染全局Enemy类。不是完整main/生产AI/地图/UI验证。

Godot4.7.2官方：修复前14检查10失败，修复后和最终各14/0；exit1→0，全部0引擎错误。覆盖旧原因、新轮取消、胜负、重复信号、幂等finish、每结果一次rank及释放。每次完整日志和输入SHA256都保留，没有删除红样本或降低覆盖。

运行：`python tests/run_lifecycle/run_isolated.py --godot /path/to/4.7.2 --output /outside/source/fresh`。基线反证加`--manager /outside/baseline/scripts/core/game_manager.gd`。官方正常导入生成新增测试UID，生产原有UID未动。

本片是第一阶段中的一个真实流程缺陷修复，不等于前三阶段完成。历史伤害3红、逮捕超时和真实全游戏验证未销账；第二阶段真实死亡回放与第三阶段整栋路线/教程/靶场/流程仍待制作/验收。主入口和生产存档格式没改。回退只需正常revert该片。

完整资产恢复已启动官方GitHub CLI设备授权，等待用户在自己的浏览器确认；不把设备码/凭据提交到仓库，不重试既有workflow403。

# 第一轮收口 / 首个可恢复检查点

状态：接手与验收工具检查点，**不是视觉与模型候选版交付**。尚未修改模型、材质、灯光或正式入口。

## 远端基线

- 上游 PR22: `feat/villa-exterior-finish-stage1-20261016`，`a38634262cf55edafc46b1b5f7b36e5334a689b8`。
- 本轮分支：`feat/villa-round1-closeout-20261016`，base 为上述 PR22 分支。保持 Draft、不自动合并。
- 已逐项核实 PR19/20/21/22 都仍 open、Draft、未合并。
- 远端 `scenes/main.tscn` 存在并引用 `scripts/main.gd`；不把本地缺文件判成远端缺入口，不修改正式入口。

## 本次实际执行

1. 本地 Git 无认证不等于 GitHub 连接无权限。已改用连接返回的逐文件授权 URL 下载，不再要求用户上传 ZIP。下载 URL 短时有效，须即时使用；不把 URL/令牌写入仓库。
2. 当前恢复清单 `recovered-files-sha256.json` 记录 296 个已枚举文件全部下载成功，**并不是全仓库完整性证明**。其中客厅/服务翼/北卧室三份 manifest 的57个原始glTF指纹全部匹配。仍须补齐脚本、场景及其引用后，才能进行完整引擎/视觉验收。
3. 已下载并验证官方 Godot `4.7.2.stable.official.ed1daf0bf`，位于 `/data/engine/Godot_v4.7.2-stable_linux.x86_64`。工程目录 `/data/cqb-villa-breach`。本地为逐文件恢复目录，无完整Git历史；远端分支是代码依据。
4. 本轮外部规格 Python 基线首次4通过/2错误：缺 `garden.gltf`，不是产品缺陷；保留 `baseline-python.log`。恢复准确原资源后 **6/0**，见 `baseline-python-green.log`。未修改原测试、规格或断言。
5. 首次部分工程Godot导入保留 `import-partial-red.log`，存在 Enemy/Hostage/Buddy 等类型缺失；它是恢复过程错误，不是完整工程引擎通过证明。继续恢复依赖，不改生产代码去消除假缺失。
6. 新增 `tools/villa_m1/inspection_matrix.py` 与12个单元测试，**12/0**。该工具按真实 living→service→full→B1 append 合成规则和B1 anchor patch生成矩阵，不使用旧 `villa_blueprint.json` 代替实际平台。

## 矩阵：全部未检查，不代表完成

`inspection-matrix.csv` 是 UTF-8、17列、480条数据的工作记录：

- 37区域 × 站/蹲/贴近/反向 =148项；覆盖B1、两层及原有室外平台。
- 30门 × 两侧 × 四视角 =240项。
- 46原路线 × 双向 =92项。

全部初始 `not_checked`、复测 `not_run`。本轮尚未实际完成这些480项。不是家具/窗/灯具对象级清单已完整；实际巡检时应另加对象级问题索引与截图，尤其细部、楼梯与窗洞，不可用单张房间图批量签收。

填写字段：区域、对象/坐标、视角、状态、严重性、问题、修复提交、证据提交、场景、渲染后端、光照、截图/日志、复测。门行是视觉/动作检查记录，不等于0..100°扫掠测试已经运行；路线行不等于活跃AI任务已运行。

工具禁止覆盖已有CSV、删减/更改检查身份、无证据标通过；规格指纹改变时拒绝静默沿用旧表。`check` 在未检查项存在时返回1，见 `matrix-gate.log`，这是预期的**未验收**结果，不是产品测试失败。填完表也不等于所有验收门槛通过，仍需人工证据核查与计划中的其余门槛。

```bash
python3 -m unittest discover -s tests/villa_exterior -p 'test_*.py' -v
python3 -m unittest discover -s tests/villa_round1 -p 'test_*.py' -v
# seed只在首次创建新表时执行；已有表禁止覆盖
python3 tools/villa_m1/inspection_matrix.py seed
python3 tools/villa_m1/inspection_matrix.py check
```

## 下一步

继续从准确远端提交恢复剩余依赖（尤其AI全局类、dev场景、正式main及其脚本），保留每轮导入日志。资源完整性核实后再运行真实家具/路线/预览基线，开始全区域实际引擎巡检与轮内修复。未完成Forward+、站蹲贴近、任何新实战或Windows性能验收；历史507/0、92次通行不算本轮成绩。暂不改正式入口，不删内容、不降低断言。

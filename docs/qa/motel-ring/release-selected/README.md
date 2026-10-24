# 双环旅馆本轮证据

- `acceptance-summary.json`：本次结果与限制；选定610/0不代表全仓全绿。
- `final-v3/`：最终统一运行与原编译、基础、行动、UI完整日志。
- `diagnostics/`：综合验证失败、回退对照、招牌反例、音频退场与增援失败；保留失败证据。
- `source-sha256.json`：实际使用的恢复后源码输入逐文件指纹，包含原有依赖；不是独立全仓检出证明。
- `main-vs-base.diff` / `main_menu-vs-base.diff`：共享入口回退对照的精确差异。
- `visual-review.html`：11张真实Godot渲染画面，逐图说明见 `visual-review.json`。HTML需下载到本地浏览器打开，不是Github代码页内直接运行。两张Player/HUD取景冻结演员，其余预览相机；不是真人全流程或Windows性能测试。

仍有综合verify失败、真人完整四玩法/交火护送/队友协同、美术及Windows RTX4060性能未签收。PR保持Draft且不合并。

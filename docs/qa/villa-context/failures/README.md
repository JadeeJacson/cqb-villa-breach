# 本批失败记录（保留，不用最终通过覆盖）

- context-test-3.log：按节点名称识别合批细节失败，52 surfaces 超预算；改为显式 metadata 后通过。
- formal-test-1.log：真实 Player 可借旧栏杆翻出左边界，同时恢复环境缺少 FPS 依赖；边界失败并非夹具放宽。
- formal-test-2.log：断言20/0但存在引擎错误，不能算通过。
- formal-missing-optics.log.gz.b64：完整1,634,749字节错误日志的无损 gzip/base64；原文件SHA-256为 a6b0f5c350634509c735d0393a4512dca35a9994cc7c66805ad846a4f2d5c2ea。补齐仓库既有光学依赖后最终严格门禁无错误；未修改枪械生产代码来消音。

恢复完整日志：`base64 -d formal-missing-optics.log.gz.b64 | gzip -dc > formal-missing-optics.log`。

最终日志见 ../final，不含有意删减的引擎错误。此前软件渲染超时与最终 V-Sync 警告单列于 README。

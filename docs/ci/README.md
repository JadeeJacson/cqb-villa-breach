# 完整工程影响面 CI：未启用

当前GitHub MCP能增量提交普通代码，但尝试写入`.github/workflows/cqb-execution.yml`被403拒绝：`Resource not accessible by personal access token`。该次整批提交失败，未产生CI执行。仓库中只提交本目录的惰性示例，不以更换路径绕过workflow权限。

只有用户通过其批准的GitHub授权方式取得workflow写权限后，才可把示例安装为`.github/workflows/cqb-execution.yml`。不要把token贴到聊天，不要关闭仓库安全要求。也可提供本机可读取的完整已认证Git检出以继续引擎验证。

设计范围：仅唯一执行分支push或手动触发；contents:read，checkout不持久化凭据，取回LFS/submodules；官方4.7.2引擎SHA512校验；工具单测、启动隔离、真实命中框物理隔离、完整工程compile/mission_launch/ui/verify/ops/buddy影响面；失败保留日志14天且排除user存档；不发布、不部署、不创建第二PR、不重跑无关已验收全部基线。已知legacy红项可能让门禁失败，禁止continue-on-error冒绿。45分钟总预算，不取消前一运行。

本地仅完成YAML语法解析与相关46个工具单测。没有GitHub Actions运行结果，没有完整项目回归通过声明。示例不包含Windows导出步骤；Windows另见`docs/release/WINDOWS-PLAYTEST.md`，仍需完整工程、官方模板和目标机验收。

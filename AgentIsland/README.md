# 智能体岛 1.1

适用于 Apple 芯片 Mac 的本地菜单栏工具。本机通过 Swift 命令行工具构建，使用本机临时签名。双击 [智能体岛.app](outputs/智能体岛.app) 启动。保留在当前目录即可，移动应用不会改变本机记录路径。

## 使用

- 点击屏幕顶部胶囊或菜单栏柱状图按钮展开与收起。点图钉固定展开，右键菜单栏图标可以退出。设置页在切出应用时保持展开，切换设置页的服务前请先保存。
- 默认查看 Codex 详情。「全部」对比各智能体，点任意「新任务」进入输入页。切换智能体时请确认目标及项目目录，点发送或按 ⌘↩。每次提交都是单独任务，执行时可以停止。已发出的请求仍可能产生用量。
- 在「最近任务」打开原始输入与回答，点时钟查看和搜索全部历史。再次编辑只填入原始问题，仍需手动发送。
- 选择今天、近 7 天、30 天或 365 天。热力图独立显示滚动一年，可横向滚动，指向方格查看用量。上方为当前 Codex 账号的周额度，约每五分钟刷新。点击刷新按钮可立即更新额度和用量。
- 默认的「本机 + 工作台」会在启动时和约每分钟扫描 CODEX_HOME（默认 ~/.codex）下的 sessions 和 archived_sessions。切换 Codex 详情的用量来源或在设置中关闭本机统计即可只看工作台。筛选同时作用于总览、详情、任务页指标与今日胶囊。
- 本机统计按去重后的模型用量事件计数，一次任务可以触发多次模型调用。含子任务和归档，仅代表此 Mac 留有记录的会话，可能涉及不同时间登录的账号。本机统计不导入提示词或回复，不会向“最近任务”写入外部对话。工作台每次提交计一次，含失败、停止和执行中的任务。工作台运行 Codex 使用临时会话，不重复写入本机日志。
- 本机记录按 [OpenAI 标准 API 价格](https://developers.openai.com/api/docs/pricing/) 与 [GPT-6.2 Astra 价格](https://developers.openai.com/api/docs/models/gpt-6.2-astra) 折算美元，单价版本为 2026-12-26。包含缓存读取和长上下文，未计特殊服务层级、写缓存附加费或订阅优惠，金额仅作参考。工作台任务的单价在设置中配置。显示 ≥ 表示已知部分之和，— 表示缺少数据。缓存输入和推理输出包含在原始用量中，不重复相加。

## 接入与本机数据

- Codex 使用已登录的本机命令或 ChatGPT 随附的 CLI。以只读沙盒执行，不继承个人配置里的工具。周额度由本机 app-server 返回。其他服务没有接入账户周额度。
- Claude Code 要求本机 claude 命令已安装、登录且支持当前只读选项。Antigravity 要求 agy 命令已安装、登录且支持沙盒计划模式和流式 JSON。以上客户端会将问题和所需的项目上下文发送到各自服务，仅选择允许访问的项目目录。
- DeepSeek 在设置中填入 API Key，保存到系统钥匙串的 AgentIsland.DeepSeek 项。仅发送输入文字，默认模型 deepseek-flash。可在“钥匙串访问”中移除该项。
- 历史为本机明文文件，位于 ~/Library/Application Support/AgentIsland/history.json，包含提问、回复、目录和用量。退出后可自行备份或移除。应用不上传本地历史用于统计。
- 图标素材取自本机 ChatGPT 所附 Codex SVG、[Claude](https://claude.com/icon.svg)、[Antigravity](https://antigravity.google/favicon.svg) 和 [DeepSeek](https://api-docs.deepseek.com/img/favicon.svg)，仅用于标识相应服务。

## 构建和验证

在此目录执行以下命令。构建前请退出旧版。自动测试使用本地样例，最后两条分别用于可选的本机用量核对和已登录账户周额度查询。

```sh
./layout-test.sh
./test.sh
./check-app.sh
./build.sh
.build/meter-tests --live
.build/check --quota
```

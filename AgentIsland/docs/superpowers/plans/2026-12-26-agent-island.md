# Agent Island Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 实现可启动的 macOS 桌面用量工作台。

**Architecture:** AppKit 管理屏幕顶部面板和菜单。SwiftUI 共享任务状态，Swift 核心层负责本机存储、调用、统计和配额。

**Tech Stack:** Swift, macOS 14+, AppKit, SwiftUI, Foundation, Security.

**Spec:** ../specs/2026-12-26-agent-island.md

## Global Constraints
三张已确认稿、单智能体发送、真实用量、只读默认值。应用独立放在 AgentIsland。无外部软件包。项目位于 MyProjects 仓库的 AgentIsland 子目录。

## Review Focus
- 日期边界包含今天，不把未来数据计入。
- 缺单价、缺用量不当零元。
- 中断任务必须可恢复且不可自动重发。
- 缺命令或未配置的接口不发出任务。
- 小屏幕和刘海屏不能遮挡按钮。

### Task 1 · 数据
- [x] 在 AgentIsland/Tests.swift 断言 Summary 的周期、计费与缺失值，检查历史恢复。先执行 ./test.sh 验证失败。
- [x] 在 Core.swift 实现 Record、Summary、Provider 和本机读写，复测。
### Task 2 · 调用
- [x] 增加 CLI 输出、接口用量、额度和错误处理的失败用例。
- [x] 在 Services.swift 实现 Runner、凭据读取和配额刷新，使用本地测试响应复测。
### Task 3 · 窗口与交付
- [x] 测试屏幕适配、打包和页面显示，先检查构建失败。
- [x] 在 App.swift 和 Views.swift 接入状态、视图、窗口、设置、历史。build.sh 打包并签名。
- [x] 执行 ./test.sh 和 ./build.sh，验证面板切换、数据空状态、任务和收起，交付应用与 README.md。

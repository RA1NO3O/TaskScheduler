# 任务计划（Task Scheduler）

macOS 计划任务管理器：界面为 **SwiftUI**，遵循 Apple HIG；调度后端为当前用户的 **launchd LaunchAgents**。

功能对标 Windows「任务计划程序」的常用能力（创建 / 编辑 / 启用禁用 / 立即运行 / 历史），不模仿 Windows 外观。

English README: [README.md](README.md).

## 要求

- macOS 14+
- Xcode 16+（或更新）

## 功能

- **触发器**：一次、每天、每周、每月、固定间隔、登录时
- **操作**：运行程序/脚本（参数、工作目录、环境变量）
- **条件**：接通电源、网络可用（包装 runner 检查）
- **设置**：按需运行、失败重试（`KeepAlive`）、超时
- **历史**：退出码、跳过原因、stdout/stderr 路径
- **国际化**：英语 + 简体中文（`Localizable.xcstrings`）

仅管理 Label 前缀为 `dev.ra1no3o.taskscheduler.` 的用户级 Agent。

## 构建与运行

```bash
open TaskScheduler.xcodeproj
# 或
xcodebuild -scheme TaskScheduler -configuration Debug build
```

**App Sandbox 已关闭**，以便写入 `~/Library/LaunchAgents` 并调用 `launchctl`。

## 数据位置

| 内容 | 路径 |
|------|------|
| 任务索引 | `~/Library/Application Support/TaskScheduler/tasks.json` |
| LaunchAgent | `~/Library/LaunchAgents/dev.ra1no3o.taskscheduler.<uuid>.plist` |
| Runner / 日志 / 历史 | `~/Library/Application Support/TaskScheduler/` |

## 文档

- [架构说明](docs/ARCHITECTURE.md)
- [贡献指南](CONTRIBUTING.md)
- [安全说明](SECURITY.md)
- [许可证](LICENSE)（MIT）

## 限制（v1）

- 仅用户级 LaunchAgent，不含系统 Daemon
- 无 Windows 事件订阅式触发
- 失败重试依赖 launchd `KeepAlive`；「最多重试」字段为后续加强预留

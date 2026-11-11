# Task Scheduler（任务计划）

macOS 上的计划任务管理器：SwiftUI 界面遵循 Human Interface Guidelines，调度后端使用当前用户的 **launchd LaunchAgents**。

功能对标 Windows「任务计划程序」的常用能力（创建 / 编辑 / 启用禁用 / 立即运行 / 历史），不模仿 Windows 外观。

## 要求

- macOS 14+
- Xcode 16+（或更新）

## 功能

- **触发器**：一次、每天、每周、每月、固定间隔、登录时
- **操作**：运行程序/脚本（参数、工作目录、环境变量）
- **条件**：接通电源、网络可用（由包装 runner 检查）
- **设置**：按需运行、失败重试（`KeepAlive`）、超时
- **历史**：退出码、跳过原因、stdout/stderr 路径

本应用只管理 Label 前缀为 `com.ra1n.taskscheduler.` 的用户级 Agent，不会改动系统或其他软件的 LaunchAgent。

## 打开与构建

```bash
cd TaskScheduler
open TaskScheduler.xcodeproj
```

或命令行：

```bash
xcodebuild -scheme TaskScheduler -configuration Debug build
```

运行生成的 `TaskScheduler.app`。**App Sandbox 已关闭**，以便写入 `~/Library/LaunchAgents` 并调用 `launchctl`。

## 数据位置

| 内容 | 路径 |
|------|------|
| 任务索引 | `~/Library/Application Support/TaskScheduler/tasks.json` |
| LaunchAgent | `~/Library/LaunchAgents/com.ra1n.taskscheduler.<uuid>.plist` |
| Runner / 日志 / 历史 | `~/Library/Application Support/TaskScheduler/` |

## 开源

MIT License，见 [LICENSE](LICENSE)。

欢迎 Fork / Issue / PR。上传到 GitHub 示例：

```bash
cd /path/to/TaskScheduler
git init
git add .
git commit -m "Initial release: macOS Task Scheduler with launchd"
gh repo create TaskScheduler --public --source=. --remote=origin --push
```

## 限制（v1）

- 仅用户级 LaunchAgent，不含系统 Daemon
- 无 Windows 事件订阅式触发
- 失败重试依赖 launchd `KeepAlive`，次数为软限制（见设置中的「最多重试」字段，供后续加强）

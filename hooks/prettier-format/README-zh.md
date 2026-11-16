---
name: 'Prettier Format'
description: 'Automatically formats changed files with Prettier after each agent turn'
tags: ['formatting', 'prettier', 'code-style']
---

本文档亦提供[英文版](./README.md)。

# Prettier 格式化 Hook

在 agent 每轮对话结束时，用 Prettier 格式化本轮改动的文件，让工作区在回合结束前保持统一风格。

## 概述

该 hook 注册在 `agentStop` 事件上，因此每轮执行一次，而不是只在会话结束时执行：

1. 收集改动文件：相对 `HEAD` 的已跟踪修改，加上未跟踪且未被忽略的新文件。
2. 对该集合执行 `prettier --write --ignore-unknown`。
3. 沿用项目已有的 `.prettierrc` / `.prettierignore`。

以下情况静默退出：没有改动、不是 git 仓库、找不到 Prettier。

## 特性

- **每轮格式化**：每轮对话结束即执行，不局限于会话结束。
- **覆盖未跟踪文件**：新建文件同样会被格式化，这是单纯 `git diff HEAD` 做不到的。
- **不触网**：优先使用 `node_modules/.bin/prettier`，永不安装依赖。
- **不阻塞 agent**：诊断信息写入 stderr，stdout 始终输出 `{}`。

## 安装

1. 将本目录复制到仓库的 `.github/hooks/prettier-format/`。
2. 在顶层配置文件（如 `.github/hooks/format.json`）中注册该 hook，见下节。
3. 确保脚本可执行：

   ```bash
   chmod +x .github/hooks/prettier-format/format.sh
   ```

## 配置

配置位于 `.github/hooks/format.json`，`agentStop` 在每轮 agent 结束时触发：

```json
{
  "version": 1,
  "hooks": {
    "agentStop": [
      {
        "type": "command",
        "bash": ".github/hooks/prettier-format/format.sh",
        "timeoutSec": 60
      }
    ]
  }
}
```

配置必须放在 `.github/hooks/` 的**顶层**。Copilot harness 只读取 `.github/hooks/*.json`（仅直接子文件），放在子目录里的 `hooks.json` 不会被发现；已废弃的 Local harness 会递归扫描子目录，这正是旧配置依赖它的原因。

事件选择：每轮动作用 `agentStop`，会话收尾才用 `sessionEnd`。

## 依赖

- **Prettier**：项目内安装（`npm install --save-dev prettier`）、全局安装，或可通过 `npx --no-install` 找到。
- **Git**：脚本必须在 git 工作区内运行。

## 自定义

可以修改 `format.sh`：

- 换成其他格式化器（如 `eslint --fix`）。
- 调整收集的文件集合。
- 格式化失败需要阻断本轮时，返回决策对象而不是 `{}`。

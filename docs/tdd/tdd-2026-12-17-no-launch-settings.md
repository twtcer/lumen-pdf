---
version: unreleased
date: 2026-12-17
prd: prd/prd-2026-12-17-no-launch-settings.md
predecessor:
  - tdd/tdd-2026-03-26.md
  - tdd/tdd-2026-03-27.md
---

# 启动时不自动弹出设置

## 边界

| 模块 | 职责 |
| --- | --- |
| `LumenPDF/Views/ContentView.swift` | 只在 `--uitesting-show-settings` 时把 `showSetupSheet` 置为 `true`；不再读取 `llm_base_url`、`llm_model` 或 API Key 决定是否弹出 |
| `LumenPDF/Views/SettingsView.swift` | 不变，仍可作为 Sheet 或独立设置窗口显示 |
| `LumenPDF/App/LumenPDFApp.swift` | 不变，「设置」窗口仍由工具栏和 ⌘, 打开 |

`ContentView` 不再持有 `llm_base_url`、`llm_model` 的 `@AppStorage`。启动检查逻辑移除后，旧 TDD 中「未配置时弹出、稍后设置后下次仍提示」的规则不再生效。

## 测试

Swift 单元测试不覆盖 SwiftUI `onAppear` 与 Sheet 交互。验证通过构建应用后启动观察：

- 清空偏好与 API Key 后启动：不出现设置弹层。
- 已配置后启动：不出现设置弹层。
- 工具栏按钮与 ⌘,：设置窗口正常打开。

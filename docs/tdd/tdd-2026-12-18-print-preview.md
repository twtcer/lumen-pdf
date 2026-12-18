---
version: unreleased
date: 2026-12-18
prd: prd/prd-2026-12-18-print-preview.md
---

# 打印预览

## 边界

| 模块 | 职责 |
| --- | --- |
| `LumenPDF/App/LumenPDFApp.swift` | `CommandGroup(replacing: .printItem)` 增加「打印预览…」⌘P；无选中文档时禁用，设置窗口为 key window 时不触发 |
| `LumenPDF/Reader/ReaderEventBus.swift` | 新增 `.presentPrintPreview` 与 `.flushAnnotations` 通知 |
| `LumenPDF/Reader/PDFKitView.swift` | 监听 `.flushAnnotations`，立即写入自由标注，保证打开预览前存储最新；标注恢复改走共享 `ReaderAnnotationRestorer` |
| `LumenPDF/Reader/ReaderAnnotationRestorer.swift` | 单一实现：剥离旧版本写入的托管标注，再从数据库和 `FreeMarkupStore` 重建词汇高亮、笔记下划线、自由标注；阅读器和打印预览共用 |
| `LumenPDF/Views/ContentView.swift` | 接收预览事件，关闭现有浮层并弹出打印预览 Sheet；记录待执行打印，在 Sheet 的 `onDismiss` 中调用打印服务 |
| `LumenPDF/Views/PrintPreviewModel.swift` | 加载文档、应用标注、管理范围、选中页、缩略图缓存、大图渲染与 `PDFDocument` 子集 |
| `LumenPDF/Views/PrintPreviewView.swift` | Sheet 界面：标题、范围选择、缩略图侧栏、大图、翻页与打印 / 取消 |
| `LumenPDF/Services/PDFPrintService.swift` | 用 `PDFDocument.printOperation` 与 `NSPrintInfo` 打开系统打印面板 |

## 状态与资源

- `PrintPreviewModel` 持有一次预览专用的 `PDFDocument`；文档加载在主线程任务中先 `Task.yield()`，加载失败、空文档或 `allowsPrinting == false` 时给出错误文案并禁用打印。
- `currentPageIndex` 在打开时冻结；范围「当前页」只取该页，通过新建 `PDFDocument` 插入该页得到单页打印文档。范围「全部页面」直接打印含标注的预览文档。
- 缩略图按需加载并缓存到字典，最多保留 160 张，超出后按加载顺序淘汰。当前页大图每次只保留一张，翻页或切换范围时取消上一渲染任务。
- 打印文档由 ContentView 暂存到 `pendingPrintRequest`；Sheet 退出后 `onDismiss` 才调用 `PDFPrintService.run`，避免系统打印面板与 Sheet 同时展示。

## 测试

- 用 SDK 26.5 和本地依赖模块对 `LumenPDF/App`、`Views`、`Reader`、`Services` 执行 `swiftc -typecheck`。
- 手工运行验证清单：打开预览、缩略图翻页、范围切换、当前页/全部页打印文档页数、含标注预览、取消与系统打印面板退出。
- 现有 Swift 单元测试不覆盖 SwiftUI Sheet 与 `NSPrintOperation` 交互；本机没有 Xcode，无法执行 `xcodebuild`。

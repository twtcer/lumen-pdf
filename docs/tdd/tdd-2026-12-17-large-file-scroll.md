---
version: unreleased
date: 2026-12-17
prd: prd/prd-2026-12-17-large-file-scroll.md
predecessor:
  - tdd/tdd-2026-08-26-annotation-undo-history.md
---

# 大文件阅读滚动性能

## 边界

| 模块 | 职责 |
| --- | --- |
| `LumenPDF/Reader/PDFKitView.swift` | 滚动帧只更新当前可见几何；缓存与页面文本相关的计算结果，换文档/缩放时失效；限制大纲位置发布频率 |
| `LumenPDF/Reader/NoteAnchorCatalog.swift` | 保持分组与跨页规则不变 |
| `LumenPDF/App/AppState.swift` | 大纲位置只在大纲真正变化时发布 |

`PDFKitView.Coordinator` 新增缓存：

- `cachedAnchorSource`/`cachedAnchorEntries`：按 `parent.noteAnchorRequests` 缓存已解析的笔记入口几何；滚动时不重复 `AnnotationBoundsCodec.parse`。
- `cachedPageTextRects`：缓存每页文本行在页坐标下的矩形；滚动时只转换到当前空间，`PDFViewScaleChanged` 和换文档时清空。
- 跨页笔记的可见页解析复用已解码 markups，`publishNoteAnchors` 只对当前可见页做坐标转换。
- `lastOutlinePublishAt`：当页不变时，大纲位置最多每 120ms 发布一次。

## 测试

- `swiftc -typecheck` 覆盖修改后的 Swift 源码。
- 本机无法运行 `xcodebuild`（仅有 Command Line Tools），使用 SDK 26.5 手工编译验证；大 PDF 连续滚动为人工验证项。

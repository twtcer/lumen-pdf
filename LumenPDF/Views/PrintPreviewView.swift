import AppKit
import PDFKit
import SwiftUI

struct PrintPreviewView: View {
    let document: PdfDocument
    let initialPageIndex: Int
    let onPrint: (PDFDocument) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: PrintPreviewModel

    init(
        document: PdfDocument,
        initialPageIndex: Int,
        onPrint: @escaping (PDFDocument) -> Void
    ) {
        self.document = document
        self.initialPageIndex = initialPageIndex
        self.onPrint = onPrint
        _model = StateObject(wrappedValue: PrintPreviewModel(
            filePath: document.filePath,
            displayName: document.fileName,
            initialPageIndex: initialPageIndex
        ))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
            Divider()
            footer
        }
        .frame(minWidth: 860, idealWidth: 980, minHeight: 600, idealHeight: 680)
        .background(Color(nsColor: .windowBackgroundColor))
        .accessibilityIdentifier("printPreview.sheet")
        .task { await model.prepare() }
        .onDisappear { model.cancelPreviewTask() }
    }

    private var header: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("打印预览")
                    .font(.headline)
                Text(document.fileName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 16)

            if model.isReady, model.pageCount > 1 {
                Picker("打印范围", selection: scopeBinding) {
                    Text("全部页面（\(model.pageCount) 页）")
                        .tag(PrintPreviewScope.all)
                    Text("当前页（第 \(model.currentPageNumber) 页）")
                        .tag(PrintPreviewScope.currentPage)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 300)
                .accessibilityIdentifier("printPreview.scope")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private var content: some View {
        if model.isLoading {
            VStack(spacing: 12) {
                ProgressView()
                Text("正在准备打印预览…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let message = model.errorMessage {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 30))
                    .foregroundStyle(.secondary)
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            HStack(spacing: 0) {
                thumbnailSidebar
                Divider()
                previewPane
            }
        }
    }

    private var thumbnailSidebar: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(model.printablePageIndices, id: \.self) { pageIndex in
                        PrintPageThumbnailRow(
                            model: model,
                            pageIndex: pageIndex,
                            isSelected: model.selectedPageIndex == pageIndex
                        )
                        .id(pageIndex)
                    }
                }
                .padding(.vertical, 16)
                .padding(.horizontal, 12)
            }
            .frame(width: 148)
            .background(Color(nsColor: .controlBackgroundColor))
            .onAppear {
                scroll(proxy, to: model.selectedPageIndex)
            }
            .onChange(of: model.selectedPageIndex) { _, pageIndex in
                withAnimation(.easeInOut(duration: 0.15)) {
                    proxy.scrollTo(pageIndex, anchor: .center)
                }
            }
            .onChange(of: model.scope) { _, _ in
                scroll(proxy, to: model.selectedPageIndex)
            }
        }
    }

    private var previewPane: some View {
        ZStack {
            Color(nsColor: .underPageBackgroundColor)
            if let image = model.previewImage,
               model.previewImagePageIndex == model.selectedPageIndex
            {
                GeometryReader { proxy in
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(
                            maxWidth: max(proxy.size.width - 64, 1),
                            maxHeight: max(proxy.size.height - 64, 1)
                        )
                        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .accessibilityIdentifier("printPreview.page")
            } else {
                VStack(spacing: 10) {
                    ProgressView()
                    Text("正在生成预览…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if model.isReady {
                Button {
                    model.goToPreviousPage()
                } label: {
                    Image(systemName: "chevron.left")
                }
                .disabled(!model.canGoPrevious)
                .help("上一页")
                .accessibilityIdentifier("printPreview.previous")

                Text(pageStatusText)
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                Button {
                    model.goToNextPage()
                } label: {
                    Image(systemName: "chevron.right")
                }
                .disabled(!model.canGoNext)
                .help("下一页")
                .accessibilityIdentifier("printPreview.next")
            }

            Spacer()

            Button("取消") {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("printPreview.cancel")

            Button("打印…") {
                printSelectedPages()
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!model.isReady)
            .accessibilityIdentifier("printPreview.print")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private var scopeBinding: Binding<PrintPreviewScope> {
        Binding(
            get: { model.scope },
            set: { model.setScope($0) }
        )
    }

    private var pageStatusText: String {
        switch model.scope {
        case .all:
            return "第 \(model.selectedPageIndex + 1) / \(model.pageCount) 页"
        case .currentPage:
            return "第 \(model.selectedPageIndex + 1) 页"
        }
    }

    private func printSelectedPages() {
        guard let printDocument = model.makePrintDocument() else { return }
        onPrint(printDocument)
    }

    private func scroll(_ proxy: ScrollViewProxy, to pageIndex: Int) {
        DispatchQueue.main.async {
            proxy.scrollTo(pageIndex, anchor: .center)
        }
    }
}

private struct PrintPageThumbnailRow: View {
    @ObservedObject var model: PrintPreviewModel
    let pageIndex: Int
    let isSelected: Bool

    var body: some View {
        Button {
            model.selectPage(pageIndex)
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(nsColor: .windowBackgroundColor))
                    if let image = model.thumbnail(for: pageIndex) {
                        Image(nsImage: image)
                            .resizable()
                            .interpolation(.medium)
                            .aspectRatio(contentMode: .fit)
                    } else {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
                .frame(width: 96, height: 124)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay {
                    RoundedRectangle(cornerRadius: 3)
                        .strokeBorder(
                            isSelected ? Color.accentColor : Color.secondary.opacity(0.2),
                            lineWidth: isSelected ? 2 : 1
                        )
                }

                Text("\(pageIndex + 1)")
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("第 \(pageIndex + 1) 页")
        .task(id: pageIndex) {
            await model.loadThumbnail(pageIndex: pageIndex)
        }
    }
}

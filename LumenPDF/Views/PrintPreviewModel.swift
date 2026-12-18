import AppKit
import Combine
import PDFKit

enum PrintPreviewScope: Hashable {
    case all
    case currentPage
}

@MainActor
final class PrintPreviewModel: ObservableObject {
    let filePath: String
    let displayName: String
    let initialPageIndex: Int

    @Published private(set) var isLoading = true
    @Published private(set) var errorMessage: String?
    @Published private(set) var pageCount = 0
    @Published private(set) var currentPageIndex = 0
    @Published private(set) var selectedPageIndex = 0
    @Published private(set) var scope: PrintPreviewScope = .all
    @Published private(set) var thumbnails: [Int: NSImage] = [:]
    @Published private(set) var previewImage: NSImage?
    @Published private(set) var previewImagePageIndex: Int?

    private var document: PDFDocument?
    private var allPageIndices: [Int] = []
    private var didPrepare = false
    private var previewTask: Task<Void, Never>?
    private var thumbnailLoadsInFlight: Set<Int> = []
    private var thumbnailOrder: [Int] = []

    private static let thumbnailFitting = CGSize(width: 100, height: 128)
    private static let thumbnailScale: CGFloat = 2
    private static let maximumThumbnailCount = 160
    private static let previewFitting = CGSize(width: 760, height: 980)
    private static let previewScale: CGFloat = 2

    init(filePath: String, displayName: String, initialPageIndex: Int) {
        self.filePath = filePath
        self.displayName = displayName
        self.initialPageIndex = initialPageIndex
    }

    var isReady: Bool {
        document != nil && !isLoading && errorMessage == nil && pageCount > 0
    }

    var currentPageNumber: Int { currentPageIndex + 1 }

    var printablePageIndices: [Int] {
        switch scope {
        case .all:
            return allPageIndices
        case .currentPage:
            return pageCount > 0 ? [currentPageIndex] : []
        }
    }

    var canGoPrevious: Bool {
        guard let position = printablePosition else { return false }
        return position > 0
    }

    var canGoNext: Bool {
        guard let position = printablePosition else { return false }
        return position < printablePageIndices.count - 1
    }

    private var printablePosition: Int? {
        printablePageIndices.firstIndex(of: selectedPageIndex)
    }

    func prepare() async {
        guard !didPrepare else { return }
        didPrepare = true
        isLoading = true
        errorMessage = nil
        await Task.yield()

        guard let loaded = PDFKitView.loadDocument(filePath: filePath) else {
            isLoading = false
            errorMessage = "无法打开 PDF 文件"
            return
        }
        guard loaded.pageCount > 0 else {
            isLoading = false
            errorMessage = "此 PDF 没有可打印的页面"
            return
        }
        guard loaded.allowsPrinting else {
            isLoading = false
            errorMessage = "此 PDF 不允许打印"
            return
        }

        ReaderAnnotationRestorer.apply(to: loaded, filePath: filePath)
        document = loaded
        pageCount = loaded.pageCount
        allPageIndices = Array(0..<loaded.pageCount)
        currentPageIndex = min(max(initialPageIndex, 0), loaded.pageCount - 1)
        selectedPageIndex = currentPageIndex
        isLoading = false
        schedulePreviewRender()
    }

    func setScope(_ newScope: PrintPreviewScope) {
        guard newScope != scope else { return }
        scope = newScope
        if newScope == .currentPage, selectedPageIndex != currentPageIndex {
            selectedPageIndex = currentPageIndex
            schedulePreviewRender()
        }
    }

    func selectPage(_ pageIndex: Int) {
        guard printablePageIndices.contains(pageIndex), pageIndex != selectedPageIndex else { return }
        selectedPageIndex = pageIndex
        schedulePreviewRender()
    }

    func goToPreviousPage() {
        guard let position = printablePosition, position > 0 else { return }
        selectPage(printablePageIndices[position - 1])
    }

    func goToNextPage() {
        guard let position = printablePosition,
              position < printablePageIndices.count - 1
        else { return }
        selectPage(printablePageIndices[position + 1])
    }

    func thumbnail(for pageIndex: Int) -> NSImage? {
        thumbnails[pageIndex]
    }

    func loadThumbnail(pageIndex: Int) async {
        guard thumbnails[pageIndex] == nil,
              !thumbnailLoadsInFlight.contains(pageIndex),
              let document,
              let page = document.page(at: pageIndex)
        else { return }

        thumbnailLoadsInFlight.insert(pageIndex)
        defer { thumbnailLoadsInFlight.remove(pageIndex) }

        await Task.yield()
        guard !Task.isCancelled else { return }

        let pageSize = page.bounds(for: .mediaBox).size
        let pixelSize = PDFCoverThumbnailGeometry.pixelSize(
            pageSize: pageSize,
            fitting: Self.thumbnailFitting,
            scale: Self.thumbnailScale
        )
        let image = page.thumbnail(of: pixelSize, for: .mediaBox)
        guard !Task.isCancelled else { return }
        storeThumbnail(image, for: pageIndex)
    }

    func makePrintDocument() -> PDFDocument? {
        guard let document else {
            errorMessage = "打印文档尚未准备好"
            return nil
        }
        switch scope {
        case .all:
            return document
        case .currentPage:
            guard let page = document.page(at: currentPageIndex) else {
                errorMessage = "无法读取当前页"
                return nil
            }
            let subset = PDFDocument()
            subset.insert(page, at: 0)
            guard subset.pageCount == 1 else {
                errorMessage = "无法为当前页创建打印任务"
                return nil
            }
            return subset
        }
    }

    func cancelPreviewTask() {
        previewTask?.cancel()
        previewTask = nil
    }

    private func schedulePreviewRender() {
        previewTask?.cancel()
        previewImage = nil
        previewImagePageIndex = nil

        guard let document, let page = document.page(at: selectedPageIndex) else { return }
        let pageIndex = selectedPageIndex

        previewTask = Task { [weak self] in
            await Task.yield()
            guard let self, !Task.isCancelled else { return }
            let pageSize = page.bounds(for: .mediaBox).size
            let pixelSize = PDFCoverThumbnailGeometry.pixelSize(
                pageSize: pageSize,
                fitting: Self.previewFitting,
                scale: Self.previewScale
            )
            let image = page.thumbnail(of: pixelSize, for: .mediaBox)
            guard !Task.isCancelled, self.selectedPageIndex == pageIndex else { return }
            self.previewImage = image
            self.previewImagePageIndex = pageIndex
        }
    }

    private func storeThumbnail(_ image: NSImage, for pageIndex: Int) {
        thumbnails[pageIndex] = image
        thumbnailOrder.removeAll { $0 == pageIndex }
        thumbnailOrder.append(pageIndex)
        while thumbnailOrder.count > Self.maximumThumbnailCount {
            let evicted = thumbnailOrder.removeFirst()
            thumbnails.removeValue(forKey: evicted)
        }
    }
}

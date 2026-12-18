import AppKit
import PDFKit

@MainActor
enum PDFPrintService {
    /// Shows the system print panel for a prepared PDF document.
    static func run(document: PDFDocument, jobTitle: String) {
        let printInfo = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo.shared
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .fit
        printInfo.isHorizontallyCentered = true
        printInfo.isVerticallyCentered = true

        guard let operation = document.printOperation(
            for: printInfo,
            scalingMode: .pageScaleToFit,
            autoRotate: true
        ) else {
            presentFailureAlert()
            return
        }
        operation.jobTitle = jobTitle
        operation.showsPrintPanel = true
        operation.showsProgressPanel = true
        operation.run()
    }

    private static func presentFailureAlert() {
        let alert = NSAlert()
        alert.messageText = "无法打印"
        alert.informativeText = "未能为所选页面创建打印任务。"
        alert.alertStyle = .warning
        alert.runModal()
    }
}

import Foundation
import PDFKit

/// Applies the app-owned reader annotations to a PDF document.
///
/// The document itself never stores these annotations; they are rebuilt from
/// the database and `FreeMarkupStore` when the reader loads or before printing.
enum ReaderAnnotationRestorer {
    static func apply(
        to document: PDFDocument,
        filePath: String,
        freeItems: [FreeMarkupStore.Item]? = nil
    ) {
        stripManagedAnnotations(from: document)

        let entries = (try? ReaderPersistence.shared.listVocabulary()) ?? []
        for entry in entries where entry.pdfPath == filePath {
            guard let page = document.page(at: Int(entry.pageIndex)) else { continue }
            restoreVocabHighlight(
                entryId: entry.id,
                boundsStr: entry.selectionBounds,
                on: page
            )
        }

        let notes = (try? ReaderPersistence.shared.listNotesByPdf(pdfPath: filePath)) ?? []
        for note in notes {
            let markups = PDFPageMarkupCodec.decode(
                note.pageMarkups,
                fallbackPage: Int(note.pageIndex),
                fallbackBoundsStr: note.boundsStr,
                fallbackText: note.content
            )
            for markup in markups {
                guard let page = document.page(at: markup.pageIndex) else { continue }
                restoreNoteUnderline(noteId: note.id, boundsStr: markup.boundsStr, on: page)
            }
        }

        let items = freeItems ?? FreeMarkupStore.load(filePath)
        for item in items {
            guard let page = document.page(at: item.page) else { continue }
            restoreFreeMarkup(item, on: page)
        }
    }

    /// Drops annotations physically baked into the PDF by older app versions.
    static func stripManagedAnnotations(from document: PDFDocument) {
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            let managed = page.annotations.filter { annotation in
                let tag = annotation.userName ?? ""
                let contents = annotation.contents ?? ""
                return tag == "__fh" || tag == "__fu"
                    || contents.hasPrefix("free:")
                    || contents.hasPrefix("vocab:")
                    || contents.hasPrefix("note:")
            }
            managed.forEach { page.removeAnnotation($0) }
        }
    }

    private static func restoreVocabHighlight(
        entryId: String,
        boundsStr: String,
        on page: PDFPage
    ) {
        let marker = "vocab:\(entryId)"
        let exists = page.annotations.contains { annotation in
            PDFHighlightAnnotationFactory.matchesSubtype(annotation, .highlight)
                && (annotation.userName == entryId || annotation.contents == marker)
        }
        guard !exists else { return }
        let lineRects = AnnotationBoundsCodec.parse(boundsStr)
        guard let annotation = PDFHighlightAnnotationFactory.makeHighlight(
            lineRects: lineRects,
            color: PDFHighlightAnnotationFactory.nativeHighlightColor,
            userName: entryId,
            contents: marker
        ) else { return }
        page.addAnnotation(annotation)
    }

    private static func restoreNoteUnderline(
        noteId: String,
        boundsStr: String,
        on page: PDFPage
    ) {
        for rect in AnnotationBoundsCodec.parse(boundsStr) {
            page.addAnnotation(
                PDFMarkupAppearance.makeUnderline(
                    bounds: rect,
                    userName: noteId,
                    contents: "note:\(noteId)"
                )
            )
        }
    }

    private static func restoreFreeMarkup(_ item: FreeMarkupStore.Item, on page: PDFPage) {
        let lineRects = AnnotationBoundsCodec.parse(item.boundsStr)
        guard !lineRects.isEmpty else { return }
        if item.type == "underline" {
            if let annotation = PDFHighlightAnnotationFactory.makeUnderline(
                lineRects: lineRects,
                userName: "__fu",
                contents: "free:underline"
            ) {
                page.addAnnotation(annotation)
            }
        } else if let annotation = PDFHighlightAnnotationFactory.makeHighlight(
            lineRects: lineRects,
            color: PDFHighlightAnnotationFactory.nativeHighlightColor,
            userName: "__fh",
            contents: "free:highlight"
        ) {
            page.addAnnotation(annotation)
        }
    }
}

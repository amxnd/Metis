import PDFKit
import PencilKit
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

private enum DocumentSourceKind: Equatable {
    case pdf
    case images
}

private enum ImageExportFormat: String, CaseIterable, Identifiable {
    case jpeg = "JPEG"
    case png = "PNG"

    var id: String { rawValue }
    var fileExtension: String { self == .jpeg ? "jpg" : "png" }
}

private struct MarkupPresentation: Identifiable {
    let id = UUID()
    let pages: [UIImage]
    let sourceName: String
    let outputAsPDF: Bool
}

struct DocumentToolsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var sourceKind: DocumentSourceKind?
    @State private var sourceName = ""
    @State private var pdfData: Data?
    @State private var images: [UIImage] = []
    @State private var imageFormat: ImageExportFormat = .jpeg
    @State private var showingFileImporter = false
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var markupPresentation: MarkupPresentation?
    @State private var pendingMarkupExport: [URL]?
    @State private var exportedFiles: [URL] = []
    @State private var showingShareSheet = false
    @State private var errorMessage = ""
    @State private var showingError = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                introCard
                sourceCard
                if let sourceKind {
                    conversionCard(for: sourceKind)
                    Button(action: openMarkup) {
                        Label("Mark up this file", systemImage: "pencil.tip.crop.circle")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(maxWidth: .infinity).padding(.vertical, 13)
                    }
                    .buttonStyle(.bordered)
                    .tint(MetisStyle.blue)
                }
                if !exportedFiles.isEmpty {
                    exportedFilesCard
                }
                Text("Files are processed on this device. Exports are saved in Metis Exports; use Share to save a copy to Files or another app.")
                    .font(.system(size: 11)).foregroundStyle(MetisStyle.muted)
            }
            .padding(18)
        }
        .background(MetisStyle.canvas.ignoresSafeArea())
        .navigationTitle("PDF & image tools")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        }
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: [.pdf, .image],
            allowsMultipleSelection: true,
            onCompletion: handleFileImport
        )
        .onChange(of: selectedPhoto) { _, item in
            guard let item else { return }
            Task { @MainActor in
                do {
                    guard let data = try await item.loadTransferable(type: Data.self),
                          let image = UIImage(data: data) else {
                        showError("Metis couldn’t open that photo. Try choosing a JPEG or PNG image.")
                        return
                    }
                    setImages([image], name: "Photo")
                    selectedPhoto = nil
                } catch {
                    showError(error.localizedDescription)
                }
            }
        }
        .sheet(item: $markupPresentation, onDismiss: presentPendingMarkupExport) { presentation in
            NavigationStack {
                MarkupEditorView(pages: presentation.pages, sourceName: presentation.sourceName, outputAsPDF: presentation.outputAsPDF) { files in
                    pendingMarkupExport = files
                }
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingShareSheet) {
            ActivityShareSheet(items: exportedFiles)
        }
        .alert("Document tools", isPresented: $showingError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(errorMessage)
        }
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label("Works offline", systemImage: "lock.shield")
                .font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(.white)
            Text("Convert PDFs to JPEG or PNG, combine images into a PDF, or draw notes on a document.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.84))
        }
        .padding(17).frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [MetisStyle.navy, MetisStyle.heroBlue], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("Choose a file").font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
            HStack(spacing: 9) {
                Button { showingFileImporter = true } label: {
                    Label("Browse files", systemImage: "folder")
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                }
                .buttonStyle(.borderedProminent).tint(MetisStyle.navy)

                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    Label("Photos", systemImage: "photo")
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                }
                .buttonStyle(.bordered)
                .tint(MetisStyle.blue)
            }
            if let sourceKind {
                HStack(spacing: 10) {
                    Image(systemName: sourceKind == .pdf ? "doc.text.fill" : "photo.on.rectangle.angled")
                        .font(.system(size: 17)).foregroundStyle(MetisStyle.blue)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(sourceName).font(.system(size: 13, weight: .semibold)).foregroundStyle(MetisStyle.ink).lineLimit(1)
                        Text(sourceKind == .pdf ? "PDF · \(pdfPageCount) pages" : "\(images.count) image\(images.count == 1 ? "" : "s")")
                            .font(.system(size: 10)).foregroundStyle(MetisStyle.muted)
                    }
                    Spacer(minLength: 0)
                    Button("Clear", role: .destructive, action: clearSource).font(.system(size: 11, weight: .medium))
                }
                .padding(11).background(MetisStyle.canvas, in: RoundedRectangle(cornerRadius: 13))
            } else {
                Text("Choose one PDF or one or more JPEG or PNG images.")
                    .font(.system(size: 11)).foregroundStyle(MetisStyle.muted)
            }
        }
        .padding(15).background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(MetisStyle.border, lineWidth: 1))
    }

    private func conversionCard(for kind: DocumentSourceKind) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("Convert").font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
            Picker("Image format", selection: $imageFormat) {
                ForEach(ImageExportFormat.allCases) { format in Text(format.rawValue).tag(format) }
            }
            .pickerStyle(.segmented)

            if kind == .pdf {
                Button(action: convertPDFToImages) {
                    Label("Convert PDF pages to \(imageFormat.rawValue)", systemImage: "photo.stack")
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent).tint(MetisStyle.navy)
            } else {
                Button(action: convertImagesToPDF) {
                    Label("Combine images into PDF", systemImage: "doc.badge.plus")
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent).tint(MetisStyle.navy)
                Button(action: convertImagesToSelectedFormat) {
                    Label("Convert images to \(imageFormat.rawValue)", systemImage: "arrow.triangle.2.circlepath")
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                }
                .buttonStyle(.bordered)
                .tint(MetisStyle.blue)
            }
        }
        .padding(15).background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(MetisStyle.border, lineWidth: 1))
    }

    private var exportedFilesCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label("Export ready", systemImage: "checkmark.circle.fill")
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(MetisStyle.green)
            ForEach(exportedFiles, id: \.absoluteString) { file in
                Text(file.lastPathComponent).font(.system(size: 11)).foregroundStyle(MetisStyle.muted).lineLimit(1)
            }
            Button { showingShareSheet = true } label: {
                Label("Share or save to Files", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
            }
            .buttonStyle(.bordered)
            .tint(MetisStyle.blue)
        }
        .padding(15).background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(MetisStyle.border, lineWidth: 1))
    }

    private var pdfPageCount: Int {
        guard let pdfData, let document = PDFDocument(data: pdfData) else { return 0 }
        return document.pageCount
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            var importedPDF: Data?
            var importedPDFName = ""
            var importedImages: [UIImage] = []
            var imageNames: [String] = []

            for url in urls {
                let hasScopedAccess = url.startAccessingSecurityScopedResource()
                defer { if hasScopedAccess { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url) else { continue }
                if url.pathExtension.lowercased() == "pdf", PDFDocument(data: data) != nil {
                    importedPDF = data
                    importedPDFName = url.deletingPathExtension().lastPathComponent
                    break
                }
                if let image = UIImage(data: data) {
                    importedImages.append(image)
                    imageNames.append(url.deletingPathExtension().lastPathComponent)
                }
            }

            if let importedPDF {
                pdfData = importedPDF
                images = []
                sourceKind = .pdf
                sourceName = importedPDFName
            } else if !importedImages.isEmpty {
                pdfData = nil
                images = importedImages
                sourceKind = .images
                sourceName = imageNames.first ?? "Images"
            } else {
                showError("Choose a readable PDF, JPEG, or PNG file.")
            }
        case .failure(let error):
            showError(error.localizedDescription)
        }
    }

    private func setImages(_ newImages: [UIImage], name: String) {
        pdfData = nil
        images = newImages
        sourceKind = .images
        sourceName = name
    }

    private func clearSource() {
        sourceKind = nil
        sourceName = ""
        pdfData = nil
        images = []
    }

    private func convertPDFToImages() {
        do {
            let pages = try renderedPDFPages()
            presentExport(try DocumentExportStorage.writeImages(pages, baseName: sourceName, format: imageFormat))
        } catch {
            showError(error.localizedDescription)
        }
    }

    private func convertImagesToPDF() {
        do {
            let data = try DocumentExportStorage.makePDF(from: images)
            let url = try DocumentExportStorage.write(data, baseName: sourceName, suffix: "converted", fileExtension: "pdf")
            presentExport([url])
        } catch {
            showError(error.localizedDescription)
        }
    }

    private func convertImagesToSelectedFormat() {
        do {
            presentExport(try DocumentExportStorage.writeImages(images, baseName: sourceName, format: imageFormat))
        } catch {
            showError(error.localizedDescription)
        }
    }

    private func openMarkup() {
        do {
            let pages: [UIImage]
            if sourceKind == .pdf {
                pages = try renderedPDFPages()
            } else {
                pages = images
            }
            guard !pages.isEmpty else {
                showError("This file does not contain any pages to mark up.")
                return
            }
            markupPresentation = MarkupPresentation(
                pages: pages,
                sourceName: sourceName,
                outputAsPDF: sourceKind == .pdf
            )
        } catch {
            showError(error.localizedDescription)
        }
    }

    private func renderedPDFPages() throws -> [UIImage] {
        guard let pdfData, let document = PDFDocument(data: pdfData), document.pageCount > 0 else {
            throw DocumentToolError.invalidPDF
        }
        var pages: [UIImage] = []
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let longestSide = max(bounds.width, bounds.height)
            guard bounds.width > 0, bounds.height > 0, longestSide > 0 else { continue }
            let scale = min(2, 2400 / longestSide)
            let targetSize = CGSize(width: bounds.width * scale, height: bounds.height * scale)
            pages.append(page.thumbnail(of: targetSize, for: .mediaBox))
        }
        guard !pages.isEmpty else { throw DocumentToolError.invalidPDF }
        return pages
    }

    private func presentExport(_ files: [URL]) {
        exportedFiles = files
        showingShareSheet = true
    }

    private func presentPendingMarkupExport() {
        guard let pendingMarkupExport else { return }
        self.pendingMarkupExport = nil
        presentExport(pendingMarkupExport)
    }

    private func showError(_ message: String) {
        errorMessage = message
        showingError = true
    }
}

private enum DocumentToolError: LocalizedError {
    case invalidPDF
    case noImages
    case cannotCreatePDF

    var errorDescription: String? {
        switch self {
        case .invalidPDF: "Metis couldn’t read any pages in that PDF."
        case .noImages: "Choose at least one image."
        case .cannotCreatePDF: "Metis couldn’t create the PDF."
        }
    }
}

private enum DocumentExportStorage {
    static func writeImages(_ images: [UIImage], baseName: String, format: ImageExportFormat) throws -> [URL] {
        guard !images.isEmpty else { throw DocumentToolError.noImages }
        var urls: [URL] = []
        for (index, image) in images.enumerated() {
            let data: Data?
            if format == .png {
                data = image.pngData()
            } else {
                data = image.jpegData(compressionQuality: 0.92)
            }
            guard let data else { continue }
            let pageSuffix = images.count == 1 ? "image" : "page-\(String(format: "%02d", index + 1))"
            let url = try write(data, baseName: baseName, suffix: pageSuffix, fileExtension: format.fileExtension)
            urls.append(url)
        }
        guard !urls.isEmpty else { throw DocumentToolError.noImages }
        return urls
    }

    static func makePDF(from images: [UIImage]) throws -> Data {
        guard let firstImage = images.first, firstImage.size.width > 0, firstImage.size.height > 0 else {
            throw DocumentToolError.noImages
        }
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: firstImage.size))
        return renderer.pdfData { context in
            for image in images {
                let pageBounds = CGRect(origin: .zero, size: image.size)
                context.beginPage(withBounds: pageBounds, pageInfo: [:])
                image.draw(in: pageBounds)
            }
        }
    }

    static func write(_ data: Data, baseName: String, suffix: String, fileExtension: String) throws -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let exportFolder = documents.appendingPathComponent("Metis Exports", isDirectory: true)
        try FileManager.default.createDirectory(at: exportFolder, withIntermediateDirectories: true)
        let safeName = sanitized(baseName.isEmpty ? "Metis" : baseName)
        let uniqueID = String(UUID().uuidString.prefix(8))
        let filename = "\(safeName)-\(suffix)-\(uniqueID).\(fileExtension)"
        let url = exportFolder.appendingPathComponent(filename)
        try data.write(to: url, options: .atomic)
        return url
    }

    private static func sanitized(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let components = value.components(separatedBy: allowed.inverted).filter { !$0.isEmpty }
        return components.isEmpty ? "Metis" : components.joined(separator: "-")
    }
}

private enum MarkupTool: String, CaseIterable, Identifiable {
    case pen = "Pen"
    case highlighter = "Highlighter"
    case eraser = "Eraser"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .pen: "pencil.tip"
        case .highlighter: "highlighter"
        case .eraser: "eraser"
        }
    }

    var pencilKitTool: PKTool {
        switch self {
        case .pen: PKInkingTool(.pen, color: .systemBlue, width: 4)
        case .highlighter: PKInkingTool(.marker, color: UIColor.systemYellow.withAlphaComponent(0.45), width: 18)
        case .eraser: PKEraserTool(.bitmap)
        }
    }
}

private struct MarkupEditorView: View {
    @Environment(\.dismiss) private var dismiss
    private let pages: [UIImage]
    private let sourceName: String
    private let outputAsPDF: Bool
    private let onExport: ([URL]) -> Void
    @State private var drawings: [PKDrawing]
    @State private var canvasSizes: [CGSize]
    @State private var pageIndex = 0
    @State private var selectedTool: MarkupTool = .pen
    @State private var outputFormat: ImageExportFormat = .png
    @State private var errorMessage = ""
    @State private var showingError = false

    init(pages: [UIImage], sourceName: String, outputAsPDF: Bool, onExport: @escaping ([URL]) -> Void) {
        self.pages = pages
        self.sourceName = sourceName
        self.outputAsPDF = outputAsPDF
        self.onExport = onExport
        _drawings = State(initialValue: Array(repeating: PKDrawing(), count: pages.count))
        _canvasSizes = State(initialValue: Array(repeating: .zero, count: pages.count))
    }

    var body: some View {
        VStack(spacing: 12) {
            GeometryReader { proxy in
                if let image = currentPageImage {
                    let canvasSize = fittedSize(for: image, in: proxy.size)
                    ZStack {
                        Color(uiColor: .secondarySystemBackground)
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: canvasSize.width, height: canvasSize.height)
                        PencilCanvasView(drawing: currentDrawing, tool: selectedTool)
                            .frame(width: canvasSize.width, height: canvasSize.height)
                            .clipped()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onAppear { updateCanvasSize(canvasSize) }
                    .onChange(of: proxy.size) { _, newSize in
                        updateCanvasSize(fittedSize(for: image, in: newSize))
                    }
                    .id(pageIndex)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.system(size: 28, weight: .light)).foregroundStyle(MetisStyle.blue)
                        Text("Page preview unavailable")
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(MetisStyle.ink)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(minHeight: 360, maxHeight: .infinity)

            if pages.count > 1 {
                HStack {
                    Button { pageIndex = max(0, pageIndex - 1) } label: { Label("Previous", systemImage: "chevron.left") }
                        .disabled(pageIndex == 0)
                    Spacer()
                    Text("Page \(pageIndex + 1) of \(pages.count)").font(.system(size: 12, weight: .medium)).foregroundStyle(MetisStyle.muted)
                    Spacer()
                    Button { pageIndex = min(pages.count - 1, pageIndex + 1) } label: { Label("Next", systemImage: "chevron.right") }
                        .disabled(pageIndex == pages.count - 1)
                }
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 16)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MarkupTool.allCases) { tool in
                        Button { selectedTool = tool } label: {
                            Label(tool.rawValue, systemImage: tool.symbol)
                                .font(.system(size: 11, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 8)
                                .foregroundStyle(selectedTool == tool ? .white : MetisStyle.blue)
                                .background(selectedTool == tool ? MetisStyle.navy : MetisStyle.card, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Button(role: .destructive, action: clearCurrentPage) {
                        Label("Clear page", systemImage: "trash")
                            .font(.system(size: 11, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                    .disabled(!drawings.indices.contains(pageIndex))
                }
                .padding(.horizontal, 15)
            }

            if !outputAsPDF {
                Picker("Save images as", selection: $outputFormat) {
                    ForEach(ImageExportFormat.allCases) { format in Text(format.rawValue).tag(format) }
                }
                .pickerStyle(.segmented).padding(.horizontal, 16)
            }
            Text(outputAsPDF
                 ? "Draw with your finger or Apple Pencil. Marked-up PDF pages are flattened to images, so searchable text is not retained."
                 : "Draw with your finger or Apple Pencil, then save the marked pages as JPEG or PNG.")
                .font(.system(size: 10)).foregroundStyle(MetisStyle.muted).padding(.horizontal, 16)
        }
        .background(MetisStyle.canvas.ignoresSafeArea())
        .navigationTitle("Markup")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: saveMarkup).disabled(pages.isEmpty) }
        }
        .alert("Couldn’t save markup", isPresented: $showingError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(errorMessage)
        }
    }

    private var currentPageImage: UIImage? {
        guard pages.indices.contains(pageIndex) else { return nil }
        return pages[pageIndex]
    }

    private var currentDrawing: Binding<PKDrawing> {
        Binding(
            get: {
                guard drawings.indices.contains(pageIndex) else { return PKDrawing() }
                return drawings[pageIndex]
            },
            set: { drawing in
                guard drawings.indices.contains(pageIndex) else { return }
                drawings[pageIndex] = drawing
            }
        )
    }

    private func fittedSize(for image: UIImage, in availableSize: CGSize) -> CGSize {
        guard availableSize.width > 0, availableSize.height > 0 else { return .zero }
        let imageWidth = max(image.size.width, 1)
        let imageHeight = max(image.size.height, 1)
        let scale = min(availableSize.width / imageWidth, availableSize.height / imageHeight)
        return CGSize(width: imageWidth * scale, height: imageHeight * scale)
    }

    private func updateCanvasSize(_ size: CGSize) {
        guard canvasSizes.indices.contains(pageIndex), size.width > 0, size.height > 0 else { return }
        if canvasSizes[pageIndex] != size { canvasSizes[pageIndex] = size }
    }

    private func clearCurrentPage() {
        guard drawings.indices.contains(pageIndex) else { return }
        drawings[pageIndex] = PKDrawing()
    }

    private func flattenedPage(_ index: Int) -> UIImage {
        let image = pages[index]
        guard drawings.indices.contains(index), canvasSizes.indices.contains(index),
              !drawings[index].strokes.isEmpty, canvasSizes[index].width > 0, canvasSizes[index].height > 0 else { return image }
        let overlay = drawings[index].image(from: CGRect(origin: .zero, size: canvasSizes[index]), scale: 1)
        let renderer = UIGraphicsImageRenderer(size: image.size)
        return renderer.image { _ in
            let bounds = CGRect(origin: .zero, size: image.size)
            image.draw(in: bounds)
            overlay.draw(in: bounds)
        }
    }

    private func saveMarkup() {
        guard !pages.isEmpty else {
            errorMessage = "There are no pages to save. Choose a PDF or image again and reopen markup."
            showingError = true
            return
        }
        do {
            let editedPages = pages.indices.map { flattenedPage($0) }
            if outputAsPDF {
                let data = try DocumentExportStorage.makePDF(from: editedPages)
                let url = try DocumentExportStorage.write(data, baseName: sourceName, suffix: "marked-up", fileExtension: "pdf")
                onExport([url])
            } else {
                let urls = try DocumentExportStorage.writeImages(editedPages, baseName: sourceName, format: outputFormat)
                onExport(urls)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
        }
    }
}

private struct PencilCanvasView: UIViewRepresentable {
    @Binding var drawing: PKDrawing
    var tool: MarkupTool

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawingPolicy = .anyInput
        canvas.isScrollEnabled = false
        canvas.delegate = context.coordinator
        canvas.tool = tool.pencilKitTool
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        if canvas.drawing != drawing {
            coordinator.isApplyingExternalDrawing = true
            canvas.drawing = drawing
            coordinator.isApplyingExternalDrawing = false
        }
        canvas.tool = tool.pencilKitTool
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        var parent: PencilCanvasView
        var isApplyingExternalDrawing = false

        init(parent: PencilCanvasView) { self.parent = parent }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isApplyingExternalDrawing else { return }
            parent.drawing = canvasView.drawing
        }
    }
}

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}

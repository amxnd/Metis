import PDFKit
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

private struct ImportedPDF: Identifiable {
    let id = UUID()
    let name: String
    let data: Data
}

private struct ImportedImage: Identifiable {
    let id = UUID()
    let name: String
    let data: Data
}

private enum ImageExportFormat: String, CaseIterable, Identifiable {
    case jpeg = "JPEG"
    case png = "PNG"

    var id: String { rawValue }
    var fileExtension: String { self == .jpeg ? "jpg" : "png" }
}

struct DocumentToolsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var pdfs: [ImportedPDF] = []
    @State private var images: [ImportedImage] = []
    @State private var imageFormat: ImageExportFormat = .jpeg
    @State private var showingFileImporter = false
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var exportedFiles: [URL] = []
    @State private var showingShareSheet = false
    @State private var errorMessage = ""
    @State private var showingError = false

    private var hasSources: Bool { !pdfs.isEmpty || !images.isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                introCard
                sourceCard
                if hasSources {
                    conversionCard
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
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
                    .buttonStyle(.automatic)
            }
        }
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: [.pdf, .image],
            allowsMultipleSelection: true,
            onCompletion: handleFileImport
        )
        .onChange(of: selectedPhotos) { _, items in
            guard !items.isEmpty else { return }
            selectedPhotos = []
            Task { @MainActor in await importPhotos(items) }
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
            Text("Select multiple PDFs and images, then convert PDF pages or combine images into a PDF.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.84))
        }
        .padding(17).frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [MetisStyle.navy, MetisStyle.heroBlue], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("Add files or photos")
                .font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
            HStack(spacing: 9) {
                Button { showingFileImporter = true } label: {
                    Label("Browse files", systemImage: "folder")
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                }
                .buttonStyle(.borderedProminent).tint(MetisStyle.navy)

                PhotosPicker(selection: $selectedPhotos, maxSelectionCount: 20, matching: .images) {
                    Label("Photos", systemImage: "photo")
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                }
                .buttonStyle(.borderedProminent)
                .tint(MetisStyle.navy)
            }

            if hasSources {
                HStack(spacing: 10) {
                    Image(systemName: "doc.on.doc.fill")
                        .font(.system(size: 17)).foregroundStyle(MetisStyle.blue)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(selectionSummary)
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(MetisStyle.ink)
                        Text("Add more from Files or Photos, or clear this selection.")
                            .font(.system(size: 10)).foregroundStyle(MetisStyle.muted)
                    }
                    Spacer(minLength: 0)
                    Button("Clear", role: .destructive, action: clearSources)
                        .font(.system(size: 11, weight: .medium))
                }
                .padding(11).background(MetisStyle.canvas, in: RoundedRectangle(cornerRadius: 13))

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(pdfs.prefix(3))) { pdf in
                        sourceRow(pdf.name, kind: "PDF", symbol: "doc.text")
                    }
                    ForEach(Array(images.prefix(3))) { image in
                        sourceRow(image.name, kind: "Image", symbol: "photo")
                    }
                    if hiddenSourceCount > 0 {
                        Text("And \(hiddenSourceCount) more selected")
                            .font(.system(size: 10)).foregroundStyle(MetisStyle.muted)
                    }
                }
            } else {
                Text("Choose one or more PDFs, JPEGs, or PNGs. Reopen either picker to add another batch.")
                    .font(.system(size: 11)).foregroundStyle(MetisStyle.muted)
            }
        }
        .padding(15).background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(MetisStyle.border, lineWidth: 1))
    }

    private var selectionSummary: String {
        var parts: [String] = []
        if !pdfs.isEmpty { parts.append("\(pdfs.count) PDF\(pdfs.count == 1 ? "" : "s")") }
        if !images.isEmpty { parts.append("\(images.count) image\(images.count == 1 ? "" : "s")") }
        return parts.joined(separator: " · ")
    }

    private var hiddenSourceCount: Int {
        max(0, pdfs.count - 3) + max(0, images.count - 3)
    }

    private func sourceRow(_ name: String, kind: String, symbol: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).frame(width: 15)
            Text(name).lineLimit(1)
            Spacer(minLength: 5)
            Text(kind)
        }
        .font(.system(size: 10, weight: .medium)).foregroundStyle(MetisStyle.muted)
    }

    private var conversionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Convert")
                .font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
            Picker("Image format", selection: $imageFormat) {
                ForEach(ImageExportFormat.allCases) { format in Text(format.rawValue).tag(format) }
            }
            .pickerStyle(.segmented)

            if !pdfs.isEmpty {
                Button(action: convertPDFsToImages) {
                    Label("Convert \(pdfs.count) PDF\(pdfs.count == 1 ? "" : "s") to \(imageFormat.rawValue)", systemImage: "photo.stack")
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent).tint(MetisStyle.navy)
            }

            if !images.isEmpty {
                Button(action: convertImagesToPDF) {
                    Label("Combine \(images.count) image\(images.count == 1 ? "" : "s") into PDF", systemImage: "doc.badge.plus")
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
            Label("Export ready · \(exportedFiles.count) file\(exportedFiles.count == 1 ? "" : "s")", systemImage: "checkmark.circle.fill")
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(MetisStyle.green)
            ForEach(Array(exportedFiles.prefix(5)), id: \.absoluteString) { file in
                Text(file.lastPathComponent).font(.system(size: 11)).foregroundStyle(MetisStyle.muted).lineLimit(1)
            }
            if exportedFiles.count > 5 {
                Text("And \(exportedFiles.count - 5) more")
                    .font(.system(size: 10)).foregroundStyle(MetisStyle.muted)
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

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            var newPDFs: [ImportedPDF] = []
            var newImages: [ImportedImage] = []
            var failedCount = 0

            for url in urls {
                let hasScopedAccess = url.startAccessingSecurityScopedResource()
                defer { if hasScopedAccess { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url) else {
                    failedCount += 1
                    continue
                }
                if url.pathExtension.lowercased() == "pdf" {
                    guard let document = PDFDocument(data: data), document.pageCount > 0 else {
                        failedCount += 1
                        continue
                    }
                    newPDFs.append(ImportedPDF(name: url.deletingPathExtension().lastPathComponent, data: data))
                } else if UIImage(data: data) != nil {
                    newImages.append(ImportedImage(name: url.deletingPathExtension().lastPathComponent, data: data))
                } else {
                    failedCount += 1
                }
            }

            pdfs.append(contentsOf: newPDFs)
            images.append(contentsOf: newImages)
            reportImportResult(addedCount: newPDFs.count + newImages.count, failedCount: failedCount)
        case .failure(let error):
            showError(error.localizedDescription)
        }
    }

    @MainActor
    private func importPhotos(_ items: [PhotosPickerItem]) async {
        var newImages: [ImportedImage] = []
        var failedCount = 0
        let firstNumber = images.count + 1

        for (index, item) in items.enumerated() {
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      UIImage(data: data) != nil else {
                    failedCount += 1
                    continue
                }
                newImages.append(ImportedImage(name: "Photo \(firstNumber + index)", data: data))
            } catch {
                failedCount += 1
            }
        }

        images.append(contentsOf: newImages)
        reportImportResult(addedCount: newImages.count, failedCount: failedCount)
    }

    private func reportImportResult(addedCount: Int, failedCount: Int) {
        if addedCount == 0 {
            showError("Metis couldn’t read those files. Choose PDFs, JPEGs, or PNGs and try again.")
        } else if failedCount > 0 {
            showError("Added \(addedCount) item\(addedCount == 1 ? "" : "s"). \(failedCount) item\(failedCount == 1 ? " was" : "s were") skipped because Metis couldn’t read it.")
        }
    }

    private func clearSources() {
        pdfs = []
        images = []
        selectedPhotos = []
    }

    private func convertPDFsToImages() {
        do {
            var urls: [URL] = []
            for pdf in pdfs {
                urls.append(contentsOf: try convertPDFToImages(pdf))
            }
            guard !urls.isEmpty else { throw DocumentToolError.invalidPDF }
            presentExport(urls)
        } catch {
            showError(error.localizedDescription)
        }
    }

    private func convertPDFToImages(_ pdf: ImportedPDF) throws -> [URL] {
        guard let document = PDFDocument(data: pdf.data), document.pageCount > 0 else {
            throw DocumentToolError.invalidPDF
        }
        var urls: [URL] = []
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let longestSide = max(bounds.width, bounds.height)
            guard bounds.width > 0, bounds.height > 0, longestSide > 0 else { continue }
            let scale = min(2, 2400 / longestSide)
            let targetSize = CGSize(width: bounds.width * scale, height: bounds.height * scale)
            let image = page.thumbnail(of: targetSize, for: .mediaBox)
            let pageName = "\(pdf.name)-page-\(index + 1)"
            urls.append(contentsOf: try DocumentExportStorage.writeImages([image], baseName: pageName, format: imageFormat))
        }
        return urls
    }

    private func convertImagesToPDF() {
        do {
            let data = try DocumentExportStorage.makePDF(from: images.map(\.data))
            let url = try DocumentExportStorage.write(data, baseName: "Combined-Images", suffix: "converted", fileExtension: "pdf")
            presentExport([url])
        } catch {
            showError(error.localizedDescription)
        }
    }

    private func convertImagesToSelectedFormat() {
        do {
            let files = try images.map { try DocumentExportStorage.writeImage($0.data, baseName: $0.name, format: imageFormat) }
            presentExport(files)
        } catch {
            showError(error.localizedDescription)
        }
    }

    private func presentExport(_ files: [URL]) {
        guard !files.isEmpty else {
            showError("Metis couldn’t create any output files.")
            return
        }
        exportedFiles = files
        showingShareSheet = true
    }

    private func showError(_ message: String) {
        errorMessage = message
        showingError = true
    }
}

private enum DocumentToolError: LocalizedError {
    case invalidPDF
    case noImages

    var errorDescription: String? {
        switch self {
        case .invalidPDF: "Metis couldn’t read any pages in that PDF."
        case .noImages: "Choose at least one image."
        }
    }
}

private enum DocumentExportStorage {
    static func writeImage(_ imageData: Data, baseName: String, format: ImageExportFormat) throws -> URL {
        guard let image = UIImage(data: imageData) else { throw DocumentToolError.noImages }
        let data = format == .png ? image.pngData() : image.jpegData(compressionQuality: 0.92)
        guard let data else { throw DocumentToolError.noImages }
        return try write(data, baseName: baseName, suffix: "converted", fileExtension: format.fileExtension)
    }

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

    static func makePDF(from imageData: [Data]) throws -> Data {
        guard let firstData = imageData.first,
              let firstImage = UIImage(data: firstData),
              firstImage.size.width > 0,
              firstImage.size.height > 0 else {
            throw DocumentToolError.noImages
        }
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: firstImage.size))
        return renderer.pdfData { context in
            for data in imageData {
                guard let image = UIImage(data: data) else { continue }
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

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}


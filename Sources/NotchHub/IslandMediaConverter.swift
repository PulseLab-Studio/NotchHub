import AppKit
import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

enum ImageTargetFormat: String, CaseIterable, Identifiable {
    case heic = "HEIC"
    case jpg = "JPG"
    case png = "PNG"
    case pdf = "PDF"

    var id: String { rawValue }
    var fileExtension: String {
        switch self {
        case .heic: return "heic"
        case .jpg: return "jpg"
        case .png: return "png"
        case .pdf: return "pdf"
        }
    }

    var utType: UTType {
        switch self {
        case .heic: return .heic
        case .jpg: return .jpeg
        case .png: return .png
        case .pdf: return .pdf
        }
    }

    var next: ImageTargetFormat {
        let all = Self.allCases
        let idx = all.firstIndex(of: self) ?? 0
        return all[(idx + 1) % all.count]
    }
}

enum VideoTargetFormat: String, CaseIterable, Identifiable {
    case mp4Hevc = "MP4 HEVC"
    case mp4H264 = "MP4 H.264"
    case mov = "MOV"
    case m4a = "Audio M4A"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .mp4Hevc: return "HEVC"
        case .mp4H264: return "H.264"
        case .mov: return "MOV"
        case .m4a: return "M4A"
        }
    }

    var fileExtension: String {
        switch self {
        case .mp4Hevc, .mp4H264: return "mp4"
        case .mov: return "mov"
        case .m4a: return "m4a"
        }
    }

    var next: VideoTargetFormat {
        let all = Self.allCases
        let idx = all.firstIndex(of: self) ?? 0
        return all[(idx + 1) % all.count]
    }
}

enum PDFTargetFormat: String, CaseIterable, Identifiable {
    case png = "PNG"
    case docx = "DOCX"

    var id: String { rawValue }

    var next: PDFTargetFormat {
        self == .png ? .docx : .png
    }
}

final class IslandMediaConverter: Sendable {
    static let imageExts: Set<String> = ["png", "jpg", "jpeg", "heic", "webp", "tiff", "tif", "bmp", "gif"]
    static let videoExts: Set<String> = ["mp4", "mov", "m4v", "mkv", "avi"]
    static let pdfExts: Set<String> = ["pdf"]
    static let docExts: Set<String> = ["docx", "doc", "rtf", "txt"]

    func convert(
        urls: [URL],
        imageFormat: ImageTargetFormat,
        videoFormat: VideoTargetFormat,
        pdfFormat: PDFTargetFormat
    ) async -> (count: Int, lastURL: URL?, summary: String) {
        var successCount = 0
        var lastOutput: URL?

        // Special batch case: multiple images dropped when Image target is PDF -> combine into 1 multi-page PDF!
        let allAreImages = urls.count > 1 && urls.allSatisfy { Self.imageExts.contains($0.pathExtension.lowercased()) }
        if allAreImages && imageFormat == .pdf {
            if let out = convertImagesToSinglePDF(urls: urls) {
                return (urls.count, out, "✓ PDF créé !")
            }
        }

        for url in urls {
            let ext = url.pathExtension.lowercased()
            if Self.imageExts.contains(ext) {
                if let out = convertImage(url: url, to: imageFormat) {
                    successCount += 1
                    lastOutput = out
                }
            } else if Self.videoExts.contains(ext) {
                if let out = await convertVideo(url: url, to: videoFormat) {
                    successCount += 1
                    lastOutput = out
                }
            } else if Self.pdfExts.contains(ext) {
                if let out = convertPDF(url: url, to: pdfFormat) {
                    successCount += 1
                    lastOutput = out
                }
            } else if Self.docExts.contains(ext) {
                if let out = await convertDocxToPDF(url: url) {
                    successCount += 1
                    lastOutput = out
                }
            }
        }

        if successCount > 0 {
            let label = successCount == 1 ? "✓ Converti !" : "✓ \(successCount) convertis !"
            return (successCount, lastOutput, label)
        } else {
            return (0, nil, "Format non supporté")
        }
    }

    // MARK: - Images (HEIC / JPG / PNG / PDF)

    private func convertImage(url: URL, to format: ImageTargetFormat) -> URL? {
        if format == .pdf {
            return convertImagesToSinglePDF(urls: [url])
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }
        let baseName = url.deletingPathExtension().lastPathComponent
        let folder = url.deletingLastPathComponent()
        let outURL = uniqueURL(in: folder, baseName: "\(baseName)_\(format.rawValue)", ext: format.fileExtension)

        guard let dest = CGImageDestinationCreateWithURL(outURL as CFURL, format.utType.identifier as CFString, 1, nil) else {
            return nil
        }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.85]
        CGImageDestinationAddImage(dest, cgImage, options as CFDictionary)
        return CGImageDestinationFinalize(dest) ? outURL : nil
    }

    private func convertImagesToSinglePDF(urls: [URL]) -> URL? {
        guard let first = urls.first else { return nil }
        let pdf = PDFDocument()
        for url in urls {
            guard let img = NSImage(contentsOf: url), let page = PDFPage(image: img) else { continue }
            pdf.insert(page, at: pdf.pageCount)
        }
        guard pdf.pageCount > 0 else { return nil }
        let baseName = first.deletingPathExtension().lastPathComponent
        let folder = first.deletingLastPathComponent()
        let outURL = uniqueURL(in: folder, baseName: "\(baseName)_PDF", ext: "pdf")
        return pdf.write(to: outURL) ? outURL : nil
    }

    // MARK: - PDF -> PNG or DOCX

    private func convertPDF(url: URL, to format: PDFTargetFormat) -> URL? {
        switch format {
        case .png:
            return convertPDFToPNG(url: url)
        case .docx:
            return convertPDFToDOCX(url: url)
        }
    }

    private func convertPDFToPNG(url: URL) -> URL? {
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else { return nil }
        let baseName = url.deletingPathExtension().lastPathComponent
        let parent = url.deletingLastPathComponent()
        let scale: CGFloat = 2.0

        func renderPage(_ page: PDFPage, to destURL: URL) -> Bool {
            let bounds = page.bounds(for: .mediaBox)
            let w = max(1, Int(bounds.width * scale))
            let h = max(1, Int(bounds.height * scale))
            let cs = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: nil,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.scaleBy(x: scale, y: scale)
            page.draw(with: .mediaBox, to: ctx)
            guard let cgImg = ctx.makeImage(),
                  let dest = CGImageDestinationCreateWithURL(destURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
                return false
            }
            CGImageDestinationAddImage(dest, cgImg, nil)
            return CGImageDestinationFinalize(dest)
        }

        if doc.pageCount == 1, let page = doc.page(at: 0) {
            let outURL = uniqueURL(in: parent, baseName: "\(baseName)_PNG", ext: "png")
            return renderPage(page, to: outURL) ? outURL : nil
        }

        // Multi-page PDF -> create a clean subfolder "<name>_PNG" with page_1.png, page_2.png...
        let fm = FileManager.default
        var folderURL = parent.appendingPathComponent("\(baseName)_PNG", isDirectory: true)
        var idx = 2
        while fm.fileExists(atPath: folderURL.path) {
            folderURL = parent.appendingPathComponent("\(baseName)_PNG_\(idx)", isDirectory: true)
            idx += 1
        }
        guard (try? fm.createDirectory(at: folderURL, withIntermediateDirectories: true)) != nil else { return nil }

        var anySaved = false
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            let pageURL = folderURL.appendingPathComponent("page_\(i + 1).png")
            if renderPage(page, to: pageURL) { anySaved = true }
        }
        return anySaved ? folderURL : nil
    }

    private func convertPDFToDOCX(url: URL) -> URL? {
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else { return nil }
        let combined = NSMutableAttributedString()
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            if let attr = page.attributedString, attr.length > 0 {
                combined.append(attr)
            } else if let plain = page.string, !plain.isEmpty {
                combined.append(NSAttributedString(string: plain, attributes: [.font: NSFont.systemFont(ofSize: 12)]))
            }
            if i < doc.pageCount - 1 {
                combined.append(NSAttributedString(string: "\n\n"))
            }
        }
        guard combined.length > 0 else { return nil }

        let baseName = url.deletingPathExtension().lastPathComponent
        let folder = url.deletingLastPathComponent()
        let outURL = uniqueURL(in: folder, baseName: "\(baseName)_DOCX", ext: "docx")

        let range = NSRange(location: 0, length: combined.length)
        if let data = try? combined.data(from: range, documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML]),
           (try? data.write(to: outURL)) != nil {
            return outURL
        }
        return nil
    }

    // MARK: - DOCX / DOC / RTF / TXT -> PDF

    @MainActor
    private func convertDocxToPDF(url: URL) -> URL? {
        let ext = url.pathExtension.lowercased()
        let docType: NSAttributedString.DocumentType
        switch ext {
        case "docx": docType = .officeOpenXML
        case "doc": docType = .docFormat
        case "rtf": docType = .rtf
        default: docType = .plain
        }

        let attrStr: NSAttributedString
        if let loaded = try? NSAttributedString(url: url, options: [.documentType: docType], documentAttributes: nil) {
            attrStr = loaded
        } else if let loaded = try? NSAttributedString(url: url, options: [:], documentAttributes: nil) {
            attrStr = loaded
        } else {
            return nil
        }

        let baseName = url.deletingPathExtension().lastPathComponent
        let folder = url.deletingLastPathComponent()
        let outURL = uniqueURL(in: folder, baseName: "\(baseName)_PDF", ext: "pdf")

        // Render attributed string cleanly into paginated A4 PDF via NSPrintOperation
        let printInfo = NSPrintInfo()
        printInfo.paperSize = NSSize(width: 595.2, height: 841.8) // A4
        printInfo.topMargin = 48
        printInfo.bottomMargin = 48
        printInfo.leftMargin = 48
        printInfo.rightMargin = 48
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .automatic
        printInfo.jobDisposition = .save
        printInfo.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = outURL

        let contentWidth = printInfo.paperSize.width - printInfo.leftMargin - printInfo.rightMargin
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: contentWidth, height: 100))
        textView.textStorage?.setAttributedString(attrStr)
        textView.isVerticallyResizable = true
        textView.sizeToFit()

        let op = NSPrintOperation(view: textView, printInfo: printInfo)
        op.showsPrintPanel = false
        op.showsProgressPanel = false
        let ok = op.run()
        return (ok && FileManager.default.fileExists(atPath: outURL.path)) ? outURL : nil
    }

    // MARK: - Video (HEVC / H.264 / MOV / M4A)

    private func convertVideo(url: URL, to format: VideoTargetFormat) async -> URL? {
        let asset = AVURLAsset(url: url)
        let preset: String
        let fileType: AVFileType
        switch format {
        case .mp4Hevc:
            preset = AVAssetExportPresetHEVCHighestQuality
            fileType = .mp4
        case .mp4H264:
            preset = AVAssetExportPresetHighestQuality
            fileType = .mp4
        case .mov:
            preset = AVAssetExportPresetHighestQuality
            fileType = .mov
        case .m4a:
            preset = AVAssetExportPresetAppleM4A
            fileType = .m4a
        }

        guard let exporter = AVAssetExportSession(asset: asset, presetName: preset)
                ?? AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            return nil
        }

        let baseName = url.deletingPathExtension().lastPathComponent
        let folder = url.deletingLastPathComponent()
        let outURL = uniqueURL(in: folder, baseName: "\(baseName)_\(format.shortLabel)", ext: format.fileExtension)

        exporter.outputURL = outURL
        exporter.outputFileType = fileType
        exporter.shouldOptimizeForNetworkUse = true

        await exporter.export()
        return exporter.status == .completed ? outURL : nil
    }

    private func uniqueURL(in folder: URL, baseName: String, ext: String) -> URL {
        let fm = FileManager.default
        var candidate = folder.appendingPathComponent("\(baseName).\(ext)")
        var idx = 2
        while fm.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(baseName)_\(idx).\(ext)")
            idx += 1
        }
        return candidate
    }

    // MARK: - Express Compressor (Images, PDF & Videos)

    func compress(urls: [URL], quality: Double = 0.68) async -> (count: Int, lastURL: URL?, summary: String) {
        var successCount = 0
        var totalOrig: Int64 = 0
        var totalNew: Int64 = 0
        var lastOutput: URL?

        for url in urls {
            let ext = url.pathExtension.lowercased()
            let origSize = fileSize(url)
            var outURL: URL?

            if Self.imageExts.contains(ext) {
                outURL = compressImage(url: url, quality: quality)
            } else if Self.pdfExts.contains(ext) {
                outURL = compressPDF(url: url, quality: quality)
            } else if Self.videoExts.contains(ext) {
                outURL = await convertVideo(url: url, to: .mp4Hevc)
            }

            if let out = outURL {
                let newSize = fileSize(out)
                successCount += 1
                totalOrig += origSize
                totalNew += newSize
                lastOutput = out
            }
        }

        if successCount > 0 {
            let savedPct = totalOrig > 0 ? max(0, Int(round(Double(totalOrig - totalNew) / Double(totalOrig) * 100.0))) : 0
            let label = savedPct > 0 ? "✓ -\(savedPct) %" : "✓ Compressé !"
            return (successCount, lastOutput, label)
        }
        return (0, nil, "Format non supporté")
    }

    private func compressImage(url: URL, quality: Double) -> URL? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let baseName = url.deletingPathExtension().lastPathComponent
        let folder = url.deletingLastPathComponent()
        let heicURL = uniqueURL(in: folder, baseName: "\(baseName)_compresse", ext: "heic")
        if let dest = CGImageDestinationCreateWithURL(heicURL as CFURL, UTType.heic.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, cgImage, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            if CGImageDestinationFinalize(dest) { return heicURL }
        }
        let jpgURL = uniqueURL(in: folder, baseName: "\(baseName)_compresse", ext: "jpg")
        if let dest = CGImageDestinationCreateWithURL(jpgURL as CFURL, UTType.jpeg.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, cgImage, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            if CGImageDestinationFinalize(dest) { return jpgURL }
        }
        return nil
    }

    private func compressPDF(url: URL, quality: Double) -> URL? {
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else { return nil }
        let baseName = url.deletingPathExtension().lastPathComponent
        let folder = url.deletingLastPathComponent()
        let outURL = uniqueURL(in: folder, baseName: "\(baseName)_compresse", ext: "pdf")
        let newDoc = PDFDocument()
        let scale: CGFloat = 1.5
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let w = max(1, Int(bounds.width * scale))
            let h = max(1, Int(bounds.height * scale))
            let cs = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { continue }
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.scaleBy(x: scale, y: scale)
            page.draw(with: .mediaBox, to: ctx)
            guard let cgImg = ctx.makeImage() else { continue }
            let jpegData = NSMutableData()
            guard let dest = CGImageDestinationCreateWithData(jpegData, UTType.jpeg.identifier as CFString, 1, nil) else { continue }
            CGImageDestinationAddImage(dest, cgImg, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            guard CGImageDestinationFinalize(dest),
                  let nsImg = NSImage(data: jpegData as Data),
                  let newPage = PDFPage(image: nsImg) else { continue }
            newDoc.insert(newPage, at: newDoc.pageCount)
        }
        return (newDoc.pageCount > 0 && newDoc.write(to: outURL)) ? outURL : nil
    }

    private func fileSize(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }
}

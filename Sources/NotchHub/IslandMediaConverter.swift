import AppKit
@preconcurrency import AVFoundation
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

enum CompressionLevel: String, CaseIterable, Identifiable {
    case light = "Légère"
    case balanced = "Équilibrée"
    case maximum = "Maximale"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .light: return L10n.t("Légère", "Light")
        case .balanced: return L10n.t("Équilibrée", "Balanced")
        case .maximum: return L10n.t("Maximale", "Maximum")
        }
    }

    var imageQuality: Double {
        switch self {
        case .light: return 0.80
        case .balanced: return 0.58
        case .maximum: return 0.36
        }
    }

    var maxImagePixels: Int? {
        switch self {
        case .light: return nil
        case .balanced: return 2400
        case .maximum: return 1600
        }
    }

    var pdfScale: CGFloat {
        switch self {
        case .light: return 1.5
        case .balanced: return 1.2
        case .maximum: return 0.95
        }
    }

    var videoMaxDimension: CGFloat {
        switch self {
        case .light: return 1920
        case .balanced: return 1920
        case .maximum: return 1280
        }
    }

    var videoBitrateCap: Int {
        switch self {
        case .light: return 3_200_000
        case .balanced: return 1_900_000
        case .maximum: return 1_000_000
        }
    }

    var videoBitrateRatio: Double {
        switch self {
        case .light: return 0.72
        case .balanced: return 0.50
        case .maximum: return 0.32
        }
    }

    var videoMinBitrate: Int {
        switch self {
        case .light: return 800_000
        case .balanced: return 600_000
        case .maximum: return 400_000
        }
    }

    var audioBitrate: Int {
        switch self {
        case .light: return 128_000
        case .balanced: return 128_000
        case .maximum: return 96_000
        }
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
                return (urls.count, out, L10n.t("✓ PDF créé !", "✓ PDF Created!"))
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
            let label = successCount == 1 ? L10n.t("✓ Converti !", "✓ Converted!") : L10n.t("✓ \(successCount) convertis !", "✓ \(successCount) converted!")
            return (successCount, lastOutput, label)
        } else {
            return (0, nil, L10n.t("Format non supporté", "Unsupported format"))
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

    func compress(urls: [URL], level: CompressionLevel = .balanced) async -> (count: Int, lastURL: URL?, summary: String) {
        var successCount = 0
        var alreadyOptimalCount = 0
        var totalOrig: Int64 = 0
        var totalNew: Int64 = 0
        var lastOutput: URL?

        for url in urls {
            let ext = url.pathExtension.lowercased()
            let origSize = fileSize(url)
            var outURL: URL?

            if Self.imageExts.contains(ext) {
                outURL = compressImage(url: url, level: level)
            } else if Self.pdfExts.contains(ext) {
                outURL = compressPDF(url: url, level: level)
            } else if Self.videoExts.contains(ext) {
                outURL = await compressVideo(url: url, level: level)
            }

            if let out = outURL {
                let newSize = fileSize(out)
                if newSize >= origSize && origSize > 0 {
                    // Never keep a compressed file that ended up bigger than the original
                    try? FileManager.default.removeItem(at: out)
                    alreadyOptimalCount += 1
                } else {
                    successCount += 1
                    totalOrig += origSize
                    totalNew += newSize
                    lastOutput = out
                }
            }
        }

        if successCount > 0 {
            let savedPct = totalOrig > 0 ? max(1, Int(round(Double(totalOrig - totalNew) / Double(totalOrig) * 100.0))) : 0
            return (successCount, lastOutput, "✓ -\(savedPct) %")
        } else if alreadyOptimalCount > 0 {
            return (0, nil, L10n.t("Déjà léger !", "Already optimal!"))
        }
        return (0, nil, L10n.t("Format non supporté", "Unsupported format"))
    }

    private func compressImage(url: URL, level: CompressionLevel) -> URL? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let cgImage: CGImage?
        if let maxPx = level.maxImagePixels {
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPx,
                kCGImageSourceCreateThumbnailWithTransform: true
            ]
            cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary)
                ?? CGImageSourceCreateImageAtIndex(source, 0, nil)
        } else {
            cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        }
        guard let img = cgImage else { return nil }

        let baseName = url.deletingPathExtension().lastPathComponent
        let folder = url.deletingLastPathComponent()

        // Try HEIC first (best compression on Apple Silicon) and fallback to JPEG
        let heicURL = uniqueURL(in: folder, baseName: "\(baseName)_compresse", ext: "heic")
        if let dest = CGImageDestinationCreateWithURL(heicURL as CFURL, UTType.heic.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, [kCGImageDestinationLossyCompressionQuality: level.imageQuality] as CFDictionary)
            if CGImageDestinationFinalize(dest) { return heicURL }
        }
        let jpgURL = uniqueURL(in: folder, baseName: "\(baseName)_compresse", ext: "jpg")
        if let dest = CGImageDestinationCreateWithURL(jpgURL as CFURL, UTType.jpeg.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, [kCGImageDestinationLossyCompressionQuality: level.imageQuality] as CFDictionary)
            if CGImageDestinationFinalize(dest) { return jpgURL }
        }
        return nil
    }

    private func compressVideo(url: URL, level: CompressionLevel) async -> URL? {
        let asset = AVURLAsset(url: url)
        guard let videoTrack = (try? await asset.loadTracks(withMediaType: .video))?.first else {
            return nil
        }
        let audioTrack = (try? await asset.loadTracks(withMediaType: .audio))?.first

        let naturalSize = (try? await videoTrack.load(.naturalSize)) ?? CGSize(width: 1920, height: 1080)
        let preferredTransform = (try? await videoTrack.load(.preferredTransform)) ?? .identity
        let sourceBitrate = Double((try? await videoTrack.load(.estimatedDataRate)) ?? 0)
        let nominalFPS = Double((try? await videoTrack.load(.nominalFrameRate)) ?? 30)

        let maxDim = level.videoMaxDimension
        let longest = max(naturalSize.width, naturalSize.height)
        let scale = longest > maxDim ? (maxDim / longest) : 1.0
        // HEVC requires even dimensions
        let outW = max(2, (Int((naturalSize.width * scale).rounded()) / 2) * 2)
        let outH = max(2, (Int((naturalSize.height * scale).rounded()) / 2) * 2)

        let proportional = sourceBitrate > 0 ? sourceBitrate * level.videoBitrateRatio : Double(level.videoBitrateCap)
        let targetBitrate = max(level.videoMinBitrate, min(level.videoBitrateCap, Int(proportional)))
        let keyframeInterval = max(30, Int(nominalFPS.rounded()) * 2)

        let baseName = url.deletingPathExtension().lastPathComponent
        let folder = url.deletingLastPathComponent()
        let outURL = uniqueURL(in: folder, baseName: "\(baseName)_compresse", ext: "mp4")

        return await transcodeHEVC(
            asset: asset,
            videoTrack: videoTrack,
            audioTrack: audioTrack,
            outURL: outURL,
            width: outW,
            height: outH,
            transform: preferredTransform,
            videoBitrate: targetBitrate,
            keyframeInterval: keyframeInterval,
            audioBitrate: level.audioBitrate
        )
    }

    private func transcodeHEVC(
        asset: AVURLAsset,
        videoTrack: AVAssetTrack,
        audioTrack: AVAssetTrack?,
        outURL: URL,
        width: Int,
        height: Int,
        transform: CGAffineTransform,
        videoBitrate: Int,
        keyframeInterval: Int,
        audioBitrate: Int
    ) async -> URL? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                guard let reader = try? AVAssetReader(asset: asset),
                      let writer = try? AVAssetWriter(outputURL: outURL, fileType: .mp4) else {
                    continuation.resume(returning: nil)
                    return
                }
                writer.shouldOptimizeForNetworkUse = true

                let videoReadSettings: [String: Any] = [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
                ]
                let videoOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: videoReadSettings)
                videoOutput.alwaysCopiesSampleData = false

                let videoWriteSettings: [String: Any] = [
                    AVVideoCodecKey: AVVideoCodecType.hevc,
                    AVVideoWidthKey: width,
                    AVVideoHeightKey: height,
                    AVVideoScalingModeKey: AVVideoScalingModeResizeAspect,
                    AVVideoCompressionPropertiesKey: [
                        AVVideoAverageBitRateKey: videoBitrate,
                        AVVideoMaxKeyFrameIntervalKey: keyframeInterval
                    ]
                ]
                let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoWriteSettings)
                videoInput.expectsMediaDataInRealTime = false
                videoInput.transform = transform

                guard reader.canAdd(videoOutput), writer.canAdd(videoInput) else {
                    continuation.resume(returning: nil)
                    return
                }
                reader.add(videoOutput)
                writer.add(videoInput)

                var audioOutput: AVAssetReaderTrackOutput?
                var audioInput: AVAssetWriterInput?
                if let aTrack = audioTrack {
                    let aRead = AVAssetReaderTrackOutput(
                        track: aTrack,
                        outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM]
                    )
                    aRead.alwaysCopiesSampleData = false
                    let aWrite = AVAssetWriterInput(
                        mediaType: .audio,
                        outputSettings: [
                            AVFormatIDKey: kAudioFormatMPEG4AAC,
                            AVEncoderBitRateKey: audioBitrate,
                            AVNumberOfChannelsKey: 2,
                            AVSampleRateKey: 44100
                        ]
                    )
                    aWrite.expectsMediaDataInRealTime = false
                    if reader.canAdd(aRead) && writer.canAdd(aWrite) {
                        reader.add(aRead)
                        writer.add(aWrite)
                        audioOutput = aRead
                        audioInput = aWrite
                    }
                }

                guard reader.startReading(), writer.startWriting() else {
                    try? FileManager.default.removeItem(at: outURL)
                    continuation.resume(returning: nil)
                    return
                }
                writer.startSession(atSourceTime: .zero)

                let group = DispatchGroup()

                group.enter()
                let videoQueue = DispatchQueue(label: "com.notchhub.compress.video")
                videoInput.requestMediaDataWhenReady(on: videoQueue) {
                    while videoInput.isReadyForMoreMediaData {
                        if let sample = videoOutput.copyNextSampleBuffer() {
                            if !videoInput.append(sample) {
                                reader.cancelReading()
                                videoInput.markAsFinished()
                                group.leave()
                                return
                            }
                        } else {
                            videoInput.markAsFinished()
                            group.leave()
                            return
                        }
                    }
                }

                if let aOut = audioOutput, let aIn = audioInput {
                    group.enter()
                    let audioQueue = DispatchQueue(label: "com.notchhub.compress.audio")
                    aIn.requestMediaDataWhenReady(on: audioQueue) {
                        while aIn.isReadyForMoreMediaData {
                            if let sample = aOut.copyNextSampleBuffer() {
                                if !aIn.append(sample) {
                                    aIn.markAsFinished()
                                    group.leave()
                                    return
                                }
                            } else {
                                aIn.markAsFinished()
                                group.leave()
                                return
                            }
                        }
                    }
                }

                group.notify(queue: DispatchQueue.global(qos: .userInitiated)) {
                    writer.finishWriting {
                        if writer.status == .completed && FileManager.default.fileExists(atPath: outURL.path) {
                            continuation.resume(returning: outURL)
                        } else {
                            try? FileManager.default.removeItem(at: outURL)
                            continuation.resume(returning: nil)
                        }
                    }
                }
            }
        }
    }

    private func compressPDF(url: URL, level: CompressionLevel) -> URL? {
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else { return nil }
        let baseName = url.deletingPathExtension().lastPathComponent
        let folder = url.deletingLastPathComponent()
        let outURL = uniqueURL(in: folder, baseName: "\(baseName)_compresse", ext: "pdf")
        let newDoc = PDFDocument()
        let scale = level.pdfScale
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
            CGImageDestinationAddImage(dest, cgImg, [kCGImageDestinationLossyCompressionQuality: level.imageQuality] as CFDictionary)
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

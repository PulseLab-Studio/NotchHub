import AppKit
import Foundation
import ServiceManagement
import SwiftUI

enum IslandTab: String, CaseIterable, Identifiable {
    case browser
    case tray
    case clipboard
    case chrono

    var id: String { rawValue }

    var title: String {
        switch self {
        case .browser: return L10n.t("Média", "Media")
        case .tray: return L10n.t("Dépôt", "Shelf")
        case .clipboard: return L10n.t("Copiés", "History")
        case .chrono: return L10n.t("Chrono", "Timer")
        }
    }

    var sfSymbol: String {
        switch self {
        case .browser: return "globe"
        case .tray: return "tray.and.arrow.down.fill"
        case .clipboard: return "doc.on.clipboard"
        case .chrono: return "timer"
        }
    }
}

enum PomodoroPhase: String, CaseIterable, Identifiable {
    case focus
    case shortBreak
    case longBreak

    var id: String { rawValue }

    var label: String {
        switch self {
        case .focus: return "Focus"
        case .shortBreak: return L10n.t("Pause", "Break")
        case .longBreak: return L10n.t("Pause longue", "Long Break")
        }
    }

    var durationMinutes: Int {
        switch self {
        case .focus: return 25
        case .shortBreak: return 5
        case .longBreak: return 15
        }
    }

    var sfSymbol: String {
        switch self {
        case .focus: return "flame.fill"
        case .shortBreak: return "cup.and.saucer.fill"
        case .longBreak: return "sparkles"
        }
    }
}

struct DroppedFileItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL

    var name: String { url.lastPathComponent }
    var icon: NSImage { NSWorkspace.shared.icon(forFile: url.path) }
}

enum ClipboardEntryKind {
    case text(String)
    case image(url: URL, title: String)
}

struct ClipboardEntry: Identifiable {
    let id = UUID()
    let kind: ClipboardEntryKind
    let date: Date
    let thumbnail: NSImage?
}

enum HistoryDisplayMode: String, CaseIterable, Identifiable {
    case island = "Îlot"
    case floating = "Liste"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .island: return L10n.t("Îlot", "Notch")
        case .floating: return L10n.t("Liste", "Stack")
        }
    }
}

enum HistoryScreenEdge: String, CaseIterable, Identifiable {
    case left = "Gauche"
    case right = "Droite"
    case top = "Haut"
    case bottom = "Bas"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .left: return L10n.t("Gauche", "Left")
        case .right: return L10n.t("Droite", "Right")
        case .top: return L10n.t("Haut", "Top")
        case .bottom: return L10n.t("Bas", "Bottom")
        }
    }
}

@MainActor
final class DynamicIslandViewModel: ObservableObject {
    @Published var isExpanded: Bool = false
    @Published var isDragHovering: Bool = false
    @Published var selectedTab: IslandTab = .browser
    @Published var showingSettings: Bool = false

    // Browser Media State
    @Published var browserMedia: BrowserMediaInfo?
    @Published var playlistItems: [PlaylistTrackItem] = []
    @Published var showingPlaylist: Bool = false

    // Drop Zone, AirDrop & Converter State
    @Published var droppedFiles: [DroppedFileItem] = []
    @Published var isAirDropHovering: Bool = false
    @Published var isConvertHovering: Bool = false
    @Published var isConverting: Bool = false
    @Published var convertStatusText: String?

    @Published var isCompressHovering: Bool = false
    @Published var isCompressing: Bool = false
    @Published var compressStatusText: String?
    @Published var compressionLevel: CompressionLevel {
        didSet { UserDefaults.standard.set(compressionLevel.rawValue, forKey: "di.compress.level") }
    }

    @Published var targetImageFormat: ImageTargetFormat {
        didSet { UserDefaults.standard.set(targetImageFormat.rawValue, forKey: "di.convert.imageFormat") }
    }
    @Published var targetVideoFormat: VideoTargetFormat {
        didSet { UserDefaults.standard.set(targetVideoFormat.rawValue, forKey: "di.convert.videoFormat") }
    }
    @Published var targetPDFFormat: PDFTargetFormat {
        didSet { UserDefaults.standard.set(targetPDFFormat.rawValue, forKey: "di.convert.pdfFormat") }
    }
    private let mediaConverter = IslandMediaConverter()

    // Clipboard Vault & Vision OCR
    @Published var clipboardEntries: [ClipboardEntry] = []
    @Published var selectedClipIDs: Set<UUID> = []
    @Published var copiedFlashID: UUID?
    private var lastPasteboardChangeCount: Int = NSPasteboard.general.changeCount
    private var seenScreenshotPaths: Set<String> = []
    private var clipboardTimer: Timer?
    private var previewPanel: NSPanel?
    private var previewDelayTask: Task<Void, Never>?

    @Published var isOCRHovering: Bool = false
    @Published var isRunningOCR: Bool = false
    @Published var ocrStatusText: String?
    private let visionOCR = IslandVisionOCR()

    // Module On/Off Toggles (persisted in UserDefaults)
    @Published var enableShelf: Bool {
        didSet { UserDefaults.standard.set(enableShelf, forKey: "di.mod.shelf"); ensureValidSelectedTab() }
    }
    @Published var enableAirDrop: Bool {
        didSet { UserDefaults.standard.set(enableAirDrop, forKey: "di.mod.airdrop"); ensureValidSelectedTab() }
    }
    @Published var enableConverter: Bool {
        didSet { UserDefaults.standard.set(enableConverter, forKey: "di.mod.converter"); ensureValidSelectedTab() }
    }
    @Published var enableCompressor: Bool {
        didSet { UserDefaults.standard.set(enableCompressor, forKey: "di.mod.compressor"); ensureValidSelectedTab() }
    }
    @Published var enableOCR: Bool {
        didSet { UserDefaults.standard.set(enableOCR, forKey: "di.mod.ocr"); ensureValidSelectedTab() }
    }
    @Published var enableClipboard: Bool {
        didSet {
            UserDefaults.standard.set(enableClipboard, forKey: "di.mod.clipboard")
            ensureValidSelectedTab()
            syncFloatingHistoryPanel()
        }
    }
    @Published var enableChrono: Bool {
        didSet { UserDefaults.standard.set(enableChrono, forKey: "di.mod.chrono"); ensureValidSelectedTab() }
    }

    // Floating History List Mode & Position
    @Published var historyDisplayMode: HistoryDisplayMode {
        didSet {
            UserDefaults.standard.set(historyDisplayMode.rawValue, forKey: "di.history.mode")
            syncFloatingHistoryPanel()
        }
    }
    @Published var historyScreenEdge: HistoryScreenEdge {
        didSet {
            UserDefaults.standard.set(historyScreenEdge.rawValue, forKey: "di.history.edge")
            syncFloatingHistoryPanel(peekBriefly: true)
        }
    }
    @Published var historyShortcut: CustomShortcut? {
        didSet {
            if let shortcut = historyShortcut, let data = try? JSONEncoder().encode(shortcut) {
                UserDefaults.standard.set(data, forKey: "di.history.customShortcut")
            } else {
                UserDefaults.standard.removeObject(forKey: "di.history.customShortcut")
            }
        }
    }
    @Published var isRecordingHistoryShortcut: Bool = false
    @Published var isFloatingHistoryVisible: Bool = false
    private var floatingHistoryController: FloatingHistoryPanelController?
    private var settingsWindowController: DynamicIslandSettingsWindowController?
    private var onboardingWindowController: OnboardingWindowController?

    func openOnboardingWindow() {
        isExpanded = false
        if onboardingWindowController == nil {
            onboardingWindowController = OnboardingWindowController(viewModel: self)
        }
        onboardingWindowController?.show()
    }

    func openSettingsWindow() {
        showingSettings = false
        isExpanded = false
        if settingsWindowController == nil {
            settingsWindowController = DynamicIslandSettingsWindowController(viewModel: self)
        }
        settingsWindowController?.show()
    }

    var visibleTabs: [IslandTab] {
        var tabs: [IslandTab] = [.browser]
        if enableShelf || enableAirDrop || enableConverter || enableCompressor || enableOCR {
            tabs.append(.tray)
        }
        if enableClipboard {
            tabs.append(.clipboard)
        }
        if enableChrono {
            tabs.append(.chrono)
        }
        return tabs
    }

    private func ensureValidSelectedTab() {
        if !visibleTabs.contains(selectedTab) {
            selectedTab = visibleTabs.first ?? .browser
        }
    }

    func syncFloatingHistoryPanel(peekBriefly: Bool = false) {
        if enableClipboard && historyDisplayMode == .floating {
            if floatingHistoryController == nil {
                floatingHistoryController = FloatingHistoryPanelController(viewModel: self)
            }
            floatingHistoryController?.updatePosition(edge: historyScreenEdge)
            floatingHistoryController?.startMonitoring()
            if peekBriefly {
                floatingHistoryController?.peek(duration: 2.5)
            }
        } else {
            floatingHistoryController?.stopMonitoring()
        }
    }

    func peekFloatingHistory() {
        floatingHistoryController?.peek(duration: 3.2)
    }

    // Pomodoro State (customizable durations persisted in UserDefaults)
    @Published var focusMinutes: Int {
        didSet {
            let clamped = max(1, min(90, focusMinutes))
            if clamped != focusMinutes { focusMinutes = clamped; return }
            UserDefaults.standard.set(focusMinutes, forKey: "di.pomodoro.focus")
            if pomodoroPhase == .focus && !isTimerRunning {
                timerRemainingSeconds = focusMinutes * 60
            }
        }
    }
    @Published var shortBreakMinutes: Int {
        didSet {
            let clamped = max(1, min(45, shortBreakMinutes))
            if clamped != shortBreakMinutes { shortBreakMinutes = clamped; return }
            UserDefaults.standard.set(shortBreakMinutes, forKey: "di.pomodoro.shortBreak")
            if pomodoroPhase == .shortBreak && !isTimerRunning {
                timerRemainingSeconds = shortBreakMinutes * 60
            }
        }
    }
    @Published var longBreakMinutes: Int {
        didSet {
            let clamped = max(5, min(60, longBreakMinutes))
            if clamped != longBreakMinutes { longBreakMinutes = clamped; return }
            UserDefaults.standard.set(longBreakMinutes, forKey: "di.pomodoro.longBreak")
            if pomodoroPhase == .longBreak && !isTimerRunning {
                timerRemainingSeconds = longBreakMinutes * 60
            }
        }
    }

    @Published var pomodoroPhase: PomodoroPhase = .focus
    @Published var completedPomodoros: Int = 0
    @Published var timerRemainingSeconds: Int = 25 * 60
    @Published var isTimerRunning: Bool = false

    func durationMinutes(for phase: PomodoroPhase) -> Int {
        switch phase {
        case .focus: return focusMinutes
        case .shortBreak: return shortBreakMinutes
        case .longBreak: return longBreakMinutes
        }
    }

    // Independent Simple Timer State
    @Published var quickTimerSeconds: Int = 0
    @Published var isQuickTimerRunning: Bool = false

    // System
    @Published var launchAtLogin: Bool = (SMAppService.mainApp.status == .enabled)

    private let browserController = BrowserMediaController()
    private var mediaPollTimer: Timer?
    private var countdownTimer: Timer?
    private var quickTimer: Timer?
    private var collapseTask: Task<Void, Never>?

    var hasCompactActivity: Bool {
        (browserMedia?.isPlaying == true) || isTimerRunning || isQuickTimerRunning || !droppedFiles.isEmpty
    }

    var formattedTimer: String {
        let m = timerRemainingSeconds / 60
        let s = timerRemainingSeconds % 60
        return String(format: "%02d:%02d", m, s)
    }

    var formattedQuickTimer: String {
        let m = quickTimerSeconds / 60
        let s = quickTimerSeconds % 60
        return String(format: "%02d:%02d", m, s)
    }

    init() {
        let defaults = UserDefaults.standard
        let f = defaults.integer(forKey: "di.pomodoro.focus")
        let s = defaults.integer(forKey: "di.pomodoro.shortBreak")
        let l = defaults.integer(forKey: "di.pomodoro.longBreak")
        let resolvedFocus = f > 0 ? f : 25
        self.focusMinutes = resolvedFocus
        self.shortBreakMinutes = s > 0 ? s : 5
        self.longBreakMinutes = l > 0 ? l : 15
        self.timerRemainingSeconds = resolvedFocus * 60

        if let rawImg = defaults.string(forKey: "di.convert.imageFormat"),
           let savedImg = ImageTargetFormat(rawValue: rawImg) {
            self.targetImageFormat = savedImg
        } else {
            self.targetImageFormat = .heic
        }

        if let rawVid = defaults.string(forKey: "di.convert.videoFormat"),
           let savedVid = VideoTargetFormat(rawValue: rawVid) {
            self.targetVideoFormat = savedVid
        } else {
            self.targetVideoFormat = .mp4Hevc
        }

        if let rawPDF = defaults.string(forKey: "di.convert.pdfFormat"),
           let savedPDF = PDFTargetFormat(rawValue: rawPDF) {
            self.targetPDFFormat = savedPDF
        } else {
            self.targetPDFFormat = .png
        }

        self.enableShelf = defaults.object(forKey: "di.mod.shelf") as? Bool ?? true
        self.enableAirDrop = defaults.object(forKey: "di.mod.airdrop") as? Bool ?? true
        self.enableConverter = defaults.object(forKey: "di.mod.converter") as? Bool ?? false
        self.enableCompressor = defaults.object(forKey: "di.mod.compressor") as? Bool ?? true
        if let rawLvl = defaults.string(forKey: "di.compress.level"),
           let savedLvl = CompressionLevel(rawValue: rawLvl) {
            self.compressionLevel = savedLvl
        } else {
            self.compressionLevel = .balanced
        }
        self.enableOCR = defaults.object(forKey: "di.mod.ocr") as? Bool ?? true
        self.enableClipboard = defaults.object(forKey: "di.mod.clipboard") as? Bool ?? true
        self.enableChrono = defaults.object(forKey: "di.mod.chrono") as? Bool ?? true

        if let rawMode = defaults.string(forKey: "di.history.mode"),
           let savedMode = HistoryDisplayMode(rawValue: rawMode) {
            self.historyDisplayMode = savedMode
        } else {
            self.historyDisplayMode = .island
        }

        if let rawEdge = defaults.string(forKey: "di.history.edge"),
           let savedEdge = HistoryScreenEdge(rawValue: rawEdge) {
            self.historyScreenEdge = savedEdge
        } else {
            self.historyScreenEdge = .right
        }

        if let data = defaults.data(forKey: "di.history.customShortcut"),
           let saved = try? JSONDecoder().decode(CustomShortcut.self, from: data) {
            self.historyShortcut = saved
        } else {
            self.historyShortcut = .defaultCtrlG
        }

        startMediaPolling()
        refreshBrowserMedia()
        startClipboardPolling()
        syncFloatingHistoryPanel()

        if !defaults.bool(forKey: "di.onboarding.completed") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                self?.openOnboardingWindow()
            }
        }
    }

    // MARK: - Clipboard Vault & Vision OCR

    private func startClipboardPolling() {
        seedExistingScreenshots()
        checkClipboard()
        let t = Timer(timeInterval: 0.6, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkClipboard()
                self?.checkNewScreenshots()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        clipboardTimer = t
    }

    private var watchedScreenshotDirectories: [URL] {
        let desktop = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
        var dirs: [URL] = [screenshotsVaultURL, desktop]
        if let custom = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location") {
            let expanded = URL(fileURLWithPath: (custom as NSString).expandingTildeInPath)
            if !dirs.contains(where: { $0.standardizedFileURL == expanded.standardizedFileURL }) {
                dirs.append(expanded)
            }
        }
        return dirs
    }

    private func seedExistingScreenshots() {
        let fm = FileManager.default
        let imageExts: Set<String> = ["png", "jpg", "jpeg", "heic"]
        for dir in watchedScreenshotDirectories {
            guard let urls = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles]) else { continue }
            for url in urls {
                seenScreenshotPaths.insert(url.path)
            }
        }
        // Preload up to 8 most recent screenshots already in the vault so history persists across restarts
        if let vaultFiles = try? fm.contentsOfDirectory(at: screenshotsVaultURL, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles]) {
            let sorted = vaultFiles
                .filter { imageExts.contains($0.pathExtension.lowercased()) }
                .sorted {
                    let d1 = (try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                    let d2 = (try? $1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                    return d1 > d2
                }
            for url in sorted.prefix(8) {
                if let img = NSImage(contentsOf: url) {
                    clipboardEntries.append(ClipboardEntry(kind: .image(url: url, title: url.lastPathComponent), date: Date(), thumbnail: img))
                }
            }
        }
    }

    var screenshotsVaultURL: URL {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/NotchHub/Screenshots", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func openScreenshotsFolder() {
        NSWorkspace.shared.open(screenshotsVaultURL)
    }

    private func checkNewScreenshots() {
        let fm = FileManager.default
        let imageExts: Set<String> = ["png", "jpg", "jpeg", "heic"]
        let vaultDir = screenshotsVaultURL

        for dir in watchedScreenshotDirectories {
            guard let urls = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.creationDateKey, .fileSizeKey], options: [.skipsHiddenFiles]) else { continue }
            for url in urls where !seenScreenshotPaths.contains(url.path) {
                let ext = url.pathExtension.lowercased()
                let name = url.lastPathComponent
                let normalized = name.precomposedStringWithCanonicalMapping.lowercased()
                guard imageExts.contains(ext),
                      (dir.standardizedFileURL == vaultDir.standardizedFileURL
                       || normalized.hasPrefix("capture")
                       || normalized.hasPrefix("screenshot")
                       || normalized.contains("écran")) else {
                    seenScreenshotPaths.insert(url.path)
                    continue
                }

                // Wait until file is non-empty and readable before grabbing it
                guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize), size > 0,
                      let loadedImg = NSImage(contentsOf: url) else {
                    continue
                }

                seenScreenshotPaths.insert(url.path)

                let finalURL: URL
                if dir.standardizedFileURL == vaultDir.standardizedFileURL {
                    finalURL = url
                } else {
                    let destURL = vaultDir.appendingPathComponent(name)
                    try? fm.removeItem(at: destURL)
                    if (try? fm.moveItem(at: url, to: destURL)) != nil {
                        finalURL = destURL
                        seenScreenshotPaths.insert(destURL.path)
                    } else {
                        finalURL = url
                    }
                }

                let entry = ClipboardEntry(kind: .image(url: finalURL, title: name), date: Date(), thumbnail: loadedImg)
                clipboardEntries.insert(entry, at: 0)
                if clipboardEntries.count > 24 {
                    clipboardEntries = Array(clipboardEntries.prefix(24))
                }
                peekFloatingHistory()
            }
        }
    }

    private func checkClipboard() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastPasteboardChangeCount else { return }
        lastPasteboardChangeCount = pb.changeCount

        // Check for copied/captured image first — save directly in screenshotsVaultURL so it persists & is drag-droppable
        if let img = NSImage(pasteboard: pb),
           let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let pngData = rep.representation(using: .png, properties: [:]) {
            let fmt = DateFormatter()
            fmt.dateFormat = "yyyy-MM-dd_HH-mm-ss"
            let filename = "Capture_\(fmt.string(from: Date()))_\(UUID().uuidString.prefix(4)).png"
            let fileURL = screenshotsVaultURL.appendingPathComponent(filename)
            if (try? pngData.write(to: fileURL)) != nil {
                seenScreenshotPaths.insert(fileURL.path)
                let entry = ClipboardEntry(kind: .image(url: fileURL, title: "Capture"), date: Date(), thumbnail: img)
                clipboardEntries.insert(entry, at: 0)
                if clipboardEntries.count > 24 {
                    clipboardEntries = Array(clipboardEntries.prefix(24))
                }
                peekFloatingHistory()
                return
            }
        }

        // Otherwise check for text
        guard let str = pb.string(forType: .string) else { return }
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        clipboardEntries.removeAll {
            if case .text(let existing) = $0.kind { return existing == trimmed }
            return false
        }
        clipboardEntries.insert(ClipboardEntry(kind: .text(trimmed), date: Date(), thumbnail: nil), at: 0)
        if clipboardEntries.count > 24 {
            clipboardEntries = Array(clipboardEntries.prefix(24))
        }
        peekFloatingHistory()
    }

    func copyEntry(_ entry: ClipboardEntry) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch entry.kind {
        case .text(let str):
            pb.setString(str, forType: .string)
        case .image(let url, _):
            if let img = entry.thumbnail ?? NSImage(contentsOf: url) {
                pb.writeObjects([img])
            }
        }
        lastPasteboardChangeCount = pb.changeCount
        copiedFlashID = entry.id
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if self.copiedFlashID == entry.id {
                self.copiedFlashID = nil
            }
        }
    }

    func toggleSelection(_ entry: ClipboardEntry) {
        if selectedClipIDs.contains(entry.id) {
            selectedClipIDs.remove(entry.id)
        } else {
            selectedClipIDs.insert(entry.id)
        }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    func clearSelection() {
        selectedClipIDs.removeAll()
    }

    func dragURLsFor(entry: ClipboardEntry, fallbackURL: URL) -> [URL] {
        if selectedClipIDs.contains(entry.id) && selectedClipIDs.count > 1 {
            let urls: [URL] = clipboardEntries.compactMap { item in
                guard selectedClipIDs.contains(item.id) else { return nil }
                if case .image(let u, _) = item.kind { return u }
                return nil
            }
            return urls.isEmpty ? [fallbackURL] : urls
        }
        return [fallbackURL]
    }

    func removeClipboardEntry(_ entry: ClipboardEntry) {
        hideHoverPreview()
        selectedClipIDs.remove(entry.id)
        clipboardEntries.removeAll { $0.id == entry.id }
    }

    func clearClipboardHistory() {
        hideHoverPreview()
        selectedClipIDs.removeAll()
        clipboardEntries.removeAll()
    }

    func scheduleHoverPreview(for entry: ClipboardEntry) {
        previewDelayTask?.cancel()
        previewDelayTask = Task {
            try? await Task.sleep(nanoseconds: 420_000_000)
            guard !Task.isCancelled else { return }
            switch entry.kind {
            case .image(let url, _):
                if let img = entry.thumbnail ?? NSImage(contentsOf: url) {
                    self.showHoverPreview(image: img)
                }
            case .text(let str):
                self.showHoverPreview(text: str)
            }
        }
    }

    private func showHoverPreview(text: String) {
        guard let screen = NSScreen.main else { return }
        let w: CGFloat = min(540, screen.visibleFrame.width * 0.46)
        let h: CGFloat = min(340, max(130, CGFloat(text.count / 45 + 3) * 24))
        let originX = screen.visibleFrame.midX - w / 2
        let originY = screen.visibleFrame.midY - h / 2
        let rect = NSRect(x: originX, y: originY, width: w, height: h)

        if previewPanel == nil {
            let panel = NSPanel(
                contentRect: rect,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.level = .floating
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            previewPanel = panel
        }

        guard let panel = previewPanel else { return }
        panel.setFrame(rect, display: true)
        let isLink = text.hasPrefix("http://") || text.hasPrefix("https://")
        let view = VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: isLink ? "link" : "doc.text.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(red: 0.30, green: 0.64, blue: 1.0))
                Text(isLink ? L10n.t("Lien copié", "Copied Link") : L10n.t("Texte copié", "Copied Text"))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                Text(L10n.t("\(text.count) car.", "\(text.count) chars"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
            }
            Text(text)
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(.white)
                .lineLimit(12)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(width: w, height: h, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(red: 0.08, green: 0.08, blue: 0.10).opacity(0.96))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
        )
        panel.contentView = NSHostingView(rootView: view)
        panel.orderFront(nil)
    }

    func hideHoverPreview() {
        previewDelayTask?.cancel()
        previewDelayTask = nil
        previewPanel?.orderOut(nil)
    }

    private func showHoverPreview(image: NSImage) {
        guard let screen = NSScreen.main else { return }
        let maxW: CGFloat = min(680, screen.visibleFrame.width * 0.56)
        let maxH: CGFloat = min(440, screen.visibleFrame.height * 0.54)
        let imgSize = image.size
        let aspect = (imgSize.height > 0) ? (imgSize.width / imgSize.height) : 1.6
        var w = maxW
        var h = w / aspect
        if h > maxH {
            h = maxH
            w = h * aspect
        }

        let originX = screen.visibleFrame.midX - w / 2
        let originY = screen.visibleFrame.midY - h / 2
        let rect = NSRect(x: originX, y: originY, width: w, height: h)

        if previewPanel == nil {
            let panel = NSPanel(
                contentRect: rect,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.level = .floating
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            previewPanel = panel
        }

        guard let panel = previewPanel else { return }
        panel.setFrame(rect, display: true)
        let view = Image(nsImage: image)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: w, height: h)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
            )
        panel.contentView = NSHostingView(rootView: view)
        panel.orderFront(nil)
    }

    func runOCR(on urls: [URL]) {
        guard let first = urls.first, !isRunningOCR else { return }
        isRunningOCR = true
        ocrStatusText = "OCR…"
        let ocr = visionOCR
        Task {
            let text = await ocr.extractText(from: first)
            self.isRunningOCR = false
            if let text, !text.isEmpty {
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setString(text, forType: .string)
                self.lastPasteboardChangeCount = pb.changeCount
                self.clipboardEntries.insert(ClipboardEntry(kind: .text(text), date: Date(), thumbnail: nil), at: 0)
                self.ocrStatusText = L10n.t("✓ Copié !", "✓ Copied!")
                NSSound(named: "Glass")?.play()
            } else {
                self.ocrStatusText = L10n.t("Aucun texte", "No text found")
            }
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            self.ocrStatusText = nil
        }
    }

    func pickAndRunOCR() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = L10n.t("Extraire texte", "Extract Text")
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK {
            runOCR(on: panel.urls)
        }
    }

    // MARK: - Media Converter

    func convertDroppedFiles(_ urls: [URL]) {
        guard !urls.isEmpty, !isConverting else { return }
        isConverting = true
        convertStatusText = L10n.t("Conversion…", "Converting…")
        let imgFmt = targetImageFormat
        let vidFmt = targetVideoFormat
        let pdfFmt = targetPDFFormat
        let converter = mediaConverter
        Task {
            let result = await converter.convert(urls: urls, imageFormat: imgFmt, videoFormat: vidFmt, pdfFormat: pdfFmt)
            self.isConverting = false
            self.convertStatusText = result.summary
            if let out = result.lastURL {
                NSWorkspace.shared.activateFileViewerSelecting([out])
            }
            NSSound(named: "Glass")?.play()
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if self.convertStatusText == result.summary {
                self.convertStatusText = nil
            }
        }
    }

    func pickAndConvertFiles() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.prompt = L10n.t("Convertir", "Convert")
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK {
            convertDroppedFiles(panel.urls)
        }
    }

    func compressDroppedFiles(_ urls: [URL]) {
        guard !urls.isEmpty, !isCompressing else { return }
        isCompressing = true
        compressStatusText = L10n.t("Compression…", "Compressing…")
        let lvl = compressionLevel
        let converter = mediaConverter
        Task {
            let result = await converter.compress(urls: urls, level: lvl)
            self.isCompressing = false
            self.compressStatusText = result.summary
            if let out = result.lastURL {
                NSWorkspace.shared.activateFileViewerSelecting([out])
            }
            NSSound(named: "Glass")?.play()
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if self.compressStatusText == result.summary {
                self.compressStatusText = nil
            }
        }
    }

    func pickAndCompressFiles() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.prompt = L10n.t("Compresser", "Compress")
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK {
            compressDroppedFiles(panel.urls)
        }
    }

    // MARK: - Expand / Collapse

    func expand() {
        collapseTask?.cancel()
        collapseTask = nil
        if !isExpanded {
            isExpanded = true
            refreshBrowserMedia()
        }
    }

    func scheduleCollapse(delay: Double = 0.35) {
        collapseTask?.cancel()
        collapseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            if !self.isDragHovering && !self.isAirDropHovering {
                self.isExpanded = false
                // Reset sub-states only after collapse completes to avoid double-animation flicker
                try? await Task.sleep(nanoseconds: 280_000_000)
                if !self.isExpanded {
                    self.showingSettings = false
                    self.showingPlaylist = false
                }
            }
        }
    }

    func cancelScheduledCollapse() {
        collapseTask?.cancel()
        collapseTask = nil
    }

    // MARK: - Browser Media Control

    func refreshBrowserMedia() {
        Task.detached(priority: .utility) { [browserController] in
            let info = browserController.fetchActiveBrowserMedia()
            let playlist: [PlaylistTrackItem] = info.map { browserController.fetchPlaylistItems(for: $0) } ?? []
            await MainActor.run { [weak self] in
                self?.browserMedia = info
                self?.playlistItems = playlist
            }
        }
    }

    func sendBrowserAction(_ action: BrowserControlAction) {
        guard let info = browserMedia else { return }
        Task.detached(priority: .userInitiated) { [browserController] in
            browserController.perform(action, on: info)
            try? await Task.sleep(nanoseconds: 350_000_000)
            let updated = browserController.fetchActiveBrowserMedia()
            let playlist: [PlaylistTrackItem] = updated.map { browserController.fetchPlaylistItems(for: $0) } ?? []
            await MainActor.run { [weak self] in
                self?.browserMedia = updated
                self?.playlistItems = playlist
            }
        }
    }

    private func startMediaPolling() {
        mediaPollTimer?.invalidate()
        let t = Timer(timeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshBrowserMedia()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        mediaPollTimer = t
    }

    // MARK: - Drop Zone

    func addDroppedURLs(_ urls: [URL]) {
        for url in urls {
            if !droppedFiles.contains(where: { $0.url == url }) {
                droppedFiles.insert(DroppedFileItem(url: url), at: 0)
            }
        }
        selectedTab = .tray
        expand()
    }

    func removeDroppedFile(_ item: DroppedFileItem) {
        droppedFiles.removeAll { $0.id == item.id }
    }

    func clearDroppedFiles() {
        droppedFiles.removeAll()
    }

    func openDroppedFile(_ item: DroppedFileItem) {
        NSWorkspace.shared.open(item.url)
    }

    func revealDroppedFile(_ item: DroppedFileItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    // MARK: - AirDrop Express

    func sendViaAirDrop(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        guard let airDrop = NSSharingService(named: .sendViaAirDrop) else { return }
        NSApp.activate(ignoringOtherApps: true)
        airDrop.perform(withItems: urls)
    }

    func pickAndSendViaAirDrop() {
        let panel = NSOpenPanel()
        panel.title = L10n.t("Choisir un ou plusieurs fichiers à envoyer par AirDrop", "Choose files to send via AirDrop")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            sendViaAirDrop(panel.urls)
        }
    }

    // MARK: - Pomodoro Engine

    func selectPomodoroPhase(_ phase: PomodoroPhase, autoStart: Bool = false) {
        pomodoroPhase = phase
        timerRemainingSeconds = durationMinutes(for: phase) * 60
        countdownTimer?.invalidate()
        countdownTimer = nil
        isTimerRunning = false
        if autoStart {
            toggleTimerPause()
        }
    }

    func skipToNextPomodoroPhase() {
        let next: PomodoroPhase
        if pomodoroPhase == .focus {
            completedPomodoros += 1
            next = (completedPomodoros % 4 == 0) ? .longBreak : .shortBreak
        } else {
            next = .focus
        }
        selectPomodoroPhase(next, autoStart: false)
    }

    func toggleTimerPause() {
        if isTimerRunning {
            isTimerRunning = false
            countdownTimer?.invalidate()
            countdownTimer = nil
        } else {
            if timerRemainingSeconds <= 0 {
                timerRemainingSeconds = durationMinutes(for: pomodoroPhase) * 60
            }
            isTimerRunning = true
            let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.timerTick()
                }
            }
            RunLoop.main.add(t, forMode: .common)
            countdownTimer = t
        }
    }

    func adjustPomodoroTimer(deltaSeconds: Int) {
        guard !isTimerRunning else { return }
        let next = max(1, min(180 * 60, timerRemainingSeconds + deltaSeconds))
        if next != timerRemainingSeconds {
            timerRemainingSeconds = next
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        }
    }

    func resetTimer() {
        isTimerRunning = false
        countdownTimer?.invalidate()
        countdownTimer = nil
        timerRemainingSeconds = durationMinutes(for: pomodoroPhase) * 60
    }

    private func timerTick() {
        guard isTimerRunning else { return }
        if timerRemainingSeconds > 1 {
            timerRemainingSeconds -= 1
        } else {
            isTimerRunning = false
            countdownTimer?.invalidate()
            countdownTimer = nil
            NSSound(named: "Glass")?.play()
            skipToNextPomodoroPhase()
            selectedTab = .chrono
            expand()
        }
    }

    // MARK: - Independent Simple Timer Engine

    func adjustQuickTimer(deltaSeconds: Int) {
        guard !isQuickTimerRunning else { return }
        let next = max(0, min(180 * 60, quickTimerSeconds + deltaSeconds))
        if next != quickTimerSeconds {
            quickTimerSeconds = next
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        }
    }

    func startQuickTimer(minutes: Int) {
        quickTimerSeconds = minutes * 60
        isQuickTimerRunning = true
        quickTimer?.invalidate()
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.quickTimerTick()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        quickTimer = t
    }

    func toggleQuickTimerPause() {
        if isQuickTimerRunning {
            isQuickTimerRunning = false
            quickTimer?.invalidate()
            quickTimer = nil
        } else if quickTimerSeconds > 0 {
            isQuickTimerRunning = true
            let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.quickTimerTick()
                }
            }
            RunLoop.main.add(t, forMode: .common)
            quickTimer = t
        }
    }

    func resetQuickTimer() {
        isQuickTimerRunning = false
        quickTimerSeconds = 0
        quickTimer?.invalidate()
        quickTimer = nil
    }

    private func quickTimerTick() {
        guard isQuickTimerRunning else { return }
        if quickTimerSeconds > 1 {
            quickTimerSeconds -= 1
        } else {
            quickTimerSeconds = 0
            isQuickTimerRunning = false
            quickTimer?.invalidate()
            quickTimer = nil
            NSSound(named: "Glass")?.play()
            selectedTab = .chrono
            expand()
        }
    }

    // MARK: - Launch at Login

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        } catch {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }
}

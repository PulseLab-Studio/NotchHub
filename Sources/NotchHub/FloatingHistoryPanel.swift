import AppKit
import Carbon
import SwiftUI
import UniformTypeIdentifiers

struct CustomShortcut: Codable, Equatable {
    let keyCode: UInt16
    let modifiersRaw: UInt
    let displayString: String

    var modifiers: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags(rawValue: modifiersRaw).intersection([.control, .option, .command, .shift])
    }

    static let defaultCtrlG = CustomShortcut(
        keyCode: 5, // 'G'
        modifiersRaw: NSEvent.ModifierFlags.control.rawValue,
        displayString: "⌃G"
    )

    static func from(event: NSEvent) -> CustomShortcut? {
        let mods = event.modifierFlags.intersection([.control, .option, .command, .shift])
        guard !mods.isEmpty else { return nil }
        var prefix = ""
        if mods.contains(.control) { prefix += "⌃" }
        if mods.contains(.option) { prefix += "⌥" }
        if mods.contains(.shift) { prefix += "⇧" }
        if mods.contains(.command) { prefix += "⌘" }

        let keyLabel: String
        switch event.keyCode {
        case 49: keyLabel = "␣"
        case 36: keyLabel = "↩"
        case 48: keyLabel = "⇥"
        default:
            let ch = (event.charactersIgnoringModifiers ?? "").uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
            guard !ch.isEmpty else { return nil }
            keyLabel = ch
        }
        return CustomShortcut(keyCode: event.keyCode, modifiersRaw: mods.rawValue, displayString: prefix + keyLabel)
    }
}

@MainActor
final class FloatingHistoryPanelController {
    private var panel: NSPanel?
    private unowned let viewModel: DynamicIslandViewModel
    private var isPointerInside = false
    private var autoHideTask: Task<Void, Never>?
    private var edgeMonitorTimer: Timer?
    private var localKeyMonitor: Any?
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private static weak var activeInstance: FloatingHistoryPanelController?

    init(viewModel: DynamicIslandViewModel) {
        self.viewModel = viewModel
    }

    func startMonitoring() {
        stopMonitoring()
        Self.activeInstance = self

        let t = Timer(timeInterval: 0.12, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkMouseAtScreenEdge()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        edgeMonitorTimer = t

        // Local monitor for recording a custom shortcut while Settings window is focused
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if self.viewModel.isRecordingHistoryShortcut {
                Task { @MainActor [weak self] in
                    self?.handleShortcutRecording(event)
                }
                return nil // consume key while recording
            }
            return event
        }

        registerCarbonHotKey()
    }

    func stopMonitoring() {
        edgeMonitorTimer?.invalidate()
        edgeMonitorTimer = nil
        if let m = localKeyMonitor { NSEvent.removeMonitor(m); localKeyMonitor = nil }
        unregisterCarbonHotKey()
        hideSmoothly(immediate: true)
    }

    func registerCarbonHotKey() {
        unregisterCarbonHotKey()
        guard let shortcut = viewModel.historyShortcut else { return }

        var carbonMods: UInt32 = 0
        let mods = shortcut.modifiers
        if mods.contains(.command) { carbonMods |= UInt32(cmdKey) }
        if mods.contains(.option) { carbonMods |= UInt32(optionKey) }
        if mods.contains(.control) { carbonMods |= UInt32(controlKey) }
        if mods.contains(.shift) { carbonMods |= UInt32(shiftKey) }

        var eventSpec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let handler: EventHandlerUPP = { _, _, _ -> OSStatus in
            Task { @MainActor in
                FloatingHistoryPanelController.activeInstance?.toggleFromHotKey()
            }
            return noErr
        }
        InstallEventHandler(GetApplicationEventTarget(), handler, 1, &eventSpec, nil, &eventHandlerRef)

        let hotKeyID = EventHotKeyID(signature: OSType(0x44494853), id: 1) // 'DIHS'
        RegisterEventHotKey(UInt32(shortcut.keyCode), carbonMods, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    private func unregisterCarbonHotKey() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }

    private func toggleFromHotKey() {
        guard viewModel.enableClipboard && viewModel.historyDisplayMode == .floating else { return }
        if viewModel.isFloatingHistoryVisible {
            hideSmoothly()
        } else {
            peek(duration: 4.5)
        }
    }

    private func handleShortcutRecording(_ event: NSEvent) {
        if event.keyCode == 53 { // Escape cancels
            viewModel.isRecordingHistoryShortcut = false
            return
        }
        if event.keyCode == 51 { // Backspace clears
            viewModel.historyShortcut = nil
            viewModel.isRecordingHistoryShortcut = false
            unregisterCarbonHotKey()
            return
        }
        if let recorded = CustomShortcut.from(event: event) {
            viewModel.historyShortcut = recorded
            viewModel.isRecordingHistoryShortcut = false
            registerCarbonHotKey()
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        }
    }

    private func checkMouseAtScreenEdge() {
        guard viewModel.enableClipboard && viewModel.historyDisplayMode == .floating else { return }
        guard !viewModel.clipboardEntries.isEmpty, let screen = NSScreen.main else { return }

        let mouse = NSEvent.mouseLocation
        let frame = screen.frame
        let threshold: CGFloat = 4.0

        let hitEdge: Bool
        switch viewModel.historyScreenEdge {
        case .left:
            hitEdge = mouse.x <= frame.minX + threshold && mouse.y > frame.minY + 60 && mouse.y < frame.maxY - 60
        case .right:
            hitEdge = mouse.x >= frame.maxX - threshold && mouse.y > frame.minY + 60 && mouse.y < frame.maxY - 60
        case .top:
            let awayFromNotch = abs(mouse.x - frame.midX) > 150
            hitEdge = mouse.y >= frame.maxY - threshold && awayFromNotch
        case .bottom:
            hitEdge = mouse.y <= frame.minY + threshold
        }

        if hitEdge {
            if viewModel.isFloatingHistoryVisible {
                scheduleAutoHide(after: 2.5)
            } else {
                peek(duration: 3.2)
            }
        }
    }

    func peek(duration: TimeInterval = 3.2) {
        guard viewModel.enableClipboard && viewModel.historyDisplayMode == .floating else { return }
        guard !viewModel.clipboardEntries.isEmpty else { return }

        if panel == nil { createPanel() }
        updatePosition(edge: viewModel.historyScreenEdge)
        panel?.orderFront(nil)
        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
            viewModel.isFloatingHistoryVisible = true
        }
        scheduleAutoHide(after: duration)
    }

    func setPointerInside(_ inside: Bool) {
        isPointerInside = inside
        if inside {
            autoHideTask?.cancel()
            autoHideTask = nil
        } else if viewModel.isFloatingHistoryVisible {
            scheduleAutoHide(after: 1.8)
        }
    }

    private func scheduleAutoHide(after seconds: TimeInterval) {
        autoHideTask?.cancel()
        autoHideTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, !self.isPointerInside else { return }
            self.hideSmoothly()
        }
    }

    func hideSmoothly(immediate: Bool = false) {
        autoHideTask?.cancel()
        autoHideTask = nil
        viewModel.hideHoverPreview()
        if immediate {
            viewModel.isFloatingHistoryVisible = false
            panel?.orderOut(nil)
            return
        }
        withAnimation(.easeInOut(duration: 0.28)) {
            viewModel.isFloatingHistoryVisible = false
        }
        Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            if !self.viewModel.isFloatingHistoryVisible {
                self.panel?.orderOut(nil)
            }
        }
    }

    private func createPanel() {
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 152, height: 420),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = NSHostingView(
            rootView: FloatingHistoryStackView(
                viewModel: viewModel,
                onHoverContainer: { [weak self] inside in
                    self?.setPointerInside(inside)
                }
            )
        )
        self.panel = p
    }

    func updatePosition(edge: HistoryScreenEdge) {
        guard let screen = NSScreen.main else { return }
        if panel == nil { createPanel() }
        guard let p = panel else { return }

        let vf = screen.visibleFrame
        let rect: NSRect
        switch edge {
        case .left:
            let w: CGFloat = 152
            let h: CGFloat = min(520, vf.height * 0.68)
            rect = NSRect(x: vf.minX, y: vf.midY - h / 2, width: w, height: h)
        case .right:
            let w: CGFloat = 152
            let h: CGFloat = min(520, vf.height * 0.68)
            rect = NSRect(x: vf.maxX - w, y: vf.midY - h / 2, width: w, height: h)
        case .top:
            let w: CGFloat = min(620, vf.width * 0.56)
            let h: CGFloat = 124
            rect = NSRect(x: vf.midX - w / 2, y: vf.maxY - h, width: w, height: h)
        case .bottom:
            let w: CGFloat = min(620, vf.width * 0.56)
            let h: CGFloat = 124
            rect = NSRect(x: vf.midX - w / 2, y: vf.minY, width: w, height: h)
        }
        p.setFrame(rect, display: true)
    }
}

struct FloatingHistoryStackView: View {
    @ObservedObject var viewModel: DynamicIslandViewModel
    var onHoverContainer: (Bool) -> Void
    @State private var hoveredID: UUID?

    private let accentBlue = Color(red: 0.30, green: 0.64, blue: 1.0)
    private let accentGreen = Color(red: 0.22, green: 0.84, blue: 0.60)

    private var isHorizontal: Bool {
        viewModel.historyScreenEdge == .top || viewModel.historyScreenEdge == .bottom
    }

    private var hiddenOffset: CGSize {
        switch viewModel.historyScreenEdge {
        case .left: return CGSize(width: -42, height: 0)
        case .right: return CGSize(width: 42, height: 0)
        case .top: return CGSize(width: 0, height: -36)
        case .bottom: return CGSize(width: 0, height: 36)
        }
    }

    var body: some View {
        Group {
            if viewModel.clipboardEntries.isEmpty {
                EmptyView()
            } else if isHorizontal {
                VStack(spacing: 4) {
                    selectionBadgeBar
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: -26) {
                            ForEach(viewModel.clipboardEntries) { entry in
                                stackedCard(entry)
                                    .transition(.asymmetric(
                                        insertion: .scale(scale: 0.82).combined(with: .opacity),
                                        removal: .opacity
                                    ))
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .animation(.spring(response: 0.38, dampingFraction: 0.74), value: viewModel.clipboardEntries.map(\.id))
                    }
                }
            } else {
                VStack(spacing: 4) {
                    selectionBadgeBar
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: -28) {
                            ForEach(viewModel.clipboardEntries) { entry in
                                stackedCard(entry)
                                    .transition(.asymmetric(
                                        insertion: .scale(scale: 0.82).combined(with: .opacity),
                                        removal: .opacity
                                    ))
                            }
                        }
                        .padding(.vertical, 16)
                        .padding(.horizontal, 10)
                        .animation(.spring(response: 0.38, dampingFraction: 0.74), value: viewModel.clipboardEntries.map(\.id))
                    }
                }
            }
        }
        .opacity(viewModel.isFloatingHistoryVisible ? 1.0 : 0.0)
        .offset(viewModel.isFloatingHistoryVisible ? .zero : hiddenOffset)
        .scaleEffect(viewModel.isFloatingHistoryVisible ? 1.0 : 0.94)
        .onHover { inside in
            onHoverContainer(inside)
        }
    }

    @ViewBuilder
    private var selectionBadgeBar: some View {
        HStack(spacing: 5) {
            if !viewModel.selectedClipIDs.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(accentBlue)
                    Text(L10n.t("\(viewModel.selectedClipIDs.count) sélect.", "\(viewModel.selectedClipIDs.count) selected"))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                    Button {
                        viewModel.clearSelection()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.black.opacity(0.85)))
                .overlay(Capsule().strokeBorder(accentBlue.opacity(0.85), lineWidth: 1))
            }

            Button {
                viewModel.hideHoverPreview()
                viewModel.clearSelection()
                viewModel.clearClipboardHistory()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "trash")
                        .font(.system(size: 9, weight: .semibold))
                    if viewModel.selectedClipIDs.isEmpty {
                        Text(L10n.t("Tout vider", "Clear all"))
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                }
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, viewModel.selectedClipIDs.isEmpty ? 9 : 7)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.black.opacity(0.82)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
            }
            .buttonStyle(.plain)
            .help(L10n.t("Supprimer toutes les captures et copies de l'historique", "Clear all screenshots and clipboard items"))
        }
    }

    @ViewBuilder
    private func stackedCard(_ entry: ClipboardEntry) -> some View {
        let isHovered = hoveredID == entry.id
        let isFlashed = viewModel.copiedFlashID == entry.id
        let isSelected = viewModel.selectedClipIDs.contains(entry.id)

        Group {
            switch entry.kind {
            case .image(let url, let title):
                ZStack(alignment: .bottomLeading) {
                    if let img = entry.thumbnail {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 118, height: 90)
                            .clipped()
                    } else {
                        Color.black.opacity(0.90)
                            .frame(width: 118, height: 90)
                    }

                    LinearGradient(colors: [.clear, Color.black.opacity(0.80)], startPoint: .center, endPoint: .bottom)

                    HStack(spacing: 4) {
                        Image(systemName: isFlashed ? "checkmark.circle.fill" : "camera.viewfinder")
                            .font(.system(size: 8.5))
                            .foregroundStyle(isFlashed ? accentGreen : .white.opacity(0.85))
                        Text(isFlashed ? L10n.t("Copié !", "Copied!") : title)
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                }
                .frame(width: 118, height: 90)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            isSelected ? accentBlue : (isFlashed ? accentGreen : (isHovered ? Color.white.opacity(0.95) : Color.white.opacity(0.24))),
                            lineWidth: isSelected ? 2.4 : (isHovered || isFlashed ? 1.8 : 0.9)
                        )
                )
                .overlay(alignment: .topLeading) {
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(accentBlue)
                            .background(Circle().fill(Color.white).padding(2))
                            .padding(5)
                    }
                }
                .overlay {
                    MultiFileDragOverlay(
                        urlsProvider: {
                            viewModel.hideHoverPreview()
                            return viewModel.dragURLsFor(entry: entry, fallbackURL: url)
                        },
                        previewImage: entry.thumbnail,
                        onClick: { isCommandPressed in
                            viewModel.hideHoverPreview()
                            if isCommandPressed {
                                viewModel.toggleSelection(entry)
                            } else {
                                viewModel.clearSelection()
                                viewModel.copyEntry(entry)
                            }
                        },
                        onDragMoved: { pt in
                            guard let screen = NSScreen.main else { return }
                            let nearNotch = pt.y >= screen.frame.maxY - 90 && abs(pt.x - screen.frame.midX) <= 240
                            if nearNotch {
                                viewModel.selectedTab = .tray
                                viewModel.expand()
                                viewModel.cancelScheduledCollapse()
                            }
                        },
                        onDragEnded: { succeeded in
                            if succeeded {
                                viewModel.clearSelection()
                            }
                        }
                    )
                }
                .overlay(alignment: .topTrailing) { deleteButton(entry: entry, visible: isHovered) }

            case .text(let str):
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Image(systemName: isFlashed ? "checkmark.circle.fill" : (str.hasPrefix("http") ? "link" : "doc.text"))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(isFlashed ? accentGreen : accentBlue)
                        Text(isFlashed ? L10n.t("Copié !", "Copied!") : (str.hasPrefix("http") ? L10n.t("Lien", "Link") : L10n.t("Texte", "Text")))
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(isFlashed ? accentGreen : .white.opacity(0.70))
                        Spacer()
                    }
                    Text(str)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(4)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .padding(8)
                .frame(width: 118, height: 90, alignment: .topLeading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(red: 0.08, green: 0.08, blue: 0.10).opacity(0.96))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(isFlashed ? accentGreen : (isHovered ? Color.white.opacity(0.90) : Color.white.opacity(0.24)), lineWidth: isHovered || isFlashed ? 1.8 : 0.9)
                )
                .overlay(alignment: .topTrailing) { deleteButton(entry: entry, visible: isHovered) }
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .onTapGesture {
                    viewModel.hideHoverPreview()
                    viewModel.copyEntry(entry)
                }
                .onDrag {
                    viewModel.hideHoverPreview()
                    let provider = NSItemProvider(object: str as NSString)
                    let utf8Data = Data(str.utf8)
                    provider.registerDataRepresentation(forTypeIdentifier: UTType.utf8PlainText.identifier, visibility: .all) { completion in
                        completion(utf8Data, nil)
                        return nil
                    }
                    return provider
                }
            }
        }
        .offset(x: !isHorizontal && isHovered ? (viewModel.historyScreenEdge == .left ? 8 : -8) : 0,
                y: isHorizontal && isHovered ? (viewModel.historyScreenEdge == .top ? 8 : -8) : 0)
        .zIndex(isHovered ? 100 : 0)
        .animation(.spring(response: 0.24, dampingFraction: 0.78), value: isHovered)
        .onHover { inside in
            hoveredID = inside ? entry.id : (hoveredID == entry.id ? nil : hoveredID)
            if inside {
                viewModel.scheduleHoverPreview(for: entry)
            } else {
                viewModel.hideHoverPreview()
            }
        }
    }

    @ViewBuilder
    private func deleteButton(entry: ClipboardEntry, visible: Bool) -> some View {
        if visible {
            Button {
                viewModel.removeClipboardEntry(entry)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(Color.black.opacity(0.85)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.7))
            }
            .buttonStyle(.plain)
            .padding(5)
        }
    }
}

// MARK: - Native AppKit Multi-File Drag & ⌘+Click Selection Overlay

struct MultiFileDragOverlay: NSViewRepresentable {
    let urlsProvider: () -> [URL]
    let previewImage: NSImage?
    let onClick: (Bool) -> Void
    let onDragMoved: (NSPoint) -> Void
    var onDragEnded: ((Bool) -> Void)? = nil

    func makeNSView(context: Context) -> MultiFileDragNSView {
        let v = MultiFileDragNSView()
        v.urlsProvider = urlsProvider
        v.previewImage = previewImage
        v.onClick = onClick
        v.onDragMoved = onDragMoved
        v.onDragEnded = onDragEnded
        return v
    }

    func updateNSView(_ nsView: MultiFileDragNSView, context: Context) {
        nsView.urlsProvider = urlsProvider
        nsView.previewImage = previewImage
        nsView.onClick = onClick
        nsView.onDragMoved = onDragMoved
        nsView.onDragEnded = onDragEnded
    }
}

final class MultiFileDragNSView: NSView, NSDraggingSource {
    var urlsProvider: (() -> [URL])?
    var previewImage: NSImage?
    var onClick: ((Bool) -> Void)?
    var onDragMoved: ((NSPoint) -> Void)?
    var onDragEnded: ((Bool) -> Void)?

    private var mouseDownEvent: NSEvent?
    private var didStartDrag = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        mouseDownEvent = event
        didStartDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didStartDrag, let down = mouseDownEvent else { return }
        let dx = event.locationInWindow.x - down.locationInWindow.x
        let dy = event.locationInWindow.y - down.locationInWindow.y
        guard hypot(dx, dy) > 4.0 else { return }

        didStartDrag = true
        let urls = urlsProvider?() ?? []
        guard !urls.isEmpty else { return }

        let items: [NSDraggingItem] = urls.enumerated().map { idx, url in
            let pbItem = NSPasteboardItem()
            pbItem.setString(url.absoluteString, forType: .fileURL)
            let item = NSDraggingItem(pasteboardWriter: pbItem)
            let img = (idx == 0 ? previewImage : nil) ?? NSImage(contentsOf: url) ?? NSWorkspace.shared.icon(forFile: url.path)
            let offset = CGFloat(min(idx, 4)) * 6.0
            let frame = NSRect(x: offset, y: -offset, width: 96, height: 72)
            item.setDraggingFrame(frame, contents: img)
            return item
        }
        beginDraggingSession(with: items, event: down, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        if !didStartDrag {
            let cmd = event.modifierFlags.contains(.command)
            onClick?(cmd)
        }
        mouseDownEvent = nil
        didStartDrag = false
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        return [.copy, .generic]
    }

    func draggingSession(_ session: NSDraggingSession, movedTo screenPoint: NSPoint) {
        onDragMoved?(screenPoint)
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onDragEnded?(operation != [])
    }
}

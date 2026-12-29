import SwiftUI
import UniformTypeIdentifiers

/// Captures macOS trackpad / mouse wheel scroll events cleanly with smooth step accumulation.
struct ScrollWheelOverlay: NSViewRepresentable {
    let onStep: (Int) -> Void

    func makeNSView(context: Context) -> ScrollCatcherView {
        let view = ScrollCatcherView()
        view.onStep = onStep
        return view
    }

    func updateNSView(_ nsView: ScrollCatcherView, context: Context) {
        nsView.onStep = onStep
    }

    final class ScrollCatcherView: NSView {
        var onStep: ((Int) -> Void)?
        private var accumulatedDelta: CGFloat = 0
        private let stepThreshold: CGFloat = 14

        override func scrollWheel(with event: NSEvent) {
            // Ignore momentum tail so the user lands cleanly on the exact minute they want
            if event.momentumPhase != [] { return }
            let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : (event.scrollingDeltaY * 12)
            accumulatedDelta += delta

            if abs(accumulatedDelta) >= stepThreshold {
                let steps = Int(accumulatedDelta / stepThreshold)
                accumulatedDelta -= CGFloat(steps) * stepThreshold
                // Positive deltaY (scroll down / natural scroll up) adjusts smoothly
                let direction = event.isDirectionInvertedFromDevice ? steps : -steps
                if direction != 0 {
                    onStep?(direction)
                }
            }
        }
    }
}

struct EqualizerBarsView: View {
    let isPlaying: Bool
    let color: Color
    var barWidth: CGFloat = 2.5
    var maxHeight: CGFloat = 14
    var spacing: CGFloat = 2

    private let speeds: [Double] = [5.2, 7.1, 6.0, 8.3]
    private let phases: [Double] = [0.0, 1.4, 2.7, 0.8]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !isPlaying)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: spacing) {
                ForEach(0..<4, id: \.self) { i in
                    let wave = isPlaying
                        ? (0.28 + 0.72 * abs(sin(t * speeds[i] + phases[i])))
                        : 0.22
                    Capsule()
                        .fill(color)
                        .frame(width: barWidth, height: max(3, maxHeight * wave))
                }
            }
            .frame(height: maxHeight)
        }
    }
}

struct DynamicIslandView: View {
    @ObservedObject var viewModel: DynamicIslandViewModel
    @State private var hoveredClipID: UUID?
    let notchWidth: CGFloat
    let notchHeight: CGFloat
    let expandedWidth: CGFloat
    let expandedHeight: CGFloat

    private let accentBlue = Color(red: 0.30, green: 0.64, blue: 1.0)
    private let accentGreen = Color(red: 0.22, green: 0.84, blue: 0.60)
    private let accentAmber = Color(red: 0.96, green: 0.68, blue: 0.24)
    private let accentCoral = Color(red: 1.0, green: 0.36, blue: 0.38)

    private var pomodoroColor: Color {
        switch viewModel.pomodoroPhase {
        case .focus: return accentCoral
        case .shortBreak: return accentGreen
        case .longBreak: return accentBlue
        }
    }

    private var currentWidth: CGFloat {
        if viewModel.isExpanded {
            return expandedWidth
        }
        return viewModel.hasCompactActivity ? (notchWidth + 92) : notchWidth
    }

    private var currentHeight: CGFloat {
        guard viewModel.isExpanded else { return notchHeight }
        if viewModel.showingPlaylist && viewModel.selectedTab == .browser {
            return 326
        }
        if viewModel.selectedTab == .chrono {
            return 236
        }
        if viewModel.selectedTab == .clipboard {
            return 216
        }
        return expandedHeight
    }

    private var bottomCornerRadius: CGFloat {
        viewModel.isExpanded ? 24 : 13
    }

    var body: some View {
        let islandShape = UnevenRoundedRectangle(
            topLeadingRadius: 0,
            bottomLeadingRadius: bottomCornerRadius,
            bottomTrailingRadius: bottomCornerRadius,
            topTrailingRadius: 0,
            style: .continuous
        )

        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                // True pitch-black (#000000) seamless Dynamic Island body
                islandShape
                    .fill(Color(red: 0, green: 0, blue: 0))

                if viewModel.isExpanded {
                    expandedContent
                        .transition(.opacity)
                } else if viewModel.hasCompactActivity {
                    compactWingsContent
                        .transition(.opacity)
                }
            }
            .frame(width: currentWidth, height: currentHeight)
            .clipShape(islandShape)
            .overlay(
                islandShape
                    .strokeBorder(
                        Color.white.opacity(viewModel.isExpanded ? 0.06 : 0.0),
                        lineWidth: 0.6
                    )
            )
            .animation(.spring(response: 0.28, dampingFraction: 0.92), value: viewModel.isExpanded)
            .animation(.spring(response: 0.28, dampingFraction: 0.92), value: viewModel.hasCompactActivity)
            .animation(.spring(response: 0.26, dampingFraction: 0.92), value: viewModel.showingPlaylist)
            .animation(.spring(response: 0.26, dampingFraction: 0.92), value: viewModel.selectedTab)
            .onDrop(of: [.fileURL], isTargeted: $viewModel.isDragHovering) { providers in
                handleDrop(providers: providers)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    // MARK: - Compact Wings (Visible on left & right of the physical notch when active)

    private var compactWingsContent: some View {
        HStack(spacing: 0) {
            // Left wing
            HStack(spacing: 4) {
                if let media = viewModel.browserMedia, media.isPlaying {
                    Image(systemName: media.siteBrand.sfSymbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(media.siteBrand.color)
                } else if viewModel.isTimerRunning {
                    Image(systemName: viewModel.pomodoroPhase.sfSymbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(pomodoroColor)
                } else if viewModel.isQuickTimerRunning {
                    Image(systemName: "timer")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accentAmber)
                } else if !viewModel.droppedFiles.isEmpty {
                    Image(systemName: "tray.full.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accentGreen)
                }
            }
            .frame(width: 44, height: notchHeight)

            // Space occupied by the physical MacBook camera notch
            Spacer()
                .frame(width: notchWidth)

            // Right wing
            HStack(spacing: 3) {
                if viewModel.isTimerRunning {
                    Text(viewModel.formattedTimer)
                        .font(.system(size: 10.5, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(pomodoroColor)
                } else if viewModel.isQuickTimerRunning {
                    Text(viewModel.formattedQuickTimer)
                        .font(.system(size: 10.5, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(accentAmber)
                } else if let media = viewModel.browserMedia, media.isPlaying {
                    EqualizerBarsView(isPlaying: true, color: media.siteBrand.color, barWidth: 2.3, maxHeight: 13, spacing: 2)
                } else if !viewModel.droppedFiles.isEmpty {
                    Text("\(viewModel.droppedFiles.count)")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(accentGreen)
                }
            }
            .frame(width: 44, height: notchHeight)
        }
        .frame(height: notchHeight)
    }

    // MARK: - Expanded Dynamic Island Content

    private var expandedContent: some View {
        VStack(spacing: 10) {
            // Keep top clear of the physical MacBook camera notch
            Spacer().frame(height: max(28, notchHeight - 2))

            // Top Tab Bar
            HStack(spacing: 6) {
                ForEach(viewModel.visibleTabs) { tab in
                    let selected = viewModel.selectedTab == tab
                    Button {
                        viewModel.selectedTab = tab
                        if tab == .browser { viewModel.refreshBrowserMedia() }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.sfSymbol)
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(tab.title)
                                .font(.system(size: 11, weight: selected ? .semibold : .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(selected ? Color.white : Color.white.opacity(0.55))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(selected ? Color.white.opacity(0.16) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button {
                    viewModel.openSettingsWindow()
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)
                .help(L10n.t("Ouvrir les réglages", "Open Settings"))
            }
            .padding(.horizontal, 16)

            // Active Module Body
            Group {
                switch viewModel.selectedTab {
                case .browser:
                    browserMediaTab
                case .tray:
                    dropZoneTab
                case .clipboard:
                    clipboardTab
                case .chrono:
                    VStack(spacing: 12) {
                        timerTab
                        Rectangle()
                            .fill(Color.white.opacity(0.12))
                            .frame(height: 1)
                        quickTimerTab
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Tab 1: Browser-Only Media Controller

    private var browserMediaTab: some View {
        VStack(spacing: 8) {
            if let media = viewModel.browserMedia {
                let brand = media.siteBrand
                HStack(spacing: 14) {
                    // Site Brand Badge with live animated equalizer
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        brand.color.opacity(0.32),
                                        brand.color.opacity(0.12)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(brand.color.opacity(0.40), lineWidth: 0.8)
                            )
                            .frame(width: 58, height: 58)

                        VStack(spacing: 4) {
                            Image(systemName: brand.sfSymbol)
                                .font(.system(size: media.isPlaying ? 17 : 22, weight: .semibold))
                                .foregroundStyle(brand.color)
                            if media.isPlaying {
                                EqualizerBarsView(isPlaying: true, color: brand.color, barWidth: 2.8, maxHeight: 11, spacing: 2.5)
                            }
                        }
                    }

                    // Title + Progress + Controls
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text(brand.displayName)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(brand.color)
                                .tracking(0.7)
                            Text("• \(media.browserName)")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.45))
                            if media.isPlaying {
                                Text(L10n.t("EN LECTURE", "PLAYING"))
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(brand.color)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(brand.color.opacity(0.18))
                                    .clipShape(Capsule())
                            }
                            Spacer()
                            Button {
                                viewModel.sendBrowserAction(.focusBrowser)
                            } label: {
                                Image(systemName: "arrow.up.right.square")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                            .buttonStyle(.plain)
                            .help(L10n.t("Ouvrir l'onglet", "Open Tab"))
                        }

                        Text(media.tabTitle)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        // Interactive live progress bar (suivi de lecture)
                        if media.duration > 0 {
                            HStack(spacing: 6) {
                                Text(formatSeconds(media.currentTime))
                                    .font(.system(size: 9.5, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.55))

                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.18))
                                        Capsule()
                                            .fill(brand.color)
                                            .frame(width: max(4, geo.size.width * media.progress))
                                    }
                                    .contentShape(Rectangle())
                                    .onTapGesture { loc in
                                        let frac = max(0, min(1, Double(loc.x / max(1, geo.size.width))))
                                        viewModel.sendBrowserAction(.seekToFraction(frac))
                                    }
                                }
                                .frame(height: 5)

                                Text(formatSeconds(media.duration))
                                    .font(.system(size: 9.5, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.55))
                            }
                        }

                        HStack(spacing: 6) {
                            browserControlButton(symbol: "backward.end.fill", help: L10n.t("Précédent", "Previous")) {
                                viewModel.sendBrowserAction(.previousTrack)
                            }

                            browserControlButton(symbol: "gobackward.10", help: "-10s") {
                                viewModel.sendBrowserAction(.seekBackward)
                            }

                            Button {
                                viewModel.sendBrowserAction(.togglePlayPause)
                            } label: {
                                Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundStyle(.black)
                                    .frame(width: 34, height: 26)
                                    .background(Capsule().fill(Color.white))
                            }
                            .buttonStyle(.plain)

                            browserControlButton(symbol: "goforward.10", help: "+10s") {
                                viewModel.sendBrowserAction(.seekForward)
                            }

                            browserControlButton(symbol: "forward.end.fill", help: L10n.t("Suivant", "Next")) {
                                viewModel.sendBrowserAction(.nextTrack)
                            }

                            browserControlButton(symbol: media.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", help: L10n.t("Muet", "Mute")) {
                                viewModel.sendBrowserAction(.toggleMute)
                            }

                            Button {
                                viewModel.sendBrowserAction(.toggleLoop)
                            } label: {
                                Image(systemName: "repeat")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(media.isLooping ? Color.white : Color.white.opacity(0.85))
                                    .frame(width: 28, height: 26)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(media.isLooping ? brand.color : Color.white.opacity(0.12))
                                    )
                            }
                            .buttonStyle(.plain)
                            .help(media.isLooping ? L10n.t("Lecture en boucle activée", "Loop enabled") : L10n.t("Activer la lecture en boucle", "Enable loop"))

                            Button {
                                viewModel.showingPlaylist.toggle()
                                if viewModel.showingPlaylist {
                                    viewModel.refreshBrowserMedia()
                                }
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "list.bullet")
                                        .font(.system(size: 11, weight: .semibold))
                                    if !viewModel.playlistItems.isEmpty {
                                        Text("\(viewModel.playlistItems.count)")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .monospacedDigit()
                                    }
                                }
                                .foregroundStyle(viewModel.showingPlaylist ? Color.black : Color.white.opacity(0.9))
                                .padding(.horizontal, 7)
                                .frame(height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(viewModel.showingPlaylist ? Color.white : Color.white.opacity(0.12))
                                )
                            }
                            .buttonStyle(.plain)
                            .help(L10n.t("Afficher la liste de lecture", "Show playlist"))

                            Spacer()
                        }
                    }
                }

                // Expandable Playlist Drawer
                if viewModel.showingPlaylist {
                    Divider().opacity(0.25)

                    if viewModel.playlistItems.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "music.note.list")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.45))
                            Text(L10n.t("Aucune liste de lecture détectée sur cette page (ouvre une playlist YouTube, YouTube Music ou SoundCloud).", "No playlist detected on this page (open a YouTube, YouTube Music, or SoundCloud playlist)."))
                                .font(.system(size: 10.5))
                                .foregroundStyle(.white.opacity(0.5))
                                .lineLimit(2)
                            Spacer()
                        }
                        .padding(.vertical, 6)
                    } else {
                        ScrollViewReader { proxy in
                            ScrollView(.vertical, showsIndicators: true) {
                                LazyVStack(spacing: 3) {
                                    ForEach(viewModel.playlistItems) { track in
                                        Button {
                                            viewModel.sendBrowserAction(.playPlaylistIndex(track.index))
                                        } label: {
                                            HStack(spacing: 8) {
                                                if track.isCurrent {
                                                    Image(systemName: "play.fill")
                                                        .font(.system(size: 9.5))
                                                        .foregroundStyle(accentGreen)
                                                        .frame(width: 16)
                                                } else {
                                                    Text("\(track.index + 1)")
                                                        .font(.system(size: 10, weight: .medium))
                                                        .monospacedDigit()
                                                        .foregroundStyle(.white.opacity(0.4))
                                                        .frame(width: 16)
                                                }

                                                Text(track.title)
                                                    .font(.system(size: 11.5, weight: track.isCurrent ? .semibold : .regular))
                                                    .foregroundStyle(track.isCurrent ? accentGreen : Color.white.opacity(0.88))
                                                    .lineLimit(1)

                                                Spacer()
                                            }
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 5)
                                            .background(
                                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                    .fill(track.isCurrent ? accentGreen.opacity(0.14) : Color.white.opacity(0.05))
                                            )
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .id(track.id)
                                    }
                                }
                            }
                            .frame(maxHeight: 118)
                            .onAppear {
                                if let current = viewModel.playlistItems.first(where: \.isCurrent) {
                                    DispatchQueue.main.async {
                                        proxy.scrollTo(current.id, anchor: .top)
                                    }
                                }
                            }
                            .onChange(of: viewModel.playlistItems.first(where: \.isCurrent)?.id) { _, newID in
                                if let id = newID {
                                    withAnimation(.easeInOut(duration: 0.22)) {
                                        proxy.scrollTo(id, anchor: .top)
                                    }
                                }
                            }
                        }
                    }
                }
            } else {
                HStack(spacing: 12) {
                    Image(systemName: "globe")
                        .font(.system(size: 24))
                        .foregroundStyle(.white.opacity(0.35))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L10n.t("Aucun navigateur actif", "No active media"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                        Text(L10n.t("Ouvre une vidéo ou un audio dans Safari, Chrome, Brave ou Arc.", "Play audio or video in Safari, Chrome, Brave, Arc, Spotify, or Apple Music."))
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.48))
                            .lineLimit(2)
                    }
                    Spacer()
                }
            }
        }
    }

    private func browserControlButton(symbol: String, help: String = "", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 28, height: 26)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func formatSeconds(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }

    // MARK: - Tab 2: Drop Zone (File Shelf) + AirDrop Express

    private var dropZoneTab: some View {
        HStack(spacing: 10) {
            // Left: File Shelf
            if viewModel.droppedFiles.isEmpty {
                VStack(spacing: 4) {
                    Image(systemName: "arrow.down.doc.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(viewModel.isDragHovering ? accentGreen : Color.white.opacity(0.75))
                    Text(L10n.t("Dépôt temporaire", "File Shelf"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(L10n.t("Glisse tes fichiers ici", "Drop files here"))
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(Color.white.opacity(viewModel.isDragHovering ? 0.10 : 0.04))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(
                            viewModel.isDragHovering ? accentGreen : Color.white.opacity(0.16),
                            style: StrokeStyle(lineWidth: 1.1, dash: [5, 4])
                        )
                )
            } else {
                HStack(spacing: 6) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(viewModel.droppedFiles) { item in
                                VStack(spacing: 3) {
                                    Image(nsImage: item.icon)
                                        .resizable()
                                        .frame(width: 34, height: 34)

                                    Text(item.name)
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.8))
                                        .lineLimit(1)
                                        .frame(width: 56)
                                }
                                .padding(5)
                                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.08)))
                                .overlay {
                                    MultiFileDragOverlay(
                                        urlsProvider: { viewModel.droppedFiles.map(\.url) },
                                        previewImage: item.icon,
                                        onClick: { _ in viewModel.openDroppedFile(item) },
                                        onDragMoved: { _ in },
                                        onDragEnded: { succeeded in
                                            if succeeded {
                                                viewModel.clearDroppedFiles()
                                            }
                                        }
                                    )
                                }
                                .overlay(alignment: .topTrailing) {
                                    Button {
                                        viewModel.removeDroppedFile(item)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 11))
                                            .foregroundStyle(.white.opacity(0.85))
                                    }
                                    .buttonStyle(.plain)
                                    .padding(2)
                                }
                                .help(L10n.t("Glisse pour déplacer tous les fichiers du dépôt ensemble (ou clique pour ouvrir)", "Drag to move all shelf files together (or click to open)"))
                            }
                        }
                    }

                    VStack(spacing: 5) {
                        Button {
                            viewModel.sendViaAirDrop(viewModel.droppedFiles.map(\.url))
                        } label: {
                            Image(systemName: "airplayaudio")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(accentBlue)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(accentBlue.opacity(0.18)))
                        }
                        .buttonStyle(.plain)
                        .help(L10n.t("Envoyer tous les fichiers par AirDrop", "Send all files via AirDrop"))

                        Button {
                            viewModel.clearDroppedFiles()
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.65))
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(Color.white.opacity(0.10)))
                        }
                        .buttonStyle(.plain)
                        .help(L10n.t("Vider le dépôt", "Clear shelf"))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // Middle: Dedicated AirDrop Express Target
            if viewModel.enableAirDrop {
            Button {
                viewModel.pickAndSendViaAirDrop()
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(viewModel.isAirDropHovering ? Color.white : accentBlue)
                    Text("AirDrop")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                    Text(L10n.t("Glisse / clic", "Drop / click"))
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .frame(width: 92)
                .frame(maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    accentBlue.opacity(viewModel.isAirDropHovering ? 0.55 : 0.22),
                                    accentBlue.opacity(viewModel.isAirDropHovering ? 0.35 : 0.10)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(
                            accentBlue.opacity(viewModel.isAirDropHovering ? 0.95 : 0.40),
                            lineWidth: viewModel.isAirDropHovering ? 1.5 : 0.9
                        )
                )
            }
            .buttonStyle(.plain)
            .onDrop(of: [.fileURL], isTargeted: $viewModel.isAirDropHovering) { providers in
                handleAirDrop(providers: providers)
            }
            .help(L10n.t("Glisse un fichier ici ou clique pour l'envoyer par AirDrop vers ton iPhone", "Drop a file or click to send via AirDrop to your iPhone"))
            }

            // Right column: Express Compressor / Converter (top) + Vision OCR (bottom)
            if viewModel.enableCompressor || viewModel.enableConverter || viewModel.enableOCR {
            VStack(spacing: 6) {
                if viewModel.enableCompressor {
                Button {
                    viewModel.pickAndCompressFiles()
                } label: {
                    HStack(spacing: 5) {
                        if viewModel.isCompressing {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(.white)
                        } else {
                            Image(systemName: "arrow.down.right.and.arrow.up.left")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(viewModel.isCompressHovering ? Color.white : accentGreen)
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(viewModel.compressStatusText ?? L10n.t("Compresser", "Compress"))
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(L10n.t("Img•PDF•Vidéo", "Img•PDF•Video"))
                                .font(.system(size: 7.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.60))
                                .lineLimit(1)
                        }
                    }
                    .frame(width: 102)
                    .frame(maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(accentGreen.opacity(viewModel.isCompressHovering ? 0.50 : 0.20))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(accentGreen.opacity(viewModel.isCompressHovering ? 0.95 : 0.40), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .onDrop(of: [.fileURL], isTargeted: $viewModel.isCompressHovering) { providers in
                    handleCompressDrop(providers: providers)
                }
                .help(L10n.t("Glisse une image, un PDF ou une vidéo pour le compresser", "Drop an image, PDF, or video to compress"))
                }

                if viewModel.enableConverter {
                Button {
                    viewModel.pickAndConvertFiles()
                } label: {
                    HStack(spacing: 5) {
                        if viewModel.isConverting {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(.white)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(viewModel.isConvertHovering ? Color.white : accentGreen)
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(viewModel.convertStatusText ?? L10n.t("Convertir", "Convert"))
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text("\(viewModel.targetImageFormat.rawValue)•\(viewModel.targetPDFFormat.rawValue)•\(viewModel.targetVideoFormat.shortLabel)")
                                .font(.system(size: 7.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.60))
                                .lineLimit(1)
                        }
                    }
                    .frame(width: 98)
                    .frame(maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(accentGreen.opacity(viewModel.isConvertHovering ? 0.50 : 0.20))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(accentGreen.opacity(viewModel.isConvertHovering ? 0.95 : 0.40), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .onDrop(of: [.fileURL], isTargeted: $viewModel.isConvertHovering) { providers in
                    handleConvertDrop(providers: providers)
                }
                .help(L10n.t("Glisse une image ou vidéo pour la convertir", "Drop an image, PDF, DOCX, or video to convert"))
                }

                if viewModel.enableOCR {
                Button {
                    viewModel.pickAndRunOCR()
                } label: {
                    HStack(spacing: 5) {
                        if viewModel.isRunningOCR {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(.white)
                        } else {
                            Image(systemName: "text.viewfinder")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(viewModel.isOCRHovering ? Color.white : accentAmber)
                        }
                        Text(viewModel.ocrStatusText ?? L10n.t("OCR Texte", "Vision OCR"))
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    .frame(width: 98)
                    .frame(maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(accentAmber.opacity(viewModel.isOCRHovering ? 0.50 : 0.20))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(accentAmber.opacity(viewModel.isOCRHovering ? 0.95 : 0.40), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .onDrop(of: [.fileURL], isTargeted: $viewModel.isOCRHovering) { providers in
                    handleOCRDrop(providers: providers)
                }
                .help(L10n.t("Glisse une image/capture pour copier son texte (Apple Vision)", "Drop an image or screenshot to copy its text (Apple Vision)"))
                }
            }
            }
        }
    }

    private func handleCompressDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        var collected: [URL] = []
        let group = DispatchGroup()
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                group.enter()
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    defer { group.leave() }
                    if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                        collected.append(url)
                    } else if let url = item as? URL {
                        collected.append(url)
                    }
                }
            }
        }
        if accepted {
            group.notify(queue: .main) {
                viewModel.compressDroppedFiles(collected)
            }
        }
        return accepted
    }

    private func handleOCRDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        var collected: [URL] = []
        let group = DispatchGroup()
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                group.enter()
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    defer { group.leave() }
                    if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                        collected.append(url)
                    } else if let url = item as? URL {
                        collected.append(url)
                    }
                }
            }
        }
        if accepted {
            group.notify(queue: .main) {
                viewModel.runOCR(on: collected)
            }
        }
        return accepted
    }

    // MARK: - Visual Clipboard & Screenshots Gallery Tab

    private var clipboardTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L10n.t("COPIÉS & CAPTURES D'ÉCRAN", "CLIPBOARD & SCREENSHOTS"))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white.opacity(0.55))
                    .tracking(0.6)
                Spacer()
                if !viewModel.clipboardEntries.isEmpty {
                    Text(L10n.t("Glisse ou clique", "Drag or click"))
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.40))
                    Button(L10n.t("Effacer", "Clear")) {
                        viewModel.clearClipboardHistory()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.60))
                }
            }

            if viewModel.clipboardEntries.isEmpty {
                VStack(spacing: 4) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 20))
                        .foregroundStyle(.white.opacity(0.35))
                    Text(L10n.t("Tes copies (⌘C) et captures d'écran (⌘⇧3 / ⌘⇧4) apparaîtront ici", "Your copies (⌘C) and screenshots (⌘⇧3 / ⌘⇧4) will appear here"))
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.50))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(viewModel.clipboardEntries) { entry in
                            let isHovered = hoveredClipID == entry.id
                            let isFlashed = viewModel.copiedFlashID == entry.id
                            clipboardCard(entry: entry, isHovered: isHovered, isFlashed: isFlashed)
                                .onHover { inside in
                                    hoveredClipID = inside ? entry.id : (hoveredClipID == entry.id ? nil : hoveredClipID)
                                    if inside {
                                        viewModel.scheduleHoverPreview(for: entry)
                                    } else {
                                        viewModel.hideHoverPreview()
                                    }
                                }
                        }
                    }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 4)
                }
            }
        }
    }

    @ViewBuilder
    private func clipboardCard(entry: ClipboardEntry, isHovered: Bool, isFlashed: Bool) -> some View {
        switch entry.kind {
        case .image(let url, let title):
            ZStack(alignment: .bottomLeading) {
                if let img = entry.thumbnail {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 118, height: 96)
                        .clipped()
                } else {
                    Color.white.opacity(0.08)
                        .frame(width: 118, height: 96)
                }

                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.75)],
                    startPoint: .center,
                    endPoint: .bottom
                )

                HStack(spacing: 4) {
                    Image(systemName: isFlashed ? "checkmark.circle.fill" : "camera.viewfinder")
                        .font(.system(size: 9))
                        .foregroundStyle(isFlashed ? accentGreen : .white.opacity(0.85))
                    Text(isFlashed ? L10n.t("Copié !", "Copied!") : title)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
            }
            .frame(width: 118, height: 96)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        isFlashed ? accentGreen : (isHovered ? Color.white.opacity(0.90) : Color.white.opacity(0.18)),
                        lineWidth: isHovered || isFlashed ? 1.8 : 0.8
                    )
            )
            .overlay(alignment: .topTrailing) {
                if isHovered {
                    Button {
                        viewModel.removeClipboardEntry(entry)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(Color.black.opacity(0.75)))
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                    .padding(5)
                    .help(L10n.t("Supprimer de l'historique", "Remove from history"))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .onTapGesture {
                viewModel.hideHoverPreview()
                viewModel.copyEntry(entry)
            }
            .onDrag {
                viewModel.hideHoverPreview()
                return NSItemProvider(object: url as NSURL)
            }

        case .text(let str):
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    Image(systemName: isFlashed ? "checkmark.circle.fill" : (str.hasPrefix("http") ? "link" : "doc.text"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(isFlashed ? accentGreen : accentBlue)
                    Text(isFlashed ? L10n.t("Copié !", "Copied!") : (str.hasPrefix("http") ? L10n.t("Lien", "Link") : L10n.t("Texte", "Text")))
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(isFlashed ? accentGreen : .white.opacity(0.65))
                    Spacer()
                }
                Text(str)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.90))
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(9)
            .frame(width: 118, height: 96, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(isFlashed ? accentGreen.opacity(0.18) : Color.white.opacity(isHovered ? 0.14 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        isFlashed ? accentGreen : (isHovered ? Color.white.opacity(0.85) : Color.white.opacity(0.14)),
                        lineWidth: isHovered || isFlashed ? 1.6 : 0.7
                    )
            )
            .overlay(alignment: .topTrailing) {
                if isHovered {
                    Button {
                        viewModel.removeClipboardEntry(entry)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(Color.black.opacity(0.75)))
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                    .padding(5)
                    .help(L10n.t("Supprimer de l'historique", "Remove from history"))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .onTapGesture {
                viewModel.copyEntry(entry)
            }
            .onDrag {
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

    private func handleConvertDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        var collected: [URL] = []
        let group = DispatchGroup()
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                group.enter()
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    defer { group.leave() }
                    if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                        collected.append(url)
                    } else if let url = item as? URL {
                        collected.append(url)
                    }
                }
            }
        }
        if accepted {
            group.notify(queue: .main) {
                viewModel.convertDroppedFiles(collected)
            }
        }
        return accepted
    }

    private func handleAirDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        let group = DispatchGroup()
        var collected: [URL] = []
        let lock = NSLock()

        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            accepted = true
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                let url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else if let direct = item as? URL {
                    url = direct
                } else {
                    url = nil
                }
                if let url {
                    lock.lock()
                    collected.append(url)
                    lock.unlock()
                }
            }
        }

        if accepted {
            group.notify(queue: .main) {
                viewModel.sendViaAirDrop(collected)
            }
        }
        return accepted
    }

    // MARK: - Tab 3: Pomodoro

    private var timerTab: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(viewModel.pomodoroPhase.label.uppercased())
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(pomodoroColor)
                        .tracking(0.8)

                    // 4-cycle indicator dots
                    HStack(spacing: 3) {
                        ForEach(0..<4, id: \.self) { i in
                            let filled = i < (viewModel.completedPomodoros % 4)
                            Circle()
                                .fill(filled ? accentCoral : Color.white.opacity(0.20))
                                .frame(width: 5, height: 5)
                        }
                    }

                    if !viewModel.isTimerRunning {
                        Text(L10n.t("↕ défiler", "↕ scroll"))
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                }

                let mins = viewModel.timerRemainingSeconds / 60
                let secs = viewModel.timerRemainingSeconds % 60

                HStack(spacing: 2) {
                    // Minutes scroll target
                    Text(String(format: "%02d", mins))
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(viewModel.isTimerRunning ? Color.clear : Color.white.opacity(0.07))
                        )
                        .overlay {
                            if !viewModel.isTimerRunning {
                                ScrollWheelOverlay { step in
                                    viewModel.adjustPomodoroTimer(deltaSeconds: step * 60)
                                }
                            }
                        }
                        .help(L10n.t("Défile ici pour régler les minutes", "Scroll here to adjust minutes"))

                    Text(":")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))

                    // Seconds scroll target
                    Text(String(format: "%02d", secs))
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(viewModel.isTimerRunning ? Color.clear : Color.white.opacity(0.07))
                        )
                        .overlay {
                            if !viewModel.isTimerRunning {
                                ScrollWheelOverlay { step in
                                    viewModel.adjustPomodoroTimer(deltaSeconds: step)
                                }
                            }
                        }
                        .help(L10n.t("Défile ici pour régler les secondes", "Scroll here to adjust seconds"))
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 8) {
                // Phase switcher pills
                HStack(spacing: 4) {
                    ForEach(PomodoroPhase.allCases) { phase in
                        let active = viewModel.pomodoroPhase == phase
                        Button {
                            viewModel.selectPomodoroPhase(phase, autoStart: false)
                        } label: {
                            Text("\(viewModel.durationMinutes(for: phase))m")
                                .font(.system(size: 10, weight: active ? .bold : .medium))
                                .foregroundStyle(active ? Color.black : Color.white.opacity(0.65))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(Capsule().fill(active ? Color.white : Color.white.opacity(0.10)))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Play/Pause + Skip + Reset controls
                HStack(spacing: 7) {
                    Button {
                        viewModel.toggleTimerPause()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: viewModel.isTimerRunning ? "pause.fill" : "play.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text(viewModel.isTimerRunning ? "Pause" : L10n.t("Lancer", "Start"))
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background(Capsule().fill(pomodoroColor))
                    }
                    .buttonStyle(.plain)

                    Button {
                        viewModel.skipToNextPomodoroPhase()
                    } label: {
                        Image(systemName: "forward.end.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Color.white.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .help(L10n.t("Phase suivante", "Next phase"))

                    Button {
                        viewModel.resetTimer()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Color.white.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .help(L10n.t("Réinitialiser", "Reset"))
                }
            }
        }
    }

    // MARK: - Tab 4: Simple Minuteur (with Trackpad Scroll ↕)

    private var quickTimerTab: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(L10n.t("MINUTEUR", "TIMER"))
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(accentAmber)
                        .tracking(0.8)
                    if !viewModel.isQuickTimerRunning {
                        Text(L10n.t("↕ défiler", "↕ scroll"))
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                }

                let mins = viewModel.quickTimerSeconds / 60
                let secs = viewModel.quickTimerSeconds % 60

                HStack(spacing: 2) {
                    // Minutes scroll target
                    Text(String(format: "%02d", mins))
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(viewModel.isQuickTimerRunning ? Color.clear : Color.white.opacity(0.07))
                        )
                        .overlay {
                            if !viewModel.isQuickTimerRunning {
                                ScrollWheelOverlay { step in
                                    viewModel.adjustQuickTimer(deltaSeconds: step * 60)
                                }
                            }
                        }
                        .help(L10n.t("Défile ici pour régler les minutes", "Scroll here to adjust minutes"))

                    Text(":")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))

                    // Seconds scroll target
                    Text(String(format: "%02d", secs))
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(viewModel.isQuickTimerRunning ? Color.clear : Color.white.opacity(0.07))
                        )
                        .overlay {
                            if !viewModel.isQuickTimerRunning {
                                ScrollWheelOverlay { step in
                                    viewModel.adjustQuickTimer(deltaSeconds: step)
                                }
                            }
                        }
                        .help(L10n.t("Défile ici pour régler les secondes", "Scroll here to adjust seconds"))
                }
            }

            Spacer()

            if viewModel.quickTimerSeconds > 0 {
                HStack(spacing: 8) {
                    Button {
                        viewModel.toggleQuickTimerPause()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: viewModel.isQuickTimerRunning ? "pause.fill" : "play.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text(viewModel.isQuickTimerRunning ? "Pause" : L10n.t("Lancer", "Start"))
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(Capsule().fill(accentAmber))
                    }
                    .buttonStyle(.plain)

                    Button {
                        viewModel.resetQuickTimer()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Color.white.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                }
            } else {
                HStack(spacing: 5) {
                    ForEach([5, 10, 15, 30], id: \.self) { mins in
                        Button {
                            viewModel.startQuickTimer(minutes: mins)
                        } label: {
                            Text("\(mins)m")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 7)
                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.13)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Drop Helper

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            accepted = true
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else if let direct = item as? URL {
                    url = direct
                } else {
                    url = nil
                }
                if let url {
                    Task { @MainActor in
                        viewModel.addDroppedURLs([url])
                    }
                }
            }
        }
        return accepted
    }
}

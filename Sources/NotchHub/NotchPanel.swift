import AppKit
import Combine
import SwiftUI

struct NotchGeometry {
    let notchWidth: CGFloat
    let notchHeight: CGFloat
    let screenFrame: CGRect

    static func current() -> NotchGeometry {
        let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? CGRect(x: 0, y: 0, width: 1512, height: 982)

        if let s = screen,
           let left = s.auxiliaryTopLeftArea,
           let right = s.auxiliaryTopRightArea {
            let gap = max(160, right.minX - left.maxX)
            let height = max(32, s.safeAreaInsets.top)
            return NotchGeometry(notchWidth: gap, notchHeight: height, screenFrame: frame)
        }

        // Clean fallback for external / non-notched displays (matches standard macOS menu bar height)
        let menuBarH = max(24, (screen?.frame.maxY ?? 0) - (screen?.visibleFrame.maxY ?? 0))
        return NotchGeometry(notchWidth: 196, notchHeight: min(32, menuBarH), screenFrame: frame)
    }
}

@MainActor
final class NotchWindowController {
    private let panel: NSPanel
    private let viewModel: DynamicIslandViewModel
    private var geometry: NotchGeometry
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var cancellables = Set<AnyCancellable>()

    private let panelWidth: CGFloat = 500
    private let panelHeight: CGFloat = 350

    private let expandedWidth: CGFloat = 456
    private let expandedHeight: CGFloat = 194
    private let playlistExpandedHeight: CGFloat = 326

    init(viewModel: DynamicIslandViewModel) {
        self.viewModel = viewModel
        self.geometry = NotchGeometry.current()

        let hostingView = NSHostingView(
            rootView: DynamicIslandView(
                viewModel: viewModel,
                notchWidth: geometry.notchWidth,
                notchHeight: geometry.notchHeight,
                expandedWidth: expandedWidth,
                expandedHeight: expandedHeight
            )
        )

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: panelWidth, height: panelHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        // Sit right over the menu bar / notch seamlessly
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = hostingView
        self.panel = panel

        positionPanel()
        panel.orderFrontRegardless()

        observeState()
        installMouseMonitors()
        observeScreenChanges()
    }

    private func positionPanel() {
        geometry = NotchGeometry.current()
        let x = geometry.screenFrame.midX - (panelWidth / 2.0)
        let y = geometry.screenFrame.maxY - panelHeight
        panel.setFrame(NSRect(x: round(x), y: round(y), width: panelWidth, height: panelHeight), display: true)
    }

    private func observeState() {
        viewModel.$isExpanded
            .receive(on: RunLoop.main)
            .sink { [weak self] expanded in
                guard let self else { return }
                self.panel.ignoresMouseEvents = !expanded
            }
            .store(in: &cancellables)
    }

    private func observeScreenChanges() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.positionPanel()
            }
        }
    }

    private func installMouseMonitors() {
        let handlePoint: (NSPoint, Bool) -> Void = { [weak self] mouseLoc, isDragging in
            guard let self else { return }

            let notchTriggerRect = NSRect(
                x: self.geometry.screenFrame.midX - (self.geometry.notchWidth / 2.0) - 24,
                y: self.geometry.screenFrame.maxY - self.geometry.notchHeight - 6,
                width: self.geometry.notchWidth + 48,
                height: self.geometry.notchHeight + 10
            )

            let activeExpandedHeight = (self.viewModel.showingPlaylist && self.viewModel.selectedTab == .browser)
                ? self.playlistExpandedHeight
                : self.expandedHeight

            let expandedHitRect = NSRect(
                x: self.geometry.screenFrame.midX - (self.expandedWidth / 2.0) - 10,
                y: self.geometry.screenFrame.maxY - activeExpandedHeight - 10,
                width: self.expandedWidth + 20,
                height: activeExpandedHeight + 14
            )

            if self.viewModel.isExpanded {
                if expandedHitRect.contains(mouseLoc) {
                    self.viewModel.cancelScheduledCollapse()
                } else {
                    self.viewModel.scheduleCollapse(delay: 0.35)
                }
            } else {
                if notchTriggerRect.contains(mouseLoc) {
                    if isDragging {
                        self.viewModel.selectedTab = .tray
                    }
                    self.viewModel.expand()
                }
            }
        }

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { event in
            let loc = NSEvent.mouseLocation
            let dragging = (event.type == .leftMouseDragged)
            Task { @MainActor in
                handlePoint(loc, dragging)
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { event in
            let loc = NSEvent.mouseLocation
            let dragging = (event.type == .leftMouseDragged)
            Task { @MainActor in
                handlePoint(loc, dragging)
            }
            return event
        }
    }
}

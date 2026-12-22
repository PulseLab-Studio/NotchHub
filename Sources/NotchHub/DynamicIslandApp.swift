import AppKit

@main
struct DynamicIslandApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var viewModel: DynamicIslandViewModel!
    private var notchController: NotchWindowController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        viewModel = DynamicIslandViewModel()
        notchController = NotchWindowController(viewModel: viewModel)
    }
}

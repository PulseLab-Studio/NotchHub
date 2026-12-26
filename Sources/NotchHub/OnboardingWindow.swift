import AppKit
import SwiftUI

enum L10n {
    static var isFrench: Bool {
        Locale.preferredLanguages.first?.lowercased().hasPrefix("fr") ?? false
    }

    static func t(_ fr: String, _ en: String) -> String {
        isFrench ? fr : en
    }
}

@MainActor
final class OnboardingWindowController {
    private var window: NSWindow?
    private unowned let viewModel: DynamicIslandViewModel

    init(viewModel: DynamicIslandViewModel) {
        self.viewModel = viewModel
    }

    func show() {
        if let existing = window {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 420),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        w.title = ""
        w.titlebarAppearsTransparent = true
        w.isReleasedWhenClosed = false
        w.center()
        w.contentViewController = NSHostingController(
            rootView: OnboardingView(viewModel: viewModel) { [weak w] in
                UserDefaults.standard.set(true, forKey: "di.onboarding.completed")
                w?.close()
            }
        )
        window = w
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

struct OnboardingView: View {
    @ObservedObject var viewModel: DynamicIslandViewModel
    var onFinish: () -> Void

    @State private var step = 0
    private let accentBlue = Color(red: 0.12, green: 0.48, blue: 0.96)
    private let accentGreen = Color(red: 0.08, green: 0.68, blue: 0.46)

    var body: some View {
        VStack(spacing: 20) {
            // Step indicator dots
            HStack(spacing: 6) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule()
                        .fill(i == step ? accentBlue : Color.primary.opacity(0.16))
                        .frame(width: i == step ? 22 : 7, height: 7)
                        .animation(.spring(response: 0.28), value: step)
                }
            }
            .padding(.top, 12)

            Spacer(minLength: 4)

            if step == 0 {
                VStack(spacing: 12) {
                    Image(systemName: "sparkles.rectangle.stack.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(accentBlue)
                    Text(L10n.t("Bienvenue dans NotchHub", "Welcome to NotchHub"))
                        .font(.system(size: 22, weight: .bold))
                        .multilineTextAlignment(.center)
                    Text(L10n.t(
                        "Transforme l'encoche de ton Mac en centre de contrôle : Média (Navigateurs, Spotify, Apple Music), Dépôt, AirDrop, Compresseur, OCR Vision, Historique flottant et Chrono.",
                        "Turn your Mac's notch into a control hub: Media (Browsers, Spotify, Apple Music), File Shelf, AirDrop, Compressor, Vision OCR, Floating Clipboard & Timer."
                    ))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                }
            } else if step == 1 {
                VStack(alignment: .leading, spacing: 12) {
                    Text(L10n.t("Choisis tes modules", "Pick your modules"))
                        .font(.system(size: 20, weight: .bold))
                    Text(L10n.t("Tu pourras tout modifier à tout moment dans les Réglages (⚙).", "You can change anything anytime in Settings (⚙)."))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)

                    VStack(spacing: 8) {
                        toggleRow(L10n.t("Dépôt & AirDrop Express", "File Shelf & AirDrop"), isOn: $viewModel.enableAirDrop)
                        toggleRow(L10n.t("Compresseur Express (Img/PDF/Vidéo)", "Express Compressor (Img/PDF/Video)"), isOn: $viewModel.enableCompressor)
                        toggleRow(L10n.t("OCR Vision (Copier texte d'image)", "Vision OCR (Copy text from image)"), isOn: $viewModel.enableOCR)
                        toggleRow(L10n.t("Historique Copiés & Captures", "Clipboard & Screenshot History"), isOn: $viewModel.enableClipboard)
                        toggleRow(L10n.t("Chrono (Pomodoro & Minuteur)", "Timer & Pomodoro"), isOn: $viewModel.enableChrono)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.05)))
                }
                .padding(.horizontal, 18)
            } else if step == 2 {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.on.clipboard.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(accentBlue)
                        Text(L10n.t("Copiés & Captures intelligents", "Smart Clipboard & Screenshots"))
                            .font(.system(size: 19, weight: .bold))
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        guideBullet(
                            icon: "camera.viewfinder",
                            color: accentBlue,
                            title: L10n.t("Capture automatique (⌘C / ⌘⇧3 / ⌘⇧4)", "Auto-capture (⌘C / ⌘⇧3 / ⌘⇧4)"),
                            subtitle: L10n.t("Tes textes, liens, images et captures d'écran s'ajoutent automatiquement dans ta pile.", "Texts, links, images and screenshots are saved automatically in your stack.")
                        )
                        guideBullet(
                            icon: "eye.fill",
                            color: accentGreen,
                            title: L10n.t("Grand aperçu au survol (0,4 s)", "Quick Preview on Hover (0.4s)"),
                            subtitle: L10n.t("Laisse ta souris sur n'importe quelle carte (image, texte ou lien) pour l'afficher en grand au centre.", "Hover over any card (image, text or link) to preview it large in the center of your screen.")
                        )
                        guideBullet(
                            icon: "hand.draw.fill",
                            color: .orange,
                            title: L10n.t("Glisser-déposer multiple (⌘+Clic), Bord & Raccourci", "Batch Drag & Drop (⌘+Click), Edge & Shortcut"),
                            subtitle: L10n.t("Maintiens ⌘ pour sélectionner plusieurs captures et les glisser ensemble d'un coup, ou révèle la pile au bord de l'écran / via ton raccourci.", "Hold ⌘ to select multiple screenshots and drag them all at once, or reveal the stack from the screen edge or your shortcut.")
                        )
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.05)))
                }
                .padding(.horizontal, 18)
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(accentGreen)
                    Text(L10n.t("Tout est prêt !", "You're all set!"))
                        .font(.system(size: 22, weight: .bold))
                    Text(L10n.t(
                        "Passe simplement ta souris sur l'encoche en haut de l'écran pour ouvrir ton îlot. Utilise ton raccourci clavier ou le bord d'écran pour ta liste d'historique.",
                        "Simply hover over the top notch to open your island. Use your keyboard shortcut or screen edge to reveal your floating clipboard history."
                    ))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                }
            }

            Spacer(minLength: 4)

            // Bottom Navigation Buttons
            HStack {
                if step > 0 {
                    Button(L10n.t("Retour", "Back")) {
                        withAnimation { step -= 1 }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }

                Spacer()

                Button {
                    if step < 3 {
                        withAnimation { step += 1 }
                    } else {
                        onFinish()
                    }
                } label: {
                    Text(step < 3 ? L10n.t("Continuer", "Continue") : L10n.t("Commencer", "Get Started"))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(step == 3 ? accentGreen : accentBlue))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 18)
        }
        .frame(width: 520, height: 420)
    }

    private func guideBullet(icon: String, color: Color, title: String, subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(color))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13, weight: .medium))
            Spacer()
            Toggle("", isOn: isOn)
                .toggleStyle(.switch)
                .tint(accentGreen)
                .labelsHidden()
        }
    }
}

import AppKit
import SwiftUI

@MainActor
final class DynamicIslandSettingsWindowController {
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
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 540),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        w.title = "Réglages — NotchHub"
        w.isReleasedWhenClosed = false
        w.center()
        w.contentViewController = NSHostingController(rootView: DynamicIslandSettingsView(viewModel: viewModel))
        window = w
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

struct DynamicIslandSettingsView: View {
    @ObservedObject var viewModel: DynamicIslandViewModel
    @Environment(\.colorScheme) private var colorScheme

    private var accentBlue: Color {
        colorScheme == .dark ? Color(red: 0.30, green: 0.64, blue: 1.0) : Color(red: 0.08, green: 0.42, blue: 0.88)
    }
    private var accentGreen: Color {
        colorScheme == .dark ? Color(red: 0.22, green: 0.84, blue: 0.60) : Color(red: 0.03, green: 0.56, blue: 0.36)
    }
    private var accentAmber: Color {
        colorScheme == .dark ? Color(red: 0.96, green: 0.68, blue: 0.24) : Color(red: 0.80, green: 0.46, blue: 0.04)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Header
                HStack(spacing: 12) {
                    Image(systemName: "sparkles.rectangle.stack.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(accentBlue)
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(accentBlue.opacity(0.14)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Réglages NotchHub")
                            .font(.system(size: 20, weight: .bold))
                        Text("Personnalise tes modules, ton historique flottant et ton convertisseur.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    Button {
                        NSApp.terminate(nil)
                    } label: {
                        Label("Quitter", systemImage: "power")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.red)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.red.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                    .help("Quitter NotchHub")
                }

                // Bandeau de soutien discret en haut des réglages
                HStack(spacing: 12) {
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.black.opacity(0.88))
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(red: 1.0, green: 0.87, blue: 0.0)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Soutenir PulseLab Studio")
                            .font(.system(size: 13, weight: .bold))
                        Text("NotchHub est 100 % gratuit et open source — un café aide à financer les mises à jour.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        if let url = URL(string: "https://buymeacoffee.com/pulselabstudio") {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Label("Offrir un café", systemImage: "heart.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.black.opacity(0.9))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Color(red: 1.0, green: 0.87, blue: 0.0)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(Color(red: 1.0, green: 0.87, blue: 0.0).opacity(colorScheme == .dark ? 0.10 : 0.14))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(Color(red: 1.0, green: 0.87, blue: 0.0).opacity(0.35), lineWidth: 1)
                )

                // 1. Modules actifs
                settingsCard(title: "MODULES ACTIFS") {
                    moduleRow("Dépôt temporaire", subtitle: "Zone de glisser-déposer rapide dans l'encoche", icon: "tray.and.arrow.down.fill", color: accentBlue, isOn: $viewModel.enableShelf)
                    Divider()
                    moduleRow("AirDrop Express", subtitle: "Envoyer des fichiers vers ton iPhone en 1 glissement", icon: "dot.radiowaves.left.and.right", color: accentBlue, isOn: $viewModel.enableAirDrop)
                    Divider()
                    moduleRow("Compresseur Express", subtitle: "Réduire le poids des images, PDF et vidéos par glisser-déposer", icon: "arrow.down.right.and.arrow.up.left", color: accentGreen, isOn: $viewModel.enableCompressor)
                    Divider()
                    moduleRow("Convertisseur", subtitle: "Convertir images, PDF, DOCX et vidéos par glisser-déposer", icon: "arrow.triangle.2.circlepath", color: accentBlue, isOn: $viewModel.enableConverter)
                    Divider()
                    moduleRow("OCR Texte (Vision)", subtitle: "Extraire le texte d'une capture d'écran hors-ligne", icon: "text.viewfinder", color: accentAmber, isOn: $viewModel.enableOCR)
                    Divider()
                    moduleRow("Historique Copiés & Captures", subtitle: "Retrouver tes copies (⌘C) et captures d'écran (⌘⇧4)", icon: "doc.on.clipboard", color: accentBlue, isOn: $viewModel.enableClipboard)
                    Divider()
                    moduleRow("Chrono (Pomodoro & Minuteur)", subtitle: "Minuteur et sessions Focus réglables au scroll", icon: "timer", color: .red, isOn: $viewModel.enableChrono)
                }

                // 2. Historique (Affichage, Bord & Raccourci)
                settingsCard(title: "HISTORIQUE (COPIÉS & CAPTURES)") {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Mode d'affichage")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Dans l'îlot ou en pile flottante qui apparaît automatiquement")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        HStack(spacing: 6) {
                            ForEach(HistoryDisplayMode.allCases) { mode in
                                let active = viewModel.historyDisplayMode == mode
                                Button {
                                    viewModel.historyDisplayMode = mode
                                } label: {
                                    Text(mode.rawValue)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(active ? .white : .primary.opacity(0.8))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(Capsule().fill(active ? accentBlue : Color.primary.opacity(0.08)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if viewModel.historyDisplayMode == .floating {
                        Divider()
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Position sur l'écran")
                                    .font(.system(size: 13, weight: .semibold))
                                Text("Pousse la souris contre ce bord pour faire apparaître la liste")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            HStack(spacing: 5) {
                                ForEach(HistoryScreenEdge.allCases) { edge in
                                    let active = viewModel.historyScreenEdge == edge
                                    Button {
                                        viewModel.historyScreenEdge = edge
                                    } label: {
                                        Text(edge.rawValue)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(active ? .white : .primary.opacity(0.8))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(Capsule().fill(active ? accentBlue : Color.primary.opacity(0.08)))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Divider()
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Raccourci clavier global")
                                    .font(.system(size: 13, weight: .semibold))
                                Text("Clique puis appuie sur ta combinaison (Échap annule, ⌫ efface)")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                viewModel.isRecordingHistoryShortcut.toggle()
                            } label: {
                                Text(viewModel.isRecordingHistoryShortcut ? "Appuie sur tes touches…" : (viewModel.historyShortcut?.displayString ?? "Définir un raccourci"))
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(viewModel.isRecordingHistoryShortcut ? .white : accentAmber)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(viewModel.isRecordingHistoryShortcut ? accentAmber : accentAmber.opacity(0.16)))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Divider()
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Dossier des captures d'écran")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Enregistrées directement ici sans passer par le Bureau")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            viewModel.openScreenshotsFolder()
                        } label: {
                            Label("Ouvrir dans le Finder", systemImage: "folder.fill")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(accentBlue)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(accentBlue.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // 3. Compresseur Express
                settingsCard(title: "COMPRESSEUR EXPRESS") {
                    HStack(spacing: 10) {
                        Label("Niveau de compression", systemImage: "slider.horizontal.3")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        HStack(spacing: 5) {
                            ForEach(CompressionLevel.allCases) { lvl in
                                let active = viewModel.compressionLevel == lvl
                                Button {
                                    viewModel.compressionLevel = lvl
                                } label: {
                                    Text(lvl.rawValue)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(active ? .white : .primary.opacity(0.8))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(active ? accentGreen : Color.primary.opacity(0.08)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    Text("Légère = haute qualité (1080p) • Équilibrée = meilleur compromis (1080p HEVC) • Maximale = poids minimum (720p). Ne crée jamais de fichier plus lourd que l'original.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                // 4. Convertisseur Express
                settingsCard(title: "CONVERTISSEUR EXPRESS") {
                    HStack {
                        Label("Format cible Images", systemImage: "photo")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        HStack(spacing: 5) {
                            ForEach(ImageTargetFormat.allCases) { fmt in
                                let active = viewModel.targetImageFormat == fmt
                                Button {
                                    viewModel.targetImageFormat = fmt
                                } label: {
                                    Text(fmt.rawValue)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(active ? .white : .primary.opacity(0.8))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(active ? accentGreen : Color.primary.opacity(0.08)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Divider()

                    HStack {
                        Label("Format cible Vidéos", systemImage: "film")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        HStack(spacing: 5) {
                            ForEach(VideoTargetFormat.allCases) { fmt in
                                let active = viewModel.targetVideoFormat == fmt
                                Button {
                                    viewModel.targetVideoFormat = fmt
                                } label: {
                                    Text(fmt.shortLabel)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(active ? .white : .primary.opacity(0.8))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(active ? accentBlue : Color.primary.opacity(0.08)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Divider()

                    HStack {
                        Label("Format cible PDF", systemImage: "doc.richtext")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        HStack(spacing: 5) {
                            ForEach(PDFTargetFormat.allCases) { fmt in
                                let active = viewModel.targetPDFFormat == fmt
                                Button {
                                    viewModel.targetPDFFormat = fmt
                                } label: {
                                    Text(fmt.rawValue)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(active ? .white : .primary.opacity(0.8))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(active ? accentAmber : Color.primary.opacity(0.08)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Text("Glisser un .docx / .doc / .rtf le convertit automatiquement en PDF. Choisir « PDF » pour Images convertit tes PNG/JPG en PDF (plusieurs images = 1 seul PDF).")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                // 4. Pauses Pomodoro
                settingsCard(title: "PAUSES POMODORO") {
                    HStack(spacing: 20) {
                        stepperRow("Pause courte", value: $viewModel.shortBreakMinutes, step: 1, color: accentGreen)
                        Divider().frame(height: 28)
                        stepperRow("Pause longue", value: $viewModel.longBreakMinutes, step: 5, color: accentBlue)
                    }
                    Text("Astuce : la durée Focus se règle directement en défilant ↕ sur le chrono dans l'îlot.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                // 5. Général
                settingsCard(title: "GÉNÉRAL") {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Lancer au démarrage")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Démarre automatiquement NotchHub à l'ouverture du Mac")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { viewModel.launchAtLogin },
                            set: { viewModel.setLaunchAtLogin($0) }
                        ))
                        .toggleStyle(.switch)
                        .tint(accentGreen)
                        .labelsHidden()
                    }

                    Divider()

                    HStack {
                        Button {
                            viewModel.openOnboardingWindow()
                        } label: {
                            Label("Revoir le guide de bienvenue", systemImage: "hand.wave.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(accentBlue)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(accentBlue.opacity(0.12)))
                        }
                        .buttonStyle(.plain)

                        Spacer()
                        Button {
                            NSApp.terminate(nil)
                        } label: {
                            Label("Quitter NotchHub", systemImage: "power")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.red)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(Color.red.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(22)
        }
        .frame(width: 560, height: 540)
    }

    private func settingsCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.primary.opacity(0.05)))
        }
    }

    private func moduleRow(_ title: String, subtitle: String, icon: String, color: Color, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(color))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .toggleStyle(.switch)
                .tint(accentGreen)
                .labelsHidden()
        }
    }

    private func stepperRow(_ label: String, value: Binding<Int>, step: Int, color: Color) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13, weight: .semibold))
            Spacer()
            HStack(spacing: 8) {
                Button { value.wrappedValue -= step } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.primary.opacity(0.08)))
                }
                .buttonStyle(.plain)

                Text("\(value.wrappedValue) min")
                    .font(.system(size: 13, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(color)
                    .frame(minWidth: 46)

                Button { value.wrappedValue += step } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.primary.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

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
        w.title = L10n.t("Réglages — NotchHub", "Settings — NotchHub")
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
                        Text(L10n.t("Réglages NotchHub", "NotchHub Settings"))
                            .font(.system(size: 20, weight: .bold))
                        Text(L10n.t("Personnalise tes modules, ton historique flottant et ton convertisseur.", "Customize your modules, floating stack, and converter."))
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    Button {
                        NSApp.terminate(nil)
                    } label: {
                        Label(L10n.t("Quitter", "Quit"), systemImage: "power")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.red)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.red.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                    .help(L10n.t("Quitter NotchHub", "Quit NotchHub"))
                }

                // Bandeau de soutien discret en haut des réglages
                HStack(spacing: 12) {
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.black.opacity(0.88))
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(red: 1.0, green: 0.87, blue: 0.0)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("Soutenir PulseLab Studio", "Support PulseLab Studio"))
                            .font(.system(size: 13, weight: .bold))
                        Text(L10n.t("NotchHub est 100 % gratuit et open source — un café aide à financer les mises à jour.", "NotchHub is 100% free & open source — a coffee helps fund future updates."))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        if let url = URL(string: "https://buymeacoffee.com/pulselabstudio") {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Label(L10n.t("Offrir un café", "Buy a Coffee"), systemImage: "heart.fill")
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
                settingsCard(title: L10n.t("MODULES ACTIFS", "ACTIVE MODULES")) {
                    moduleRow(L10n.t("Dépôt temporaire", "File Shelf"), subtitle: L10n.t("Zone de glisser-déposer rapide dans l'encoche", "Quick temporary drag-and-drop shelf in the notch"), icon: "tray.and.arrow.down.fill", color: accentBlue, isOn: $viewModel.enableShelf)
                    Divider()
                    moduleRow("AirDrop Express", subtitle: L10n.t("Envoyer des fichiers vers ton iPhone en 1 glissement", "Send files to your iPhone in one drag"), icon: "dot.radiowaves.left.and.right", color: accentBlue, isOn: $viewModel.enableAirDrop)
                    Divider()
                    moduleRow(L10n.t("Compresseur Express", "Express Compressor"), subtitle: L10n.t("Réduire le poids des images, PDF et vidéos par glisser-déposer", "Shrink images, PDFs, and videos via drag-and-drop"), icon: "arrow.down.right.and.arrow.up.left", color: accentGreen, isOn: $viewModel.enableCompressor)
                    Divider()
                    moduleRow(L10n.t("Convertisseur", "Format Converter"), subtitle: L10n.t("Convertir images, PDF, DOCX et vidéos par glisser-déposer", "Convert images, PDFs, DOCX, and videos offline"), icon: "arrow.triangle.2.circlepath", color: accentBlue, isOn: $viewModel.enableConverter)
                    Divider()
                    moduleRow(L10n.t("OCR Texte (Vision)", "Text OCR (Vision)"), subtitle: L10n.t("Extraire le texte d'une capture d'écran hors-ligne", "Extract text from any screenshot offline"), icon: "text.viewfinder", color: accentAmber, isOn: $viewModel.enableOCR)
                    Divider()
                    moduleRow(L10n.t("Historique Copiés & Captures", "Clipboard & Screenshot History"), subtitle: L10n.t("Retrouver tes copies (⌘C) et captures d'écran (⌘⇧3 / ⌘⇧4)", "Access your copies (⌘C) and screenshots (⌘⇧3 / ⌘⇧4)"), icon: "doc.on.clipboard", color: accentBlue, isOn: $viewModel.enableClipboard)
                    Divider()
                    moduleRow(L10n.t("Chrono (Pomodoro & Minuteur)", "Timer (Pomodoro & Countdown)"), subtitle: L10n.t("Minuteur et sessions Focus réglables au scroll", "Scroll-wheel timer and Focus sessions"), icon: "timer", color: .red, isOn: $viewModel.enableChrono)
                }

                // 2. Historique (Affichage, Bord & Raccourci)
                settingsCard(title: L10n.t("HISTORIQUE (COPIÉS & CAPTURES)", "HISTORY (CLIPBOARD & SCREENSHOTS)")) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.t("Mode d'affichage", "Display Mode"))
                                .font(.system(size: 13, weight: .semibold))
                            Text(L10n.t("Dans l'îlot ou en pile flottante qui apparaît automatiquement", "Inside the notch or as an auto-peeking floating stack"))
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
                                    Text(mode.displayName)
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
                                Text(L10n.t("Position sur l'écran", "Screen Edge"))
                                    .font(.system(size: 13, weight: .semibold))
                                Text(L10n.t("Pousse la souris contre ce bord pour faire apparaître la liste", "Push your cursor against this edge to reveal the stack"))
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
                                        Text(edge.displayName)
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
                                Text(L10n.t("Raccourci clavier global", "Global Keyboard Shortcut"))
                                    .font(.system(size: 13, weight: .semibold))
                                Text(L10n.t("Clique puis appuie sur ta combinaison (Échap annule, ⌫ efface)", "Click then press your shortcut (Esc cancels, ⌫ clears)"))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                viewModel.isRecordingHistoryShortcut.toggle()
                            } label: {
                                Text(viewModel.isRecordingHistoryShortcut ? L10n.t("Appuie sur tes touches…", "Press shortcut…") : (viewModel.historyShortcut?.displayString ?? L10n.t("Définir un raccourci", "Set Shortcut")))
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
                            Text(L10n.t("Dossier des captures d'écran", "Screenshots Folder"))
                                .font(.system(size: 13, weight: .semibold))
                            Text(L10n.t("Enregistrées directement ici sans passer par le Bureau", "Saved directly here without cluttering your Desktop"))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            viewModel.openScreenshotsFolder()
                        } label: {
                            Label(L10n.t("Ouvrir dans le Finder", "Reveal in Finder"), systemImage: "folder.fill")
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
                settingsCard(title: L10n.t("COMPRESSEUR EXPRESS", "EXPRESS COMPRESSOR")) {
                    HStack(spacing: 10) {
                        Label(L10n.t("Niveau de compression", "Compression Level"), systemImage: "slider.horizontal.3")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        HStack(spacing: 5) {
                            ForEach(CompressionLevel.allCases) { lvl in
                                let active = viewModel.compressionLevel == lvl
                                Button {
                                    viewModel.compressionLevel = lvl
                                } label: {
                                    Text(lvl.displayName)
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
                    Text(L10n.t("Légère = haute qualité (1080p) • Équilibrée = meilleur compromis (1080p HEVC) • Maximale = poids minimum (720p). Ne crée jamais de fichier plus lourd que l'original.", "Light = high quality (1080p) • Balanced = best ratio (1080p HEVC) • Maximum = smallest size (720p). Never outputs a file larger than the original."))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                // 4. Convertisseur Express
                settingsCard(title: L10n.t("CONVERTISSEUR EXPRESS", "EXPRESS CONVERTER")) {
                    HStack {
                        Label(L10n.t("Format cible Images", "Image Target Format"), systemImage: "photo")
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
                        Label(L10n.t("Format cible Vidéos", "Video Target Format"), systemImage: "film")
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
                        Label(L10n.t("Format cible PDF", "PDF Target Format"), systemImage: "doc.richtext")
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

                    Text(L10n.t("Glisser un .docx / .doc / .rtf le convertit automatiquement en PDF. Choisir « PDF » pour Images convertit tes PNG/JPG en PDF (plusieurs images = 1 seul PDF).", "Dropping a .docx / .doc / .rtf automatically converts it to PDF. Setting Image target to PDF merges dropped PNG/JPG images into a single PDF."))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                // 4. Pauses Pomodoro
                settingsCard(title: L10n.t("PAUSES POMODORO", "POMODORO BREAKS")) {
                    HStack(spacing: 20) {
                        stepperRow(L10n.t("Pause courte", "Short Break"), value: $viewModel.shortBreakMinutes, step: 1, color: accentGreen)
                        Divider().frame(height: 28)
                        stepperRow(L10n.t("Pause longue", "Long Break"), value: $viewModel.longBreakMinutes, step: 5, color: accentBlue)
                    }
                    Text(L10n.t("Astuce : la durée Focus se règle directement en défilant ↕ sur le chrono dans l'îlot.", "Tip: Scroll ↕ directly over the timer digits in the notch to adjust Focus duration."))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                // 5. Général
                settingsCard(title: L10n.t("GÉNÉRAL", "GENERAL")) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.t("Lancer au démarrage", "Launch at Login"))
                                .font(.system(size: 13, weight: .semibold))
                            Text(L10n.t("Démarre automatiquement NotchHub à l'ouverture du Mac", "Automatically start NotchHub when you log in"))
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
                            Label(L10n.t("Revoir le guide de bienvenue", "Show Welcome Guide"), systemImage: "hand.wave.fill")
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
                            Label(L10n.t("Quitter NotchHub", "Quit NotchHub"), systemImage: "power")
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

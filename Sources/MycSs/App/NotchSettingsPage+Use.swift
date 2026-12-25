import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The parts of the notch settings about when it steps aside and what the fingers do on it
/// (spec 029).
extension NotchSettingsPage {

    var gestures: some View {
        Section(tr("Gestos")) {
            Picker(tr("Dos dedos a los lados"), selection: $settings.notchSwipeSides) {
                ForEach(AppSettings.NotchSwipeSides.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Picker(tr("Dos dedos arriba y abajo"), selection: $settings.notchSwipeUpDown) {
                ForEach(AppSettings.NotchSwipeUpDown.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Text(tr("""
            Desliza dos dedos sobre la portada del notch abierto, o sobre el notch cerrado. Hacia la \
            izquierda pasa a la siguiente canción. En el calendario, a los lados se siguen moviendo los días.
            """))
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }

    var fullScreen: some View {
        Section(tr("Pantalla completa y apps")) {
            Picker(tr("En pantalla completa"), selection: $settings.notchFullScreen) {
                ForEach(AppSettings.NotchFullScreen.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Text(tr("""
            Se aplica a la pantalla que tiene la app a pantalla completa. Con «Solo al señalar» no se \
            ve nada en reposo, y los avisos y el volumen salen un momento. Con «Oculto», las teclas de \
            volumen y las notificaciones vuelven a ser las de macOS.
            """))
            .font(.callout)
            .foregroundStyle(.secondary)

            LabeledContent(tr("Ocultar con estas apps")) {
                AppPicker(title: tr("Añadir app"), exclude: settings.notchExcludedApps) { url in
                    guard let id = Bundle(url: url)?.bundleIdentifier, !settings.notchExcludedApps.contains(id) else { return }
                    settings.notchExcludedApps.append(id)
                }
            }
            ForEach(settings.notchExcludedApps, id: \.self) { id in
                HStack(spacing: 8) {
                    if let icon = NotchNotification.icon(for: id) {
                        Image(nsImage: icon).resizable().frame(width: 20, height: 20)
                    }
                    Text(NotchNotification.appName(for: id))
                    Spacer()
                    Button {
                        settings.notchExcludedApps.removeAll { $0 == id }
                    } label: {
                        Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(tr("Quitar"))
                }
            }
            Text(tr("Mientras una de ellas está delante no hay notch en ninguna pantalla: útil para juegos y presentaciones."))
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}

/// A menu with the apps that are open, and any other from the disk.
struct AppPicker: View {
    let title: String
    /// The bundle identifiers that are already chosen.
    var exclude: [String] = []
    let pick: (URL) -> Void

    private var open: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleURL != nil && !exclude.contains($0.bundleIdentifier ?? "") }
            .sorted { ($0.localizedName ?? "").localizedStandardCompare($1.localizedName ?? "") == .orderedAscending }
    }

    var body: some View {
        Menu(title) {
            ForEach(open, id: \.processIdentifier) { app in
                Button(app.localizedName ?? "") { if let url = app.bundleURL { pick(url) } }
            }
            Divider()
            Button(tr("Elegir otra…")) {
                let panel = NSOpenPanel()
                panel.allowedContentTypes = [.application]
                panel.directoryURL = URL(fileURLWithPath: "/Applications")
                if panel.runModal() == .OK, let url = panel.url { pick(url) }
            }
        }
        .fixedSize()
    }
}

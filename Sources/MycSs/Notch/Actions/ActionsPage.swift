import SwiftUI

/// The user's shortcuts, in two rows of eight (spec 030).
struct ActionsPage: View {

    let actions: ActionsModel
    @Bindable var notch: NotchModel
    @Bindable var awake = KeepAwake.shared

    var body: some View {
        let list = Array(actions.actions.prefix(QuickAction.limit))
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 8)
        LazyVGrid(columns: columns, alignment: .leading, spacing: 4) {
            ForEach(Array(list.enumerated()), id: \.element.id) { index, action in
                tile(action, index)
            }
            if list.count < QuickAction.limit {
                Button {
                    SettingsWindowController.shared.show(notchTab: .actions)
                    notch.close("the settings")
                } label: {
                    label(tr("Añadir"), isOn: false) {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.5))
                            .frame(width: 34, height: 34)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(.white.opacity(0.22), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                    }
                }
                .buttonStyle(NotchPress(scale: 0.9))
                .probe("action.add")
            }
        }
        .frame(maxHeight: .infinity, alignment: list.count < 8 ? .center : .top)
    }

    private func tile(_ action: QuickAction, _ index: Int) -> some View {
        let isOn = action.systemAction == .keepAwake && awake.isOn
        return Button {
            NotchHaptics.tick()
            if actions.run(action) { notch.close("a shortcut") }
        } label: {
            label(action.title, isOn: isOn) { ActionIcon(action: action, isOn: isOn, size: 34) }
        }
        .buttonStyle(NotchPress(scale: 0.9))
        .help(action.title)
        .probe("action.\(index)")
    }

    private func label(_ text: String, isOn: Bool, @ViewBuilder icon: () -> some View) -> some View {
        VStack(spacing: 4) {
            icon()
            Text(text)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(isOn ? brandYellow : .white.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 56)
    }
}

/// The icon of an app or a file, or a symbol on a tile.
struct ActionIcon: View {
    let action: QuickAction
    var isOn = false
    var size: CGFloat = 34

    var body: some View {
        if action.kind == .app || action.kind == .file {
            Image(nsImage: NSWorkspace.shared.icon(forFile: action.value))
                .resizable()
                .frame(width: size, height: size)
        } else {
            Image(systemName: action.symbol)
                .font(.system(size: size * 0.47, weight: .semibold))
                .foregroundStyle(isOn ? .black.opacity(0.85) : .white.opacity(0.9))
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
                    .fill(isOn ? AnyShapeStyle(brandYellow) : AnyShapeStyle(tint.opacity(0.32))))
        }
    }

    private var tint: Color {
        switch action.kind {
        case .link: return Color(red: 0.42, green: 0.74, blue: 1)
        case .shortcut: return Color(red: 1, green: 0.5, blue: 0.62)
        default: return Color(white: 0.6)
        }
    }
}

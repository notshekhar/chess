import SwiftUI

/// Which engine does a job: a chip naming it, opening a list of the
/// installed engines and a way to get more (Settings > Engines).
struct EnginePicker: View {
    @Environment(AppState.self) private var state
    let picked: String
    let pick: (String) -> Void
    @State private var open = false
    @State private var hovering = false

    var body: some View {
        Button { open.toggle() } label: {
            HStack(spacing: 5) {
                Text(label).font(Theme.ui(12, .medium)).foregroundStyle(Theme.text).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .bold)).foregroundStyle(Theme.dim)
            }
            .padding(.horizontal, 9).frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(hovering ? Theme.raised : Theme.well))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .pointerCursor()
        .popover(isPresented: $open, arrowEdge: .bottom) { list }
    }

    /// A pick that isn't installed any more searches on the installed Stockfish, so it reads that way.
    private var label: String {
        guard let info = state.engineInfo(picked), info.installed else { return "Installed Stockfish" }
        return info.name
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("ENGINE").font(Theme.caps(9.5)).tracking(1).foregroundStyle(Theme.faint).padding(.horizontal, 8).padding(.bottom, 2)
            ForEach(state.installedEngines) { info in
                Button { pick(info.id); open = false } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(info.name)
                            if let version = info.version { Text(version).font(Theme.ui(10.5)).foregroundStyle(Theme.faint) }
                        }
                        Spacer()
                        if info.id == picked { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) }
                    }
                    .frame(width: 210)
                }
                .buttonStyle(MenuRowStyle())
            }
            Rectangle().fill(Theme.hairline).frame(height: 1).padding(.vertical, 6)
            Button { state.settingsSection = .engines; open = false } label: {
                HStack {
                    Text("Get more engines…")
                    Spacer()
                    Image(systemName: "arrow.down.circle").font(.system(size: 11, weight: .semibold))
                }
                .frame(width: 210)
            }
            .buttonStyle(MenuRowStyle())
        }
        .padding(8)
        .background(Theme.card)
    }
}

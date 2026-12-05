import SwiftUI
import AppKit
import UniformTypeIdentifiers

enum PillTone {
    case redSolid
    case red
    case orange
    case greenSolid
    case green
    case taohuoSolid
    case taohuo
    case purple
    case teal
    case blue
    case gray
    case grayDashed
}

struct StatusPill: View {
    let text: String
    let tone: PillTone
    var icon: String? = nil
    var showDot: Bool = false
    var compact: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let p = Palette(colorScheme: colorScheme)
        let style = colors(for: tone, palette: p)

        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: compact ? 8.5 : 9.5, weight: .semibold))
            } else if showDot {
                Circle()
                    .fill(tone == .grayDashed ? Color.clear : style.fg)
                    .overlay(
                        Circle()
                            .stroke(style.fg, lineWidth: tone == .grayDashed ? 1.3 : 0)
                    )
                    .frame(width: 6, height: 6)
            }
            Text(text)
                .font(.system(size: compact ? 10 : 11, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(style.fg)
        .padding(.horizontal, compact ? 6 : 8)
        .padding(.vertical, compact ? 1.5 : 2.5)
        .background(
            Capsule().fill(style.bg)
        )
        .overlay(
            Capsule()
                .stroke(
                    style.border,
                    style: StrokeStyle(lineWidth: 1, dash: tone == .grayDashed ? [3, 2] : [])
                )
        )
    }

    private func colors(for tone: PillTone, palette p: Palette) -> (fg: Color, bg: Color, border: Color) {
        switch tone {
        case .redSolid:    return (.white, p.redSolid, p.redBorder)
        case .red:         return (p.redText, p.redBg, p.redBorder)
        case .orange:      return (p.orangeText, p.orangeBg, p.orangeBorder)
        case .greenSolid:  return (.white, p.greenSolid, p.greenBorder)
        case .green:       return (p.greenText, p.greenBg, p.greenBorder)
        case .taohuoSolid: return (.white, p.taohuoSolid, p.taohuoBorder)
        case .taohuo:      return (p.taohuoText, p.taohuoBg, p.taohuoBorder)
        case .purple:      return (p.purpleText, p.purpleBg, p.purpleBorder)
        case .teal:        return (p.tealText, p.tealBg, p.tealBorder)
        case .blue:        return (p.accent, p.accentBg, p.accentBorder)
        case .gray:        return (p.grayPillText, p.grayPillBg, p.grayPillBorder)
        case .grayDashed:  return (p.grayPillText, p.grayPillBg.opacity(0.65), p.grayPillBorder)
        }
    }
}

struct KeyValueRow: View {
    let key: String
    let value: String
    var valueColor: Color? = nil
    var monospaced: Bool = false
    var italic: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let p = Palette(colorScheme: colorScheme)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(key)
                .font(.system(size: 11.5))
                .foregroundStyle(p.inkMuted)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 4)
            Text(value)
                .font(monospaced ? .system(size: 11.5, weight: .semibold, design: .monospaced) : .system(size: 11.5, weight: italic ? .regular : .semibold))
                .italic(italic)
                .foregroundStyle(valueColor ?? p.ink)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }
}

/// Read-only macOS file picker using NSOpenPanel.
@MainActor
enum FilePickerHelper {
    static func pickFile(title: String, message: String, extensions: [String]) -> URL? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.message = message
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.allowedContentTypes = extensions.compactMap { UTType(filenameExtension: $0) }
        return panel.runModal() == .OK ? panel.url : nil
    }
}

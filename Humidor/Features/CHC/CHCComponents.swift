import SwiftUI
import UIKit

struct CHCPageHead: View {
    var title: String? = nil
    let detail: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title, !title.isEmpty {
                Text(title)
                    .font(HumidorFont.display(.title, weight: .regular))
                    .foregroundStyle(CHCTheme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(detail)
                .font(HumidorFont.body(.body))
                .foregroundStyle(CHCTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                CHCButton(title: actionTitle, kind: .primary, action: action)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
    }
}

extension View {
    /// Native navigation chrome that keeps the CHC palette on grouped iOS screens.
    func chcNavigationChrome() -> some View {
        self
            .toolbarBackground(CHCTheme.sidebar.opacity(0.94), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(.ultraThinMaterial, for: .tabBar)
            .toolbarBackground(.visible, for: .tabBar)
            .toolbarColorScheme(.dark, for: .tabBar)
            .tint(CHCTheme.gold)
    }
}

enum CHCButtonKind {
    case normal, primary, subtle, danger
}

struct CHCButton: View {
    let title: String
    var kind: CHCButtonKind = .normal
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(HumidorFont.body(15, weight: .semibold))
                .foregroundStyle(foreground)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(background)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(border, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var foreground: Color {
        switch kind {
        case .primary: return CHCTheme.goldInk
        case .danger: return CHCTheme.red
        case .subtle, .normal: return CHCTheme.text
        }
    }

    private var background: Color {
        switch kind {
        case .primary: return CHCTheme.gold
        case .subtle: return .clear
        case .normal, .danger: return CHCTheme.panel2
        }
    }

    private var border: Color {
        kind == .primary ? CHCTheme.gold : CHCTheme.line
    }
}

struct CHCBadge: View {
    enum Tone { case gold, green, gray, red }
    let text: String
    var tone: Tone = .gold

    var body: some View {
        Text(text)
            .font(HumidorFont.body(12, weight: .semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(background)
            .overlay(Capsule().stroke(border, lineWidth: 1))
            .clipShape(Capsule())
    }

    private var foreground: Color {
        switch tone {
        case .gold: return CHCTheme.gold
        case .green: return CHCTheme.greenText
        case .gray: return CHCTheme.grayText
        case .red: return CHCTheme.red
        }
    }

    private var background: Color {
        switch tone {
        case .gold: return CHCTheme.badge
        case .green: return CHCTheme.greenBadge
        case .gray: return CHCTheme.grayBadge
        case .red: return CHCTheme.redBadge
        }
    }

    private var border: Color {
        switch tone {
        case .gold: return CHCTheme.badgeLine
        case .green: return CHCTheme.greenLine
        case .gray: return CHCTheme.grayLine
        case .red: return CHCTheme.redLine
        }
    }
}

struct CHCTagList: View {
    let tags: [String]
    let english: Bool

    var body: some View {
        CHCFlow(spacing: 5) {
            ForEach(tags, id: \.self) { tag in
                Text(CHCCopy.tag(tag, english: english))
                    .font(HumidorFont.body(13))
                    .foregroundStyle(CHCTheme.tagText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(CHCTheme.tag)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
        }
    }
}

struct CHCBarRow: View {
    let label: String
    let valueText: String
    let fraction: Double

    var body: some View {
        HStack(spacing: 10) {
            Text(label)
                .font(HumidorFont.body(13))
                .foregroundStyle(CHCTheme.muted)
                .frame(width: 90, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(CHCTheme.barTrack)
                    Capsule()
                        .fill(CHCTheme.gold)
                        .frame(width: max(0, geo.size.width * min(1, max(0, fraction))))
                }
            }
            .frame(height: 6)
            Text(valueText)
                .font(HumidorFont.body(13))
                .foregroundStyle(CHCTheme.muted)
                .frame(width: 32, alignment: .trailing)
        }
    }
}

struct CHCPanel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CHCTheme.panel)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(CHCTheme.line, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct CHCField: View {
    let title: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(HumidorFont.body(14))
                .foregroundStyle(CHCTheme.muted)
            TextField("", text: $text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(HumidorFont.body(16))
                .foregroundStyle(CHCTheme.text)
                .padding(.horizontal, 12)
                .frame(minHeight: 43)
                .background(CHCTheme.field)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(CHCTheme.line, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}

struct CHCNotice: View {
    let text: String

    var body: some View {
        Text(text)
            .font(HumidorFont.body(14))
            .foregroundStyle(CHCTheme.noticeText)
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CHCTheme.notice)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(CHCTheme.noticeLine, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct CHCEmpty: View {
    let text: String

    var body: some View {
        Text(text)
            .font(HumidorFont.body(15))
            .foregroundStyle(CHCTheme.muted)
            .multilineTextAlignment(.center)
            .padding(30)
            .frame(maxWidth: .infinity)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(CHCTheme.line, style: StrokeStyle(lineWidth: 1, dash: [5]))
            )
    }
}

struct CHCScore: View {
    let value: String
    var suffix: String = "/ 10"

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value)
                .font(HumidorFont.display(28, weight: .regular))
                .foregroundStyle(CHCTheme.gold)
            if !suffix.isEmpty {
                Text(suffix)
                    .font(HumidorFont.body(13))
                    .foregroundStyle(CHCTheme.muted)
            }
        }
    }
}

/// Simple wrapping layout for flavor tags.
struct CHCFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal: proposal, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(proposal: proposal, subviews: subviews)
        for (index, origin) in result.origins.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                proposal: .unspecified
            )
        }
    }

    private func arrange(proposal: ProposedViewSize, subviews: Subviews) -> (origins: [CGPoint], size: CGSize) {
        let maxWidth = proposal.width ?? .infinity
        var origins: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var width: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
            width = max(width, x - spacing)
        }
        return (origins, CGSize(width: width, height: y + rowHeight))
    }
}

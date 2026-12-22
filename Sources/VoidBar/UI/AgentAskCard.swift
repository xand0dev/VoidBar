import SwiftUI

/// A permission request with everything needed to judge it: who asks, which
/// tool, and the whole command, to scroll when it is long.
struct AgentAskCard: View {
    let ask: AgentAsk
    let project: String
    let others: Int
    let answer: (AgentAskServer.Answer) -> Void

    /// Off for a moment after a request appears, so a click meant for the
    /// previous one cannot approve the next unread.
    @State private var armed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "hand.raised.fill").foregroundStyle(Theme.warning)
                Text(localized("%1$@ wants to use %2$@", project, ask.tool))
                    .foregroundStyle(Theme.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .font(Theme.captionEmphasis)

            ScrollView {
                // Escapes would hide what a command really does.
                Text(verbatim: Self.visible(ask.text))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.07)))

            HStack(spacing: 8) {
                button(localized("Deny"), .deny, fill: Color.white.opacity(0.14), text: Theme.primary)
                button(localized("Allow"), .allow, fill: Color.white.opacity(0.92), text: .black)
                Spacer(minLength: 0)
                if others > 0 {
                    Text(localized("%d more waiting", others))
                        .font(Theme.footnote)
                        .foregroundStyle(Theme.tertiary)
                }
            }
        }
        .task(id: ask.id) {
            armed = false
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { armed = true }
        }
    }

    private func button(_ title: String, _ value: AgentAskServer.Answer, fill: Color, text: Color) -> some View {
        Button { if armed { answer(value) } } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(text)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Capsule().fill(fill))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .opacity(armed ? 1 : 0.5)
    }

    /// Spells out characters that would not show, or would reorder the text
    /// around them, so the command reads as it will run.
    nonisolated static func visible(_ text: String) -> String {
        var out = ""
        for scalar in text.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .control where scalar != "\n" && scalar != "\t", .format, .lineSeparator, .paragraphSeparator:
                out += "<U+" + String(scalar.value, radix: 16, uppercase: true) + ">"
            default:
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }
}

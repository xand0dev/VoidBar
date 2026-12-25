import SwiftUI

/// A permission request with everything needed to judge it: who asks, which
/// tool, and the whole command, to scroll when it is long.
struct AgentAskCard: View {
    let ask: AgentAsk
    let project: String
    let others: Int
    /// The thread it belongs to, for requests of T3 Code.
    var link: T3Link?
    let answer: (AgentAskServer.Answer) -> Void

    /// Off for a moment after a request appears, so a click meant for the
    /// previous one cannot approve the next unread.
    @State private var armed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "hand.raised.fill").foregroundStyle(Theme.warning)
                Text(ask.tool.isEmpty
                     ? localized("%@ needs you", project)
                     : localized("%1$@ wants to use %2$@", project, ask.tool))
                    .foregroundStyle(Theme.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .font(Theme.captionEmphasis)

            ScrollView {
                // Escapes would hide what a command really does.
                Text(verbatim: ask.text.isEmpty ? localized("This one can only be answered in T3 Code.") : Self.visible(ask.text))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.07)))

            HStack(spacing: 8) {
                if let request = ask.t3 {
                    if case .approval(let decisions) = request.kind {
                        ForEach(decisions, id: \.self) { decision in
                            AgentPill(title: Self.title(decision), prominent: decision == .accept) {
                                if armed { withAnimation(.snappy) { T3CodeStore.shared.decide(request, decision) } }
                            }
                            .opacity(armed ? 1 : 0.5)
                        }
                        openButton(request, compact: true)
                    } else {
                        openButton(request, compact: false)
                    }
                } else {
                    button(localized("Deny"), .deny, fill: Color.white.opacity(0.14), text: Theme.primary)
                    button(localized("Allow"), .allow, fill: Color.white.opacity(0.92), text: .black)
                }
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

    private static func title(_ decision: T3Ask.Decision) -> String {
        switch decision {
        case .decline: return localized("Deny")
        case .accept: return localized("Allow")
        case .acceptForSession: return localized("Allow for session")
        }
    }

    @ViewBuilder
    private func openButton(_ request: T3Ask, compact: Bool) -> some View {
        if compact {
            Button { T3CodeStore.open(request.threadID, link: link) } label: {
                Image(systemName: "arrow.up.forward.app")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.secondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Theme.surface))
            }
            .buttonStyle(.plain)
            .help(localized("Open in T3 Code"))
            .accessibilityLabel(localized("Open in T3 Code"))
        } else {
            AgentPill(title: localized("Open in T3 Code"), prominent: true) {
                T3CodeStore.open(request.threadID, link: link)
            }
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

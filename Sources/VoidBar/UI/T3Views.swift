import SwiftUI

/// A white pill or a quiet one: the two weights of button on agent cards.
struct AgentPill: View {
    let title: String
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .foregroundStyle(prominent ? Color.black : Theme.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(prominent ? 0.92 : 0.14)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// A one-line field in the panel. The panel only takes the keyboard when the
/// field is clicked, so opening an agent never steals typing from the window
/// underneath.
struct AgentField: View {
    let prompt: String
    @Binding var text: String
    @Binding var wantsKeyboard: Bool
    let submit: () -> Void

    @FocusState private var focused: Bool

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        HStack(spacing: 6) {
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.white)
                .tint(Theme.secondary)
                .focused($focused)
                .onSubmit { if !isEmpty { submit() } }
                .onKeyPress(.escape) {
                    wantsKeyboard = false
                    return .handled
                }
            Button { if !isEmpty { submit() } } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(isEmpty ? Theme.tertiary : Color.black)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(isEmpty ? Theme.surface : Color.white.opacity(0.92)))
            }
            .buttonStyle(.plain)
            .disabled(isEmpty)
            .help(localized("Send"))
            .accessibilityLabel(localized("Send"))
        }
        .padding(.leading, 11)
        .padding(.trailing, 4)
        .frame(height: 28)
        .background(Capsule().fill(Theme.surface))
        .overlay(Capsule().strokeBorder(Color.white.opacity(focused ? 0.22 : 0.08), lineWidth: 0.75))
        .contentShape(Capsule())
        // The first click asks for the keyboard; the caret follows it.
        .simultaneousGesture(TapGesture().onEnded {
            wantsKeyboard = true
            DispatchQueue.main.async { focused = true }
        })
        .onChange(of: wantsKeyboard) { _, wants in focused = wants }
    }
}

/// Under a thread's journey: what can be done with it from the notch.
struct T3ThreadBar: View {
    let session: AgentSession
    @ObservedObject var t3: T3CodeStore
    @Binding var wantsKeyboard: Bool

    @State private var draft = ""
    @State private var sending = false
    /// Said for a moment after a message was taken.
    @State private var sent = false

    var body: some View {
        HStack(spacing: 8) {
            AgentField(prompt: prompt, text: $draft, wantsKeyboard: $wantsKeyboard, submit: send)
                .disabled(sending)
            if session.t3?.runID != nil {
                AgentPill(title: localized("Stop")) { t3.stopRun(session) }
                    .help(localized("Stop this turn"))
            }
            AgentPill(title: localized("Open in T3 Code")) { T3CodeStore.open(session.sessionID, link: session.t3) }
        }
        .padding(.horizontal, 10)
    }

    private var prompt: String {
        if t3.actionFailed { return localized("T3 Code did not take it. Try again.") }
        if sent { return localized("Sent") }
        return session.recordedState.isActive ? localized("Message for after this turn…") : localized("Message this agent…")
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending else { return }
        sending = true
        Task {
            if await t3.say(text, to: session) {
                draft = ""
                sent = true
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    sent = false
                }
            }
            sending = false
        }
    }
}

/// The questions of a thread, one at a time: a click answers, several
/// choices are confirmed, and there is a field when the agent takes words.
struct T3QuestionCard: View {
    let ask: AgentAsk
    let request: T3Ask
    let questions: [T3Question]
    let project: String
    let others: Int
    let link: T3Link?
    @ObservedObject var t3: T3CodeStore
    @Binding var wantsKeyboard: Bool

    @State private var index = 0
    @State private var answers: [String: T3Answer] = [:]
    @State private var picked: [String] = []
    @State private var draft = ""
    /// Off for a moment after a question appears, as on the permission card.
    @State private var armed = false

    private var question: T3Question { questions[min(index, questions.count - 1)] }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "questionmark.bubble.fill").foregroundStyle(Theme.warning)
                Text(localized("%@ asks", project)).foregroundStyle(Theme.primary).lineLimit(1)
                Spacer(minLength: 0)
                if questions.count > 1 {
                    Text(verbatim: "\(index + 1)/\(questions.count)").foregroundStyle(Theme.tertiary).monospacedDigit()
                } else if others > 0 {
                    Text(localized("%d more waiting", others)).foregroundStyle(Theme.tertiary)
                }
            }
            .font(Theme.captionEmphasis)

            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: AgentAskCard.visible(question.text))
                        .font(Theme.bodyEmphasis)
                        .foregroundStyle(Theme.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 2)
                    ForEach(question.options) { option in row(option) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)

            HStack(spacing: 8) {
                if question.allowsText, !(question.multiSelect && question.required) {
                    AgentField(prompt: localized("Your own answer…"), text: $draft, wantsKeyboard: $wantsKeyboard) {
                        settle(.one(draft.trimmingCharacters(in: .whitespacesAndNewlines)))
                    }
                }
                if question.multiSelect {
                    AgentPill(title: isLast ? localized("Answer") : localized("Next"), prominent: true) {
                        settle(.many(picked))
                    }
                    .disabled(picked.count < question.minSelections)
                    .opacity(picked.count < question.minSelections ? 0.4 : 1)
                }
                AgentPill(title: localized("Open in T3 Code")) { T3CodeStore.open(request.threadID, link: link) }
            }
        }
        .task(id: "\(ask.id)/\(index)") {
            armed = false
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { armed = true }
        }
    }

    private var isLast: Bool { index >= questions.count - 1 }

    private func row(_ option: T3Question.Option) -> some View {
        let isPicked = picked.contains(option.value)
        return Button {
            guard armed else { return }
            if question.multiSelect {
                if isPicked { picked.removeAll { $0 == option.value } } else { picked.append(option.value) }
            } else {
                settle(.one(option.value))
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if question.multiSelect {
                    Image(systemName: isPicked ? "checkmark.square.fill" : "square")
                        .font(.system(size: 11))
                        .foregroundStyle(isPicked ? Theme.primary : Theme.tertiary)
                }
                Text(verbatim: AgentAskCard.visible(option.label))
                    .font(Theme.bodyEmphasis)
                    .foregroundStyle(Theme.primary)
                    .layoutPriority(1)
                if let detail = option.detail {
                    Text(verbatim: AgentAskCard.visible(detail))
                        .font(Theme.caption)
                        .foregroundStyle(Theme.tertiary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isPicked ? Theme.surfaceActive : Theme.surface))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(armed ? 1 : 0.6)
        .help(option.detail ?? "")
    }

    private func settle(_ answer: T3Answer) {
        answers[question.id] = answer
        picked = []
        draft = ""
        if isLast {
            wantsKeyboard = false
            withAnimation(.snappy) { t3.answer(request, answers) }
        } else {
            index += 1
        }
    }
}

/// Connect, or what the connection is doing: the T3 Code row in Preferences
/// and the button on the empty stage.
enum T3Format {
    static func status(_ status: T3Status) -> String {
        switch status {
        case .off: return localized("Not connected")
        case .notRunning: return localized("T3 Code is closed")
        case .connecting: return localized("Connecting…")
        case .connected: return localized("On")
        case .expired: return localized("Connect again")
        case .incompatible: return localized("Needs a VoidBar update")
        }
    }

    static func problem(_ problem: T3CodeStore.Problem) -> String {
        switch problem {
        case .notInstalled: return localized("T3 Code was not found on this Mac.")
        case .notRunning: return localized("Open T3 Code first, then connect.")
        case .failed: return localized("T3 Code did not give a key. Update it and try again.")
        case .notRevoked: return localized("Disconnected here. Remove VoidBar in T3 Code's settings too: it could not be reached.")
        }
    }
}

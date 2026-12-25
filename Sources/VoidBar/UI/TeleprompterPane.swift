import SwiftUI

struct TeleprompterPane: View {
    @ObservedObject var store: TeleprompterStore
    @FocusState private var isFocused: Bool
    
    // For auto-scrolling
    @State private var offset: CGFloat = 0
    /// How far the text can travel before its last line passes the middle.
    @State private var length: CGFloat = 0
    @State private var timer: Timer?

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .top) {
                if store.isPlaying {
                    // Playing mode: auto-scrolling text, starting mid-card.
                    GeometryReader { geo in
                        ScrollView(.vertical, showsIndicators: false) {
                            Text(store.text)
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundStyle(Theme.primary)
                                .multilineTextAlignment(.center)
                                .lineSpacing(4)
                                .padding(.horizontal, 20)
                                .background(
                                    GeometryReader { text in
                                        Color.clear
                                            .onAppear { length = text.size.height }
                                            .onChange(of: text.size.height) { _, height in length = height }
                                    }
                                )
                                .padding(.vertical, geo.size.height / 2)
                                .offset(y: -offset)
                                .frame(maxWidth: .infinity)
                        }
                        .disabled(true) // No manual scrolling while playing.
                    }
                    // The reading line: text is sharpest at the middle.
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0),
                                .init(color: .black, location: 0.3),
                                .init(color: .black, location: 0.7),
                                .init(color: .clear, location: 1),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                } else {
                    TextEditor(text: $store.text)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.primary)
                        .lineSpacing(3)
                        .scrollContentBackground(.hidden)
                        .scrollIndicators(.hidden)
                        .tint(Theme.accent)
                        .background(Color.clear)
                        .focused($isFocused)
                        .overlay(alignment: .topLeading) {
                            if store.text.isEmpty {
                                Text(localized("Paste your script here…"))
                                    .font(.system(size: 15))
                                    .foregroundStyle(Theme.tertiary)
                                    .padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }
                        // A changed script is read from its first line.
                        .onChange(of: store.text) { _, _ in offset = 0 }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .card(padding: 8)

            controls
        }
        .padding(.top, 2)
        .onDisappear {
            stopTimer()
        }
    }
    
    private var controls: some View {
        HStack(spacing: 8) {
            SectionLabel(text: localized("Speed"))
            Image(systemName: "tortoise.fill")
                .font(.system(size: 10))
                .foregroundStyle(Theme.tertiary)
            Slider(value: $store.speed, in: 0.2...3.0)
                .controlSize(.mini)
                .tint(Theme.accent)
                .frame(width: 130)
            Image(systemName: "hare.fill")
                .font(.system(size: 10))
                .foregroundStyle(Theme.tertiary)
            Spacer()
            if !store.isPlaying, offset > 0 {
                Button(localized("From the start")) { offset = 0 }
                    .buttonStyle(PillButtonStyle())
            }
            Button {
                togglePlay()
            } label: {
                Label(
                    store.isPlaying ? localized("Pause") : localized("Play"),
                    systemImage: store.isPlaying ? "pause.fill" : "play.fill"
                )
            }
            .buttonStyle(PillButtonStyle(prominent: !store.isPlaying))
            .disabled(store.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .frame(height: 24)
    }

    private func togglePlay() {
        store.isPlaying.toggle()
        if store.isPlaying {
            isFocused = false
            startTimer()
        } else {
            stopTimer()
        }
    }
    
    private func startTimer() {
        timer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { _ in
            MainActor.assumeIsolated {
                offset += store.speed
                if length > 0, offset >= length {
                    // Read to the end: ready to go again from the top.
                    stopTimer()
                    offset = 0
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
    
    private func stopTimer() {
        timer?.invalidate()
        timer = nil
        store.isPlaying = false
    }
}

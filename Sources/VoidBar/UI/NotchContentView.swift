import SwiftUI

struct NotchContentView: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject private var appearance = Appearance.shared

    private var isOpen: Bool { vm.isOpen || vm.isDropTargeted }
    private var size: CGSize { vm.bodySize }
    private var topRadius: CGFloat { isOpen ? Theme.openTopRadius : Theme.collapsedTopRadius }
    /// Where along the panel the pointer is, for the rim light.
    @State private var rimFocus: CGFloat = 0.5

    var body: some View {
        // The shape is wider than the body by `topRadius` on each side: that
        // slack is where the concave shoulders live, so it must not be clipped.
        ZStack(alignment: .top) {
            NotchShape(
                topRadius: topRadius,
                bottomRadius: isOpen ? Theme.openBottomRadius : Theme.collapsedBottomRadius
            )
            .fill(Color.black)
            .opacity(!isOpen && !vm.geometry.isPhysical ? 0 : 1)
            .frame(width: size.width + 2 * topRadius, height: size.height)
            .shadow(color: .black.opacity(isOpen ? 0.55 : 0), radius: 22, y: 10)

            // The LED field: a crisp dot matrix lit by a slow wave in the
            // colours of what is on screen. Replaces the old blurred glow.
            if isOpen, appearance.aurora != .off {
                DotField(
                    colors: auroraColors,
                    intensity: auroraIntensity * appearance.auroraIntensity * 3.5,
                    animated: Theme.palette.animations
                )
                .frame(width: size.width + 2 * topRadius, height: size.height)
                .clipShape(NotchShape(topRadius: topRadius, bottomRadius: Theme.openBottomRadius))
                .transition(.opacity.animation(.easeOut(duration: 0.5)))
            }

            if isOpen, appearance.isFestive {
                ZStack {
                    CubeSnow(animated: Theme.palette.animations)
                    if Theme.palette.animations { CubeFireworks() }
                }
                .frame(width: size.width + 2 * topRadius, height: size.height)
                .clipShape(NotchShape(topRadius: topRadius, bottomRadius: Theme.openBottomRadius))
                .transition(.opacity.animation(.easeOut(duration: 0.5)))
            }

            // The slab's edge catches the light where the pointer is. The top
            // meets the display and stays unlined.
            RimLight(
                shape: NotchShape(
                    topRadius: topRadius,
                    bottomRadius: isOpen ? Theme.openBottomRadius : Theme.collapsedBottomRadius
                ),
                focus: rimFocus
            )
            .frame(width: size.width + 2 * topRadius, height: size.height)
            .mask(Rectangle().padding(.top, 3))
            .opacity(isOpen ? 1 : 0)

            if isOpen, Theme.palette.animations {
                EdgeSweep(shape: NotchShape(topRadius: topRadius, bottomRadius: Theme.openBottomRadius))
                    .frame(width: size.width + 2 * topRadius, height: size.height)
                    .mask(Rectangle().padding(.top, 3))
            }

            if isOpen, appearance.isFestive {
                CubeLights(
                    shape: NotchShape(topRadius: topRadius, bottomRadius: Theme.openBottomRadius),
                    animated: Theme.palette.animations
                )
                .frame(width: size.width + 2 * topRadius, height: size.height)
                .transition(.opacity.animation(.easeOut(duration: 0.5)))
            }

            VStack(spacing: 0) {
                header
                if isOpen {
                    content
                        .transition(.opacity)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            .clipped()
            
            if !isOpen {
                DynamicIslandView(vm: vm, agents: vm.agents)
                    .transition(.opacity)
            }
        }
        .frame(width: size.width + 2 * topRadius, height: size.height, alignment: .top)
        // Transparency from the header (next to the volume): see the screen through the open panel, e.g. during a call.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(Theme.openAnimation, value: isOpen)
        .animation(Theme.paneAnimation, value: vm.tab)
        .onContinuousHover(coordinateSpace: .local) { phase in
            if case .active(let point) = phase, size.width > 0 {
                let full = size.width + 2 * topRadius
                rimFocus = min(1, max(0, point.x / max(full, 1)))
            }
        }
        // A new look repaints everything; views read the palette statically.
        .id(appearance.version)
    }

    // MARK: - Atmosphere

    /// The aurora's palette: the cover's colours for music, the load colours
    /// for the timer, sky and sun for the weather, the accent elsewhere.
    private var auroraColors: [Color] {
        if appearance.aurora == .accent {
            return [Theme.accent, Theme.accentDeep, Theme.accent.opacity(0.8)]
        }
        switch vm.tab {
        case .home, .media:
            if let palette = vm.media.artworkPalette { return palette }
            return [Theme.accentDeep, Theme.accent, Color(red: 0.36, green: 0.78, blue: 0.86)]
        case .timer:
            if vm.timer.state == .paused { return [Theme.warning, Color.orange, Theme.warning] }
            return [Theme.accent, Theme.accentDeep, Color(red: 0.62, green: 0.45, blue: 1)]
        case .weather:
            return [Color(red: 0.35, green: 0.62, blue: 1), Color(red: 1, green: 0.78, blue: 0.4), Theme.accent]
        case .monitor, .usage, .agents:
            return [Theme.accent, Theme.positive, Theme.accentDeep]
        case .calendar, .tasks:
            return [Theme.accentDeep, Color(red: 0.62, green: 0.45, blue: 1), Theme.accent]
        default:
            return [Theme.accentDeep, Theme.accent, Color(red: 0.36, green: 0.78, blue: 0.86)]
        }
    }

    /// Stronger where the panel is mostly imagery, softer behind text.
    private var auroraIntensity: Double {
        switch vm.tab {
        // A tint behind the content, not a light show: anything stronger
        // competes with the numbers and text in front of it.
        case .home, .media, .timer, .weather: return 0.26
        case .translate, .notes, .teleprompter, .snippets, .clipboard: return 0.12
        default: return 0.18
        }
    }

    // MARK: - Header
    //
    // This strip sits directly on top of the menu bar. Menu bar utilities such
    // as Ice watch for clicks there with a global event monitor — a passive
    // observer that sees the click no matter which window consumes it — so
    // clicking here toggles them as a side effect. Nothing interactive goes in
    // this row; the tab switcher lives in the rail below.

    private var header: some View {
        HStack(spacing: 0) {
            if isOpen {
                // The tab's name, engraved wide: the one heading the panel
                // needs, so the panes themselves can do without.
                Text(vm.tab.title)
                    .font(Theme.display(12))
                    .foregroundStyle(Theme.secondary)
                .padding(.leading, 20)
                .id(vm.tab)
                .transition(.opacity)
            }
            Spacer(minLength: 0)
            Color.clear.frame(width: vm.geometry.notchSize.width, height: 1)
            Spacer(minLength: 0)
            if isOpen {
                HStack(spacing: 12) {
                    trailing
                    HeaderTools(sound: vm.sound, caffeine: vm.caffeine)
                }
                .padding(.trailing, 14)
                .transition(.opacity)
            }
        }
        .frame(height: vm.geometry.notchSize.height)
    }

    @ViewBuilder
    private var trailing: some View {
        switch vm.tab {
        case .home:
            // The menu bar already shows the date; the header stays quiet.
            EmptyView()
        case .media:
            HStack(spacing: 6) {
                if vm.media.track != nil {
                    EqualizerBars(isAnimating: vm.media.isPlaying)
                }
                Text(vm.media.sourceName ?? "")
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(Theme.tertiary)
            }
        case .sound:
            EmptyView()
        case .shelf:
            counter(vm.shelf.items.count)
        case .clipboard:
            counter(vm.clipboard.items.count)
        case .snippets:
            counter(vm.snippets.items.count)
        case .calendar:
            // The pane leads with the countdown itself.
            EmptyView()
        case .timer:
            // The ring already shows the time, large.
            EmptyView()
        case .translate:
            // Nothing: the columns name both languages already, and the strip
            // is the one part of the panel worth not spending on a repeat.
            EmptyView()
        case .notes:
            NotesCounter(notes: vm.notes)
        case .teleprompter:
            EmptyView()
        case .monitor:
            EmptyView()
        case .weather:
            EmptyView()
        case .usage:
            EmptyView()
        case .agents:
            AgentsCounter(agents: vm.agents)
        case .tasks:
            if !vm.tickTick.tasks.isEmpty {
                counter(vm.tickTick.tasks.filter { !$0.isCompleted }.count)
            } else {
                EmptyView()
            }
        }
    }

    private static let today: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: appLanguage)
        formatter.setLocalizedDateFormatFromTemplate("EEEE d MMMM")
        return formatter
    }()

    @ViewBuilder
    private func counter(_ value: Int) -> some View {
        if value > 0 {
            Text("\(value)")
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.tertiary)
        }
    }

    // MARK: - Body

    private var content: some View {
        // Content on top, every tab in one bar under it: one place to look,
        // in a fixed order, instead of two rails at the panel's far edges.
        VStack(spacing: 8) {
            panes
            TabBar(vm: vm, groups: vm.tabManager.barGroups)
        }
        .padding(.horizontal, 16)
        .padding(.top, 2)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var panes: some View {
        // Content is replaced in place — no travel. The rail is vertical and
        // the panes are unrelated, so a direction would only be decoration.
        ZStack {
            pane
                .id(vm.tab)
                .transition(.asymmetric(
                    insertion: .opacity
                        .combined(with: .scale(scale: 0.97))
                        .animation(Theme.paneIn),
                    removal: .opacity
                        .combined(with: .scale(scale: 1.02))
                        .animation(Theme.paneOut)
                ))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    @ViewBuilder
    private var pane: some View {
        switch vm.tab {
        case .home:
            HomePane(vm: vm, tabs: vm.tabManager, usage: vm.usage, notes: vm.notes, snippets: vm.snippets)
        case .media:
            MediaPane(media: vm.media)
        case .sound:
            SoundPane(sound: vm.sound, nowPlaying: vm.media.sourceName)
        case .shelf:
            ShelfPane(shelf: vm.shelf, isTargeted: vm.isDropTargeted)
        case .clipboard:
            ClipboardPane(clipboard: vm.clipboard)
        case .calendar:
            CalendarPane(calendar: vm.calendar)
        case .timer:
            TimerPane(timer: vm.timer)
        case .snippets:
            SnippetsPane(snippets: vm.snippets, wantsKeyboard: $vm.wantsKeyboard)
        case .translate:
            TranslatePane(translator: vm.translator, wantsKeyboard: $vm.wantsKeyboard)
        case .notes:
            NotesPane(notes: vm.notes, wantsKeyboard: $vm.wantsKeyboard)
        case .teleprompter:
            TeleprompterPane(store: vm.teleprompter)
        case .monitor:
            MonitorPane(monitor: vm.monitor)
        case .weather:
            WeatherPane(weatherStore: vm.weather)
        case .tasks:
            TasksPane(store: vm.tickTick)
        case .usage:
            UsagePane(usage: vm.usage)
        case .agents:
            AgentsPane(agents: vm.agents, wantsKeyboard: $vm.wantsKeyboard)
        }
    }
}

/// The keep-awake switch: a cup that fills and glows while the Mac is held
/// awake, the same thing `caffeinate -d` does.
private struct CaffeineButton: View {
    @ObservedObject var caffeine: CaffeineStore

    var body: some View {
        Button {
            caffeine.toggle()
            HapticManager.play(.alignment)
        } label: {
            Image(systemName: caffeine.isOn ? "cup.and.heat.waves.fill" : "cup.and.saucer")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(caffeine.isOn ? Theme.accent : Color.white.opacity(0.4))
                .frame(width: 24, height: 20)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(caffeine.isOn ? Theme.accent.opacity(0.16) : .clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(caffeine.isOn ? localized("Mac is kept awake — click to allow sleep") : localized("Keep the Mac awake"))
        .animation(Theme.contentAnimation, value: caffeine.isOn)
    }
}

/// Volume and keep-awake, small, at the right of the header: a speaker (click
/// to mute, scroll to change), a short slider, and the cup.
private struct HeaderTools: View {
    @ObservedObject var sound: SoundStore
    @ObservedObject var caffeine: CaffeineStore
    @ObservedObject private var appearance = Appearance.shared

    private var level: Double { sound.muted ? 0 : sound.volume }

    /// The slider stays dim until the pointer comes to it: always reachable,
    /// never the brightest thing in the header.
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 4) {
            Button {
                sound.setMuted(!sound.muted)
                HapticManager.play(.alignment)
            } label: {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(level == 0 ? Theme.critical : Theme.secondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(localized("Click to mute, scroll to change"))
            VolumeSlider(
                value: Binding(get: { level }, set: { sound.setVolume($0) }),
                range: 0...1,
                tint: sound.muted ? Theme.tertiary : Theme.accent,
                height: 3
            )
            .frame(width: 64)
            .opacity(hovering ? 1 : 0.45)
            .disabled(!sound.volumeSettable)
            CaffeineButton(caffeine: caffeine)
        }
        .onHover { hovering = $0 }
        .animation(Theme.contentAnimation, value: hovering)
        .overlay(ScrollCatcher { delta in
            sound.setVolume(min(max(sound.volume + delta * 0.02, 0), 1))
        })
        .task {
            // The level also moves from the keyboard; read it while open.
            while !Task.isCancelled {
                sound.refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var symbol: String {
        if level == 0 { return "speaker.slash.fill" }
        return level < 0.34 ? "speaker.wave.1.fill" : (level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill")
    }
}

/// Reports vertical scrolling over a view, without taking clicks.
private struct ScrollCatcher: NSViewRepresentable {
    let onScroll: (Double) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = CatcherView()
        view.onScroll = onScroll
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        (view as? CatcherView)?.onScroll = onScroll
    }

    final class CatcherView: NSView {
        var onScroll: ((Double) -> Void)?
        override func scrollWheel(with event: NSEvent) {
            onScroll?(Double(event.scrollingDeltaY))
        }
        // Clicks and hovers pass through to the icon underneath.
        override func hitTest(_ point: NSPoint) -> NSView? {
            NSApp.currentEvent?.type == .scrollWheel ? self : nil
        }
    }
}

/// Watches the note store itself rather than reading through the view model:
/// notes are born and deleted inside the pane while this counter is on
/// screen, and the view model deliberately does not forward keystroke-driven
/// stores.
private struct NotesCounter: View {
    @ObservedObject var notes: NoteStore

    var body: some View {
        if !notes.notes.isEmpty {
            Text("\(notes.notes.count)")
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.tertiary)
        }
    }
}

/// Tab switcher.
///
/// Hovering switches tabs, but only after the pointer has stopped: a pointer
/// crossing the rail on its way somewhere else is gone in a few dozen
/// milliseconds, while one that came to choose stays put. The same dwell
/// threshold is what separates "the mouse was flung across the top of the
/// screen" from "the mouse came to the notch" in `PointerWatcher`.
/// Every tab in one row along the bottom, in groups. The current tab wears
/// its name; the rest are icons that name themselves on hover. Switching is
/// a click — hovering only highlights — so a pointer crossing the bar on its
/// way somewhere never changes what the panel shows.
private struct TabBar: View {
    @ObservedObject var vm: NotchViewModel
    let groups: [[NotchViewModel.Tab]]

    @State private var hovered: NotchViewModel.Tab?
    @Namespace private var indicator

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(groups.enumerated()), id: \.offset) { index, group in
                if index > 0 {
                    Capsule()
                        .fill(Theme.hairline)
                        .frame(width: 1, height: 14)
                        .padding(.horizontal, 5)
                }
                ForEach(group) { tab in
                    item(tab)
                }
            }
        }
        .padding(3)
        // A groove cut into the slab, like the track of a selector switch.
        .background(
            Capsule(style: .continuous)
                .fill(Theme.well)
                .overlay(
                    Capsule(style: .continuous).strokeBorder(
                        LinearGradient(colors: [.black.opacity(0.9), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
                )
        )
        .frame(maxWidth: .infinity)
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: vm.tab)
        .animation(Theme.contentAnimation, value: hovered)
    }

    private func item(_ tab: NotchViewModel.Tab) -> some View {
        let selected = vm.tab == tab
        return Button {
            guard !selected else { return }
            vm.select(tab)
            HapticManager.play(.alignment)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 11, weight: selected ? .semibold : .medium))
                    .frame(width: 16)
                if selected {
                    Text(tab.title)
                        .font(Theme.display(10.5, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, selected ? 10 : 6)
            .frame(height: 24)
            .foregroundStyle(selected ? Theme.primary : (hovered == tab ? Theme.primary : Theme.tertiary))
            .background {
                if selected {
                    // The selected position: a raised key with a lit
                    // indicator under it, in the accent.
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.16), Color.white.opacity(0.07)],
                                startPoint: .top, endPoint: .bottom
                            )
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
                        )
                        .overlay(alignment: .bottom) {
                            Capsule()
                                .fill(Theme.accent)
                                .frame(width: 12, height: 2)
                                .shadow(color: Theme.accent, radius: 4)
                                .offset(y: 1)
                        }
                        .matchedGeometryEffect(id: "active", in: indicator)
                } else if hovered == tab {
                    Capsule(style: .continuous).fill(Theme.surface)
                }
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .help(tab.title)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .onHover { inside in
            if inside { hovered = tab } else if hovered == tab { hovered = nil }
        }
    }
}

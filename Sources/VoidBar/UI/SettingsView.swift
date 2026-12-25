import SwiftUI

struct SettingsView: View {
    @ObservedObject var tabManager: TabManager
    @ObservedObject var tickTick: TickTickStore
    @ObservedObject private var appearance = Appearance.shared
    @ObservedObject private var hooks = AgentHookSetup.shared
    @ObservedObject private var t3 = T3CodeStore.shared

    /// The link as typed; the store gets it once the typing pauses.
    /// Nil until something is typed, so opening the window saves nothing.
    @State private var tickTickLink: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "VoidBar")
                        .font(.system(size: 17, weight: .semibold))
                    Text(localized("Version %@", Bundle.main.shortVersion))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 12)

            Form {
                agentsSection

                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(localized("Accent colour"))
                        HStack(spacing: 10) {
                            ForEach(Appearance.AccentPreset.allCases.filter { $0 != .custom }) { preset in
                                swatch(preset)
                            }
                            Divider().frame(height: 22)
                            ColorPicker(
                                "",
                                selection: Binding(
                                    get: { appearance.custom },
                                    set: { appearance.custom = $0; appearance.preset = .custom }
                                ),
                                supportsOpacity: false
                            )
                            .labelsHidden()
                            .help(localized("Custom"))
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.white, lineWidth: appearance.preset == .custom ? 2 : 0)
                                    .padding(-3)
                                    .allowsHitTesting(false)
                            )
                        }
                        Text(appearance.preset.title)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)

                    Picker(localized("Aurora"), selection: $appearance.aurora) {
                        ForEach(Appearance.AuroraMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    if appearance.aurora != .off {
                        HStack {
                            Text(localized("Aurora strength"))
                            Slider(value: $appearance.auroraIntensity, in: 0.3...1.6)
                        }
                    }

                    Toggle(localized("Opening animations"), isOn: $appearance.animations)
                        .toggleStyle(.switch)
                        .controlSize(.small)

                    Toggle(localized("Open on hover"), isOn: $appearance.openOnHover)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .help(localized("Off: click the notch to open it. Dragging a file onto the notch always opens it."))

                    Toggle(localized("New Year look"), isOn: $appearance.newYear)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .help(localized("Snow, lights and a countdown, from 15 December to 14 January."))
                } header: {
                    Text(localized("Appearance"))
                } footer: {
                    footnote("The panel itself stays black so it blends into the notch. With System Settings → Accessibility → Reduce motion on, animations stay off.")
                }

                Section {
                    ForEach($tabManager.configs) { $config in
                        HStack(spacing: 10) {
                            Image(systemName: config.id.symbol)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(config.isEnabled ? Color.white : Color.secondary)
                                .frame(width: 26, height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(config.isEnabled ? appearance.accentColor.opacity(0.85) : Color.secondary.opacity(0.18))
                                )
                            Text(config.id.title)
                            Spacer()
                            Toggle("", isOn: $config.isEnabled)
                                .toggleStyle(.switch)
                                .controlSize(.small)
                                .labelsHidden()
                        }
                        .padding(.vertical, 1)
                    }
                    .onMove { indices, newOffset in
                        tabManager.configs.move(fromOffsets: indices, toOffset: newOffset)
                    }
                } header: {
                    Text(localized("Tabs"))
                } footer: {
                    footnote("Drag to reorder. Switched-off tabs leave the panel but keep their data.")
                }

                tickTickSection

                Section {
                    ForEach($tabManager.widgets) { $widget in
                        let tabOn = tabManager.activeTabs.contains(widget.id.tab)
                        HStack(spacing: 10) {
                            Image(systemName: widget.id.symbol)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(widget.isEnabled && tabOn ? Color.white : Color.secondary)
                                .frame(width: 26, height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(widget.isEnabled && tabOn ? appearance.accentColor.opacity(0.6) : Color.secondary.opacity(0.18))
                                )
                            VStack(alignment: .leading, spacing: 1) {
                                Text(widget.id.title)
                                if !tabOn {
                                    Text(localized("Its tab is off"))
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Toggle("", isOn: $widget.isEnabled)
                                .toggleStyle(.switch)
                                .controlSize(.small)
                                .labelsHidden()
                        }
                        .opacity(tabOn ? 1 : 0.55)
                        .padding(.vertical, 1)
                    }
                    .onMove { indices, newOffset in
                        tabManager.widgets.move(fromOffsets: indices, toOffset: newOffset)
                    }
                } header: {
                    Text(localized("Overview"))
                } footer: {
                    footnote("Drag to set the order. A widget shows only while its tab is on and it has something to show; Now playing takes the large card.")
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 440, height: 680)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            hooks.run(.status)
            t3.refresh()
        }
    }

    /// The one tab that needs an address before it can show anything.
    private var tickTickSection: some View {
        Section {
            HStack(spacing: 10) {
                // The link is the key to the tasks, so it is not left readable
                // for a screen share.
                SecureField(localized("Calendar link"), text: Binding(get: { tickTickLink ?? tickTick.link }, set: { tickTickLink = $0 }), prompt: Text(verbatim: "https://…"))
                    .task(id: tickTickLink) {
                        try? await Task.sleep(for: .milliseconds(600))
                        guard !Task.isCancelled else { return }
                        await connectTickTick()
                    }
                if tickTick.isLoading { ProgressView().controlSize(.small) }
                if tickTick.isConnected {
                    Button(localized("Remove")) { tickTickLink = "" }
                }
            }
            if tickTick.isConnected, !tickTick.isLoading {
                Text(tickTick.errorMessage ?? localized("Connected. Tasks to do: %d", tickTick.tasks.filter { !$0.isCompleted }.count))
                    .font(.system(size: 11))
                    .foregroundStyle(tickTick.errorMessage == nil ? Color.secondary : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Text(verbatim: "TickTick")
        } footer: {
            footnote("Turn on the calendar subscription in TickTick's settings on the web and paste its link here. VoidBar reads it every 15 minutes and changes nothing in TickTick.")
        }
    }

    private func connectTickTick() async {
        let wasConnected = tickTick.isConnected
        guard let tickTickLink else { return }
        await tickTick.connect(to: tickTickLink)
        if !wasConnected, tickTick.isConnected,
           let index = tabManager.configs.firstIndex(where: { $0.id == .tasks }) {
            tabManager.configs[index].isEnabled = true
        }
    }

    /// Text under a section. Left alone, a grouped form aligns its second line
    /// to the right.
    private func footnote(_ key: String) -> some View {
        Text(localized(key))
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The hook that feeds the Agents tab: where it is registered, and one
    /// button to add or remove it everywhere.
    private var agentsSection: some View {
        Section {
            ForEach(hooks.targets) { target in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(target.source.title)
                        Text(verbatim: (target.path as NSString).abbreviatingWithTildeInPath)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(target.path)
                    }
                    Spacer()
                    Text(status(target.state))
                        .font(.system(size: 11))
                        .foregroundStyle(target.isBroken ? Color.orange : Color.secondary)
                }
            }
            HStack {
                Text(hooksMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                if hooks.needsTools {
                    Button(localized("Install Apple's tools")) { hooks.installTools() }
                } else {
                    if hooks.registered {
                        Button(localized("Remove")) { hooks.run(.remove) }
                    }
                    if !hooks.complete, AgentHookSetup.toolsFound() {
                        Button(hooks.registered ? localized("Update") : localized("Set up")) {
                            hooks.run(.install)
                            if let index = tabManager.configs.firstIndex(where: { $0.id == .agents }) {
                                tabManager.configs[index].isEnabled = true
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
            .disabled(hooks.busy)
            if t3.isInstalled || t3.isConnected { t3Row }
        } header: {
            Text(localized("Agents"))
        }
    }

    /// T3 Code needs no hook: it hands out a key, and its threads follow.
    private var t3Row: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "T3 Code")
                Text(t3Message)
                    .font(.system(size: 11))
                    .foregroundStyle(t3.problem == nil ? Color.secondary : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if t3.isConnected {
                Text(T3Format.status(t3.status))
                    .font(.system(size: 11))
                    .foregroundStyle(t3.status == .expired || t3.status == .incompatible ? Color.orange : Color.secondary)
                Button(localized("Disconnect")) { t3.disconnect() }
            }
            if !t3.isConnected || t3.status == .expired {
                Button(localized("Connect")) {
                    t3.connect()
                    if let index = tabManager.configs.firstIndex(where: { $0.id == .agents }) {
                        tabManager.configs[index].isEnabled = true
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .disabled(t3.busy)
    }

    private var t3Message: String {
        if let problem = t3.problem { return T3Format.problem(problem) }
        return t3.isConnected
            ? localized("Threads show in the Agents tab, and can be answered there.")
            : localized("Gets a key from T3 Code that reads threads and answers them. You can revoke it there too.")
    }

    private var hooksMessage: String {
        if hooks.needsTools { return AgentHookSetup.toolsMessage }
        if hooks.failed { return AgentHookSetup.failedMessage }
        if !AgentHookSetup.toolsFound() { return localized("Neither Claude Code nor Codex was found on this Mac.") }
        if hooks.hasCodexHook { return localized("In Codex, type /hooks once and trust VoidBar's hook.") }
        if hooks.complete { return localized("New sessions show up in the Agents tab.") }
        return localized("Adds a small hook next to your own. A backup of each file is kept.")
    }

    private func status(_ state: AgentHookTarget.State) -> String {
        switch state {
        case .installed: return localized("On")
        case .partial: return localized("Needs an update")
        case .missing: return localized("Not set up")
        case .invalid: return localized("Not valid JSON, left as is")
        case .unreadable: return localized("Can't be read")
        case .unwritable: return localized("Can't be changed")
        }
    }

    private func swatch(_ preset: Appearance.AccentPreset) -> some View {
        let rgb = preset.rgb ?? (1, 1, 1)
        let selected = appearance.preset == preset
        return Button {
            appearance.preset = preset
        } label: {
            Circle()
                .fill(Color(.sRGB, red: rgb.0, green: rgb.1, blue: rgb.2))
                .frame(width: 22, height: 22)
                .overlay(Circle().strokeBorder(Color.black.opacity(0.25), lineWidth: 0.5))
                .padding(3)
                .overlay(Circle().strokeBorder(Color.white, lineWidth: selected ? 2 : 0))
        }
        .buttonStyle(.plain)
        .help(preset.title)
    }
}

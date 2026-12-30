import AppKit
import KeybitdoCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Control Metadata

struct ControlInfo: Identifiable {
    let id: String
    let title: String
    let shortLabel: String
}

let knownControls: [String: ControlInfo] = {
    let items: [ControlInfo] = [
        ControlInfo(id: "lt", title: "Left Trigger", shortLabel: "LT"),
        ControlInfo(id: "lb", title: "Left Bumper", shortLabel: "LB"),
        ControlInfo(id: "rb", title: "Right Bumper", shortLabel: "RB"),
        ControlInfo(id: "rt", title: "Right Trigger", shortLabel: "RT"),
        ControlInfo(id: "hat_up", title: "D-Pad Up", shortLabel: "↑"),
        ControlInfo(id: "hat_down", title: "D-Pad Down", shortLabel: "↓"),
        ControlInfo(id: "hat_left", title: "D-Pad Left", shortLabel: "←"),
        ControlInfo(id: "hat_right", title: "D-Pad Right", shortLabel: "→"),
        ControlInfo(id: "select", title: "Select / Minus", shortLabel: "−"),
        ControlInfo(id: "home", title: "Home", shortLabel: "⌂"),
        ControlInfo(id: "share", title: "Share / Capture", shortLabel: "◎"),
        ControlInfo(id: "start", title: "Start / Plus", shortLabel: "+"),
        ControlInfo(id: "north", title: "North (Top Face)", shortLabel: "N"),
        ControlInfo(id: "west", title: "West (Left Face)", shortLabel: "W"),
        ControlInfo(id: "east", title: "East (Right Face)", shortLabel: "E"),
        ControlInfo(id: "south", title: "South (Bottom Face)", shortLabel: "S"),
        ControlInfo(id: "ls", title: "Left Stick Click", shortLabel: "L3"),
        ControlInfo(id: "rs", title: "Right Stick Click", shortLabel: "R3"),
        ControlInfo(id: "axis_y_neg", title: "Left Stick Up", shortLabel: "↑"),
        ControlInfo(id: "axis_y_pos", title: "Left Stick Down", shortLabel: "↓"),
        ControlInfo(id: "axis_x_neg", title: "Left Stick Left", shortLabel: "←"),
        ControlInfo(id: "axis_x_pos", title: "Left Stick Right", shortLabel: "→"),
        ControlInfo(id: "axis_ry_neg", title: "Right Stick Up", shortLabel: "↑"),
        ControlInfo(id: "axis_ry_pos", title: "Right Stick Down", shortLabel: "↓"),
        ControlInfo(id: "axis_rx_neg", title: "Right Stick Left", shortLabel: "←"),
        ControlInfo(id: "axis_rx_pos", title: "Right Stick Right", shortLabel: "→"),
    ]
    return Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
}()

func controlInfo(for id: String) -> ControlInfo {
    knownControls[id] ?? ControlInfo(id: id, title: id, shortLabel: id)
}

// MARK: - View Model

@MainActor
final class KeymapViewModel: ObservableObject {
    @Published var mappings: [String: String] = [:]
    @Published var deadzone: Double = 0.5 {
        didSet {
            mapper.deadzone = deadzone
        }
    }
    @Published var selectedControl: String = "south" {
        didSet {
            if isRecording { stopRecording() }
            syncDraftFromSelection()
        }
    }
    @Published var shortcutDraft: String = ""
    @Published var draftError: String?
    @Published var pressedControls: Set<String> = []
    @Published var leftStick: CGPoint = .zero
    @Published var rightStick: CGPoint = .zero
    @Published var leftTriggerValue: Double = 0
    @Published var rightTriggerValue: Double = 0
    @Published var connectedDevices: [String] = []
    @Published var extraDetectedControls: [String] = []
    @Published var isActive: Bool = false {
        didSet {
            if isActive {
                if isRecording { stopRecording() }
                refreshAccessibility()
            } else {
                releaseAllHeldKeys()
            }
        }
    }
    @Published var isRecording: Bool = false
    @Published var isAccessibilityTrusted: Bool = KeybitdoCore.isAccessibilityTrusted()
    @Published var currentFilePath: String?
    @Published var hasUnsavedChanges: Bool = false
    @Published var didCopyPath: Bool = false
    @Published var statusMessage: String?
    @Published var errorMessage: String?

    private let vendorID: Int?
    private let mapper = Mapper(deadzone: 0.5)
    private let poster = KeyPoster()
    private var parsedShortcuts: [String: Shortcut] = [:]
    private var activeShortcuts: [String: Shortcut] = [:]

    private var hidInput: HIDInput?
    private var xinput: XInputUSB?
    private var gameController: GameControllerInput?
    private var fileWatcher: FileWatcher?

    private var keyMonitor: Any?
    private var peakRecordedModifiers: [Modifier] = []
    private var accessibilityTimer: Timer?
    private var copyResetWork: DispatchWorkItem?

    init(initialConfigPath: String?, vendorID: Int?) {
        self.vendorID = vendorID
        loadInitialConfig(path: initialConfigPath)
        syncDraftFromSelection()
    }

    func startInputs() {
        let onEvent: (InputEvent, String) -> Void = { [weak self] event, _ in
            Task { @MainActor [weak self] in
                self?.handleInput(event)
            }
        }
        let onRemove: () -> Void = { [weak self] in
            Task { @MainActor [weak self] in
                self?.releaseAllHeldKeys()
            }
        }
        let onDeviceChange: (String, Bool) -> Void = { [weak self] name, connected in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if connected {
                    if !self.connectedDevices.contains(name) {
                        self.connectedDevices.append(name)
                    }
                } else {
                    self.connectedDevices.removeAll { $0 == name }
                }
            }
        }

        let hid = HIDInput(vendorID: vendorID, onEvent: onEvent, onRemove: onRemove, onDeviceChange: onDeviceChange)
        do {
            try hid.start()
            self.hidInput = hid
        } catch {
            errorMessage = error.localizedDescription
        }

        let usb = XInputUSB(vendorID: vendorID, onEvent: onEvent, onRemove: onRemove, onDeviceChange: onDeviceChange)
        usb.start()
        self.xinput = usb

        let gc = GameControllerInput(onEvent: onEvent, onRemove: onRemove, onDeviceChange: onDeviceChange)
        gc.start()
        self.gameController = gc

        accessibilityTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshAccessibility()
            }
        }
    }

    func shutdown() {
        stopRecording()
        copyResetWork?.cancel()
        copyResetWork = nil
        fileWatcher?.stop()
        fileWatcher = nil
        accessibilityTimer?.invalidate()
        accessibilityTimer = nil
        releaseAllHeldKeys()
        gameController?.stop()
        xinput?.stop()
    }

    // MARK: - Accessibility

    func refreshAccessibility() {
        isAccessibilityTrusted = KeybitdoCore.isAccessibilityTrusted()
    }

    func requestAccessibility() {
        isAccessibilityTrusted = ensureAccessibility()
    }

    // MARK: - Input Handling

    private func handleInput(_ event: InputEvent) {
        switch event {
        case let .axis("x", value): leftStick.x = value
        case let .axis("y", value): leftStick.y = value
        case let .axis("rx", value): rightStick.x = value
        case let .axis("ry", value): rightStick.y = value
        case let .trigger("lt", value): leftTriggerValue = value
        case let .trigger("rt", value): rightTriggerValue = value
        default: break
        }

        let transitions = mapper.handle(event)
        pressedControls = mapper.pressed

        for transition in transitions {
            if knownControls[transition.name] == nil && !extraDetectedControls.contains(transition.name) {
                extraDetectedControls.append(transition.name)
            }

            if isActive && !isRecording {
                if transition.pressed {
                    if let shortcut = parsedShortcuts[transition.name] {
                        activeShortcuts[transition.name] = shortcut
                        poster.press(shortcut)
                    }
                } else if let shortcut = activeShortcuts.removeValue(forKey: transition.name) {
                    poster.release(shortcut)
                }
            } else if !isRecording && transition.pressed {
                selectedControl = transition.name
            }
        }
    }

    func releaseAllHeldKeys() {
        for event in mapper.releaseAll() {
            if let shortcut = activeShortcuts.removeValue(forKey: event.name) {
                poster.release(shortcut)
            }
        }
        for (_, shortcut) in activeShortcuts {
            poster.release(shortcut)
        }
        activeShortcuts.removeAll()
        pressedControls = []
        leftStick = .zero
        rightStick = .zero
        leftTriggerValue = 0
        rightTriggerValue = 0
    }

    // MARK: - Editing Mappings

    func syncDraftFromSelection() {
        shortcutDraft = mappings[selectedControl] ?? ""
        draftError = nil
    }

    /// Live-applies valid shortcut edits as the user types, so they never forget to click "Set".
    func handleDraftChanged(_ newValue: String) {
        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            if mappings[selectedControl] != nil {
                clearMapping(for: selectedControl, syncDraft: false)
            }
            draftError = nil
            return
        }
        do {
            let shortcut = try parseShortcut(trimmed)
            let normalized = trimmed.lowercased()
            if mappings[selectedControl] != normalized {
                mappings[selectedControl] = normalized
                parsedShortcuts[selectedControl] = shortcut
                hasUnsavedChanges = true
                statusMessage = "Mapped \(selectedControl) → \(shortcutDisplayLabel(normalized))"
            }
            draftError = nil
        } catch {
            // Only show an error once they've finished typing a token (no trailing '+').
            draftError = trimmed.hasSuffix("+") ? nil : "\(error)"
        }
    }

    func applyDraft() {
        let trimmed = shortcutDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            clearMapping(for: selectedControl)
            draftError = nil
            return
        }
        do {
            let normalized = trimmed.lowercased()
            let shortcut = try parseShortcut(normalized)
            mappings[selectedControl] = normalized
            parsedShortcuts[selectedControl] = shortcut
            shortcutDraft = normalized
            draftError = nil
            hasUnsavedChanges = true
            statusMessage = "Mapped \(selectedControl) → \(shortcutDisplayLabel(normalized))"
        } catch {
            draftError = "\(error)"
        }
    }

    func setMapping(_ shortcutString: String, for control: String) {
        do {
            let shortcut = try parseShortcut(shortcutString)
            mappings[control] = shortcutString
            parsedShortcuts[control] = shortcut
            if control == selectedControl {
                shortcutDraft = shortcutString
                draftError = nil
            }
            hasUnsavedChanges = true
            statusMessage = "Mapped \(control) → \(shortcutDisplayLabel(shortcutString))"
        } catch {
            draftError = "\(error)"
        }
    }

    func clearMapping(for control: String, syncDraft: Bool = true) {
        if let active = activeShortcuts.removeValue(forKey: control) {
            poster.release(active)
        }
        let existed = mappings.removeValue(forKey: control) != nil
        parsedShortcuts.removeValue(forKey: control)
        if syncDraft && control == selectedControl {
            shortcutDraft = ""
            draftError = nil
        }
        if existed {
            hasUnsavedChanges = true
            statusMessage = "Cleared \(control)"
        }
    }

    func setDeadzone(_ value: Double) {
        let rounded = (value * 20).rounded() / 20
        guard rounded != deadzone else { return }
        deadzone = rounded
        hasUnsavedChanges = true
    }

    // MARK: - Shortcut Recording

    func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    func startRecording() {
        releaseAllHeldKeys()
        isRecording = true
        draftError = nil
        peakRecordedModifiers = []
        statusMessage = "Press any key or shortcut for \(selectedControl)…"

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            guard let self, self.isRecording else { return event }
            return self.handleRecordingEvent(event)
        }
    }

    func stopRecording() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        peakRecordedModifiers = []
        isRecording = false
    }

    private func handleRecordingEvent(_ event: NSEvent) -> NSEvent? {
        let mods = modifiers(from: event.modifierFlags)
        switch event.type {
        case .flagsChanged:
            if mods.count > peakRecordedModifiers.count {
                peakRecordedModifiers = mods
            } else if mods.isEmpty && !peakRecordedModifiers.isEmpty {
                if let formatted = formatModifierOnlyShortcut(peakRecordedModifiers) {
                    stopRecording()
                    setMapping(formatted, for: selectedControl)
                } else {
                    stopRecording()
                }
            }
            return nil

        case .keyDown:
            if let formatted = formatShortcut(keyCode: CGKeyCode(event.keyCode), modifiers: mods) {
                stopRecording()
                setMapping(formatted, for: selectedControl)
            } else {
                draftError = "Unsupported key (keyCode \(event.keyCode))"
                stopRecording()
            }
            return nil

        default:
            return event
        }
    }

    private func modifiers(from flags: NSEvent.ModifierFlags) -> [Modifier] {
        var result: [Modifier] = []
        if flags.contains(.command) { result.append(.cmd) }
        if flags.contains(.shift) { result.append(.shift) }
        if flags.contains(.control) { result.append(.ctrl) }
        if flags.contains(.option) { result.append(.opt) }
        if flags.contains(.function) { result.append(.fn) }
        return result
    }

    // MARK: - JSON Load, Save & Live Sync

    private func loadInitialConfig(path: String?) {
        let fm = FileManager.default
        if let path {
            let absolute = URL(fileURLWithPath: path).standardizedFileURL.path
            currentFilePath = absolute
            if fm.fileExists(atPath: absolute) {
                load(from: absolute, markUnsaved: false)
            } else {
                watchFile(at: absolute)
                statusMessage = "New keymap (will save to \(URL(fileURLWithPath: absolute).lastPathComponent))"
            }
            return
        }

        let defaultPath = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("keymap.json").standardizedFileURL.path
        if fm.fileExists(atPath: defaultPath) {
            currentFilePath = defaultPath
            load(from: defaultPath, markUnsaved: false)
        } else if fm.fileExists(atPath: "keymap.example.json") {
            load(from: "keymap.example.json", markUnsaved: true, watchLoadedPath: false)
            currentFilePath = defaultPath
            watchFile(at: defaultPath)
            statusMessage = "Loaded template from keymap.example.json"
        } else {
            currentFilePath = defaultPath
            watchFile(at: defaultPath)
            statusMessage = "Ready — map controls and save to keymap.json"
        }
    }

    func load(from path: String, markUnsaved: Bool = false, watchLoadedPath: Bool = true) {
        let absolute = URL(fileURLWithPath: path).standardizedFileURL.path
        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: absolute))
            applyLoadedData(data, path: absolute, markUnsaved: markUnsaved, isExternalSync: false)
            if watchLoadedPath {
                watchFile(at: absolute, knownData: data)
            }
        } catch {
            errorMessage = "Could not load \(URL(fileURLWithPath: absolute).lastPathComponent): \(error.localizedDescription)"
        }
    }

    private func applyLoadedData(_ data: Data, path: String, markUnsaved: Bool, isExternalSync: Bool) {
        do {
            let config = try JSONDecoder().decode(KeymapConfig.self, from: data)
            releaseAllHeldKeys()
            var nextParsed: [String: Shortcut] = [:]
            var invalid: [String] = []
            for (name, string) in config.map {
                do {
                    nextParsed[name] = try parseShortcut(string)
                } catch {
                    invalid.append("\(name): \(error)")
                }
            }
            mappings = config.map
            parsedShortcuts = nextParsed
            deadzone = config.deadzone ?? 0.5
            for name in config.map.keys where knownControls[name] == nil && !extraDetectedControls.contains(name) {
                extraDetectedControls.append(name)
            }
            currentFilePath = path
            hasUnsavedChanges = markUnsaved
            syncDraftFromSelection()
            let fileName = URL(fileURLWithPath: path).lastPathComponent
            if invalid.isEmpty {
                errorMessage = nil
                statusMessage = isExternalSync ? "Synced \(fileName) from disk" : "Loaded \(fileName)"
            } else {
                errorMessage = "Some mappings in \(fileName) are invalid: " + invalid.joined(separator: "; ")
            }
        } catch {
            let fileName = URL(fileURLWithPath: path).lastPathComponent
            errorMessage = isExternalSync
                ? "Waiting for valid JSON in \(fileName): \(error.localizedDescription)"
                : "Could not load \(fileName): \(error.localizedDescription)"
        }
    }

    private func watchFile(at path: String, knownData: Data? = nil) {
        fileWatcher?.stop()
        let watcher = FileWatcher(path: path) { [weak self] data in
            Task { @MainActor [weak self] in
                guard let self, self.currentFilePath == path else { return }
                self.applyLoadedData(data, path: path, markUnsaved: false, isExternalSync: true)
            }
        }
        if let knownData {
            watcher.recordKnownData(knownData)
        }
        watcher.start()
        fileWatcher = watcher
    }

    func checkForExternalFileChanges() {
        fileWatcher?.checkNow()
    }

    func openCurrentFileInEditor() {
        guard let path = currentFilePath else {
            saveAsPanel()
            return
        }
        // If keymap.json doesn't exist yet on disk (e.g. preloaded from example), create it first so the editor opens a real synced file.
        if !FileManager.default.fileExists(atPath: path) {
            save(to: path)
            guard FileManager.default.fileExists(atPath: path) else { return }
        }
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
        statusMessage = "Opened \(displayFileName) — edits sync automatically"
    }

    func copyFilePath() {
        guard let path = currentFilePath else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(path, forType: .string)
        didCopyPath = true
        statusMessage = "Copied \(path)"
        copyResetWork?.cancel()
        let reset = DispatchWorkItem { [weak self] in
            self?.didCopyPath = false
        }
        copyResetWork = reset
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: reset)
    }

    func openFilePanel() {
        let panel = NSOpenPanel()
        panel.title = "Open Keymap JSON"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if let currentFilePath {
            panel.directoryURL = URL(fileURLWithPath: currentFilePath).deletingLastPathComponent()
        }
        if panel.runModal() == .OK, let url = panel.url {
            load(from: url.path, markUnsaved: false)
        }
    }

    func save() {
        if let path = currentFilePath {
            save(to: path)
        } else {
            saveAsPanel()
        }
    }

    func saveAsPanel() {
        let panel = NSSavePanel()
        panel.title = "Save Keymap JSON"
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        if let currentFilePath {
            let url = URL(fileURLWithPath: currentFilePath)
            panel.directoryURL = url.deletingLastPathComponent()
            panel.nameFieldStringValue = url.lastPathComponent
        } else {
            panel.nameFieldStringValue = "keymap.json"
        }
        if panel.runModal() == .OK, let url = panel.url {
            save(to: url.path)
        }
    }

    func save(to path: String) {
        let absolute = URL(fileURLWithPath: path).standardizedFileURL.path
        let config = KeymapConfig(deadzone: deadzone, map: mappings)
        do {
            let savedData = try config.save(to: absolute)
            let pathChanged = currentFilePath != absolute
            currentFilePath = absolute
            if pathChanged || fileWatcher == nil {
                watchFile(at: absolute, knownData: savedData)
            } else {
                fileWatcher?.recordKnownData(savedData)
            }
            hasUnsavedChanges = false
            errorMessage = nil
            statusMessage = "Saved \(URL(fileURLWithPath: absolute).lastPathComponent)"
        } catch {
            errorMessage = "Could not save: \(error.localizedDescription)"
        }
    }

    var displayFileName: String {
        guard let currentFilePath else { return "Untitled.json" }
        return URL(fileURLWithPath: currentFilePath).lastPathComponent
    }
}

// MARK: - SwiftUI Views

struct KeybitdoAppView: View {
    @ObservedObject var model: KeymapViewModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider

            if !model.isAccessibilityTrusted {
                accessibilityBanner
                hairlineDivider
            }

            if let error = model.errorMessage {
                errorBanner(error)
                hairlineDivider
            }

            HStack(spacing: 0) {
                ControllerCanvasView(model: model)
                    .frame(minWidth: 550, maxWidth: .infinity, maxHeight: .infinity)

                verticalHairlineDivider

                inspectorPane
                    .frame(width: 320)
                    .frame(maxHeight: .infinity)
                    .background(Color(nsColor: .windowBackgroundColor))
            }

            hairlineDivider
            footerBar
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.08))
            .frame(height: 0.5)
    }

    private var verticalHairlineDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.08))
            .frame(width: 0.5)
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 12) {
            // Connection status pill
            HStack(spacing: 7) {
                Circle()
                    .fill(model.connectedDevices.isEmpty ? Color.secondary.opacity(0.35) : Color.green)
                    .frame(width: 7.5, height: 7.5)
                    .shadow(color: model.connectedDevices.isEmpty ? .clear : Color.green.opacity(0.55), radius: 3)

                if let first = model.connectedDevices.first {
                    let extra = model.connectedDevices.count > 1 ? " +\(model.connectedDevices.count - 1)" : ""
                    Text("\(first)\(extra)")
                        .font(.system(size: 12.5, weight: .medium))
                        .lineLimit(1)
                } else {
                    Text("Waiting for controller…")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04))
                    .overlay(
                        Capsule()
                            .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.07), lineWidth: 0.5)
                    )
            )

            Spacer()

            Picker("", selection: $model.isActive) {
                Text("Configure").tag(false)
                Text("Active").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 164)
            .help("Configure mode lets you press gamepad buttons to select them without sending shortcuts. Active mode sends shortcuts to other apps.")

            Rectangle()
                .fill(Color.primary.opacity(0.12))
                .frame(width: 0.5, height: 18)

            Button("Open…") { model.openFilePanel() }
                .controlSize(.regular)
                .help("Open a JSON keymap file (⌘O)")

            Button("Save") { model.save() }
                .controlSize(.regular)
                .buttonStyle(.borderedProminent)
                .disabled(!model.hasUnsavedChanges && model.currentFilePath != nil && FileManager.default.fileExists(atPath: model.currentFilePath!))
                .help("Save keymap to current JSON file (⌘S)")

            Button("Save As…") { model.saveAsPanel() }
                .controlSize(.regular)
                .help("Save keymap to a new JSON file (⇧⌘S)")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var accessibilityBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 12))
                .foregroundStyle(.orange)
            Text("Accessibility permission is required to send shortcuts to other apps.")
                .font(.system(size: 12))
            Spacer()
            Button("Grant Access") { model.requestAccessibility() }
                .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(colorScheme == .dark ? 0.14 : 0.09))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(.red)
            Text(message)
                .font(.system(size: 12))
                .lineLimit(2)
            Spacer()
            Button("Dismiss") { model.errorMessage = nil }
                .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.red.opacity(colorScheme == .dark ? 0.14 : 0.08))
    }

    // MARK: - Right Pane: Inspector & Mappings List

    private var inspectorPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            selectedControlEditor
                .padding(16)

            hairlineDivider

            deadzoneEditor
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

            hairlineDivider

            mappingsList
        }
    }

    private var selectedControlEditor: some View {
        let info = controlInfo(for: model.selectedControl)
        let currentMapping = model.mappings[model.selectedControl]

        return VStack(alignment: .leading, spacing: 12) {
            // Selected control header
            HStack(alignment: .center) {
                Text(info.title)
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                Text(info.id)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055))
                    )
            }

            // Native-style Shortcut Recorder Surface (outer radius 10, inner padding 4 -> inner radius 6)
            HStack(spacing: 6) {
                Button {
                    model.toggleRecording()
                } label: {
                    HStack(spacing: 8) {
                        if model.isRecording {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 7, height: 7)
                            Text("Press any shortcut…")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.primary)
                        } else if let currentMapping {
                            Text(shortcutDisplayLabel(currentMapping))
                                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.06))
                                )
                            Text("Click to re-record")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        } else {
                            Image(systemName: "keyboard")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            Text("Click to record shortcut")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 34)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if model.isRecording {
                    Button("Cancel") { model.stopRecording() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                        )
                } else if currentMapping != nil {
                    Button {
                        model.clearMapping(for: model.selectedControl)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.primary.opacity(0.06))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Clear mapping")
                }
            }
            .padding(4)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .textBackgroundColor))
                    .shadow(
                        color: colorScheme == .dark ? .clear : .black.opacity(0.05),
                        radius: 2,
                        x: 0,
                        y: 1
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        model.isRecording
                            ? Color.accentColor
                            : Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.12),
                        lineWidth: model.isRecording ? 1.5 : 1
                    )
            )
            .animation(.easeOut(duration: 0.15), value: model.isRecording)

            // Direct text input (live-applies valid shortcuts as you type)
            VStack(alignment: .leading, spacing: 5) {
                TextField("Or type: cmd+shift+4, ctrl+left, space", text: $model.shortcutDraft)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11.5, design: .monospaced))
                    .onChange(of: model.shortcutDraft) { newValue in
                        model.handleDraftChanged(newValue)
                    }
                    .onSubmit { model.applyDraft() }

                if let error = model.draftError {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                }
            }
        }
    }

    private var deadzoneEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Deadzone")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(String(format: "%.2f", model.deadzone))
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }
            Slider(
                value: Binding(
                    get: { model.deadzone },
                    set: { model.setDeadzone($0) }
                ),
                in: 0.1...0.9,
                step: 0.05
            )
            .controlSize(.small)
        }
    }

    private var mappingsList: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Mappings")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(model.mappings.count)")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.top, 11)
            .padding(.bottom, 7)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        if model.mappings.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("No shortcuts mapped yet")
                                    .font(.system(size: 12, weight: .medium))
                                Text("Click any control on the pad or press a physical button, then record a shortcut.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 16)
                        } else {
                            ForEach(model.mappings.keys.sorted(), id: \.self) { key in
                                mappingRow(control: key, shortcut: model.mappings[key]!)
                                    .id(key)
                            }
                        }

                        let unmappedExtras = model.extraDetectedControls.filter { model.mappings[$0] == nil }
                        if !unmappedExtras.isEmpty {
                            Text("Other Detected Controls")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16)
                                .padding(.top, 10)
                                .padding(.bottom, 4)

                            ForEach(unmappedExtras, id: \.self) { control in
                                mappingRow(control: control, shortcut: nil)
                                    .id(control)
                            }
                        }
                    }
                    .padding(.bottom, 10)
                }
                .onChange(of: model.selectedControl) { target in
                    withAnimation(.easeOut(duration: 0.16)) {
                        proxy.scrollTo(target, anchor: .center)
                    }
                }
            }
        }
    }

    private func mappingRow(control: String, shortcut: String?) -> some View {
        let isSelected = model.selectedControl == control
        let isPressed = model.pressedControls.contains(control)

        return HStack(spacing: 8) {
            Circle()
                .fill(isPressed ? Color.accentColor : Color.clear)
                .frame(width: 6, height: 6)

            Text(control)
                .font(.system(size: 12, weight: .regular, design: .monospaced))
                .foregroundStyle(isSelected ? Color.accentColor : .primary)

            Spacer()

            if let shortcut {
                Text(shortcutDisplayLabel(shortcut))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2.5)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor))
                            .overlay(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.11), lineWidth: 0.75)
                            )
                    )

                Button {
                    model.clearMapping(for: control)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
                .help("Remove mapping")
            } else {
                Text("unmapped")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(colorScheme == .dark ? 0.18 : 0.10) : Color.clear)
        )
        .padding(.horizontal, 8)
        .contentShape(Rectangle())
        .onTapGesture {
            model.selectedControl = control
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: 6) {
            Button {
                model.openCurrentFileInEditor()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "doc.text")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text(model.displayFileName)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.primary)
                    Image(systemName: "arrow.up.forward")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.045))
                )
            }
            .buttonStyle(.plain)
            .help(model.currentFilePath.map { "Open \($0) in default editor (auto-syncs changes)" } ?? "Open keymap JSON")

            Button {
                model.copyFilePath()
            } label: {
                Image(systemName: model.didCopyPath ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(model.didCopyPath ? Color.green : .secondary)
                    .frame(width: 22, height: 20)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.045))
                    )
                    .animation(.easeOut(duration: 0.14), value: model.didCopyPath)
            }
            .buttonStyle(.plain)
            .disabled(model.currentFilePath == nil)
            .help(model.currentFilePath.map { "Copy path: \($0)" } ?? "Copy file path")

            if model.hasUnsavedChanges {
                Text("• Unsaved")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .padding(.leading, 2)
            }

            Spacer()

            if let status = model.statusMessage {
                Text(status)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color(nsColor: .controlBackgroundColor))
    }
}

// MARK: - Window & AppKit Host

@MainActor
final class KeybitdoWindowDelegate: NSObject, NSWindowDelegate, NSApplicationDelegate {
    let model: KeymapViewModel
    var window: NSWindow?

    init(model: KeymapViewModel) {
        self.model = model
    }

    @objc func openDocument(_ sender: Any?) {
        model.openFilePanel()
    }

    @objc func saveDocument(_ sender: Any?) {
        model.save()
    }

    @objc func saveDocumentAs(_ sender: Any?) {
        model.saveAsPanel()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        model.refreshAccessibility()
        model.checkForExternalFileChanges()
    }

    func windowWillClose(_ notification: Notification) {
        model.shutdown()
        NSApplication.shared.terminate(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.shutdown()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@MainActor
func runUI(configPath: String?, vendorID: Int?) -> Never {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    if let icon = makeAppIconImage() {
        app.applicationIconImage = icon
    }

    let model = KeymapViewModel(initialConfigPath: configPath, vendorID: vendorID)
    let delegate = KeybitdoWindowDelegate(model: model)
    app.delegate = delegate

    let mainMenu = NSMenu()
    let appMenuItem = NSMenuItem()
    let appMenu = NSMenu()
    appMenu.addItem(withTitle: "Quit keybitdo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    appMenuItem.submenu = appMenu
    mainMenu.addItem(appMenuItem)

    let fileMenuItem = NSMenuItem()
    let fileMenu = NSMenu(title: "File")
    let openItem = NSMenuItem(title: "Open…", action: #selector(KeybitdoWindowDelegate.openDocument(_:)), keyEquivalent: "o")
    openItem.target = delegate
    fileMenu.addItem(openItem)
    let saveItem = NSMenuItem(title: "Save", action: #selector(KeybitdoWindowDelegate.saveDocument(_:)), keyEquivalent: "s")
    saveItem.target = delegate
    fileMenu.addItem(saveItem)
    let saveAsItem = NSMenuItem(title: "Save As…", action: #selector(KeybitdoWindowDelegate.saveDocumentAs(_:)), keyEquivalent: "S")
    saveAsItem.target = delegate
    fileMenu.addItem(saveAsItem)
    fileMenu.addItem(.separator())
    fileMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    fileMenuItem.submenu = fileMenu
    mainMenu.addItem(fileMenuItem)

    let editMenuItem = NSMenuItem()
    let editMenu = NSMenu(title: "Edit")
    editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    editMenuItem.submenu = editMenu
    mainMenu.addItem(editMenuItem)
    app.mainMenu = mainMenu

    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 900, height: 560),
        styleMask: [.titled, .closable, .miniaturizable, .resizable],
        backing: .buffered,
        defer: false
    )
    window.title = "keybitdo"
    window.minSize = NSSize(width: 870, height: 520)
    window.contentView = NSHostingView(rootView: KeybitdoAppView(model: model))
    window.delegate = delegate
    window.center()
    window.makeKeyAndOrderFront(nil)
    delegate.window = window

    signal(SIGINT, SIG_IGN)
    let sigSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
    sigSource.setEventHandler {
        model.shutdown()
        exit(0)
    }
    sigSource.resume()

    model.startInputs()
    app.activate(ignoringOtherApps: true)
    app.run()
    exit(0)
}

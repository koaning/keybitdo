import Foundation
import KeybitdoCore

let usage = """
usage: keybitdo probe [--any]
       keybitdo run [--config keymap.json] [--any]

  probe   print every button/hat/axis change so you can find the names to map
  run     send the key or shortcut configured for each virtual button

  --config  path to the JSON keymap (default: keymap.json)
  --any     match any gamepad/joystick/Xbox-style pad, not just 8BitDo (VID 0x2DC8)
"""

struct Config: Decodable {
    var deadzone: Double?
    var map: [String: String]
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

// Line-buffer so `probe | tee` shows events as they happen.
setvbuf(stdout, nil, _IOLBF, 0)

var arguments = Array(CommandLine.arguments.dropFirst())
guard let command = arguments.first, !["-h", "--help", "help"].contains(command) else {
    print(usage)
    exit(arguments.isEmpty ? 1 : 0)
}
arguments.removeFirst()

var configPath = "keymap.json"
var vendorID: Int? = eightBitDoVendorID
while !arguments.isEmpty {
    switch arguments.removeFirst() {
    case "--any": vendorID = nil
    case "--config":
        guard !arguments.isEmpty else { fail("--config needs a path") }
        configPath = arguments.removeFirst()
    case let other: fail("unknown argument '\(other)'\n\n\(usage)")
    }
}

// Kept alive for the lifetime of the run loop.
var input: HIDInput?
var xinput: XInputUSB?
var signalSource: DispatchSourceSignal?

/// Calls `handler` on Ctrl-C, then exits.
func onInterrupt(_ handler: @escaping () -> Void) {
    signal(SIGINT, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
    source.setEventHandler {
        handler()
        xinput?.stop()
        exit(0)
    }
    source.resume()
    signalSource = source
}

switch command {
case "probe":
    let mapper = Mapper()
    let printEvent: HIDInput.EventHandler = { event, raw in
        let changes = mapper.handle(event)
        let detail: String
        switch event {
        case let .button(index, down): detail = "button_\(index) \(down ? "down" : "up")"
        case let .namedButton(name, down): detail = "\(name) \(down ? "down" : "up")"
        case let .hat(direction): detail = "hat \(direction.map(String.init) ?? "center")"
        case let .axis(name, value): detail = String(format: "axis %@ %.2f", name, value)
        case let .trigger(name, value): detail = String(format: "trigger %@ %.2f", name, value)
        }
        let virtual = changes.isEmpty ? "" : "  -> " + changes.map(\.description).joined(separator: ", ")
        print("\(raw)  \(detail)\(virtual)")
    }
    input = HIDInput(vendorID: vendorID, onEvent: printEvent, onRemove: { _ = mapper.releaseAll() })
    xinput = XInputUSB(vendorID: vendorID, onEvent: printEvent, onRemove: { _ = mapper.releaseAll() })
    onInterrupt {}

case "run":
    guard let data = FileManager.default.contents(atPath: configPath) else {
        fail("cannot read config '\(configPath)'")
    }
    let config: Config
    do {
        config = try JSONDecoder().decode(Config.self, from: data)
    } catch {
        fail("invalid config '\(configPath)': \(error)")
    }

    var shortcuts: [String: Shortcut] = [:]
    var errors: [String] = []
    for (name, string) in config.map.sorted(by: { $0.key < $1.key }) {
        do { shortcuts[name] = try parseShortcut(string) } catch { errors.append("  \(name): \(error)") }
    }
    guard errors.isEmpty else { fail("bad mappings in '\(configPath)':\n" + errors.joined(separator: "\n")) }

    if !ensureAccessibility() {
        print("Accessibility permission missing: grant it to this terminal in System Settings → Privacy & Security → Accessibility, then restart.")
    }

    let mapper = Mapper(deadzone: config.deadzone ?? 0.5)
    let poster = KeyPoster()
    var reportedUnmapped: Set<String> = []

    func apply(_ events: [VirtualEvent]) {
        for event in events {
            guard let shortcut = shortcuts[event.name] else {
                if event.pressed, reportedUnmapped.insert(event.name).inserted {
                    print("unmapped: \(event.name)")
                }
                continue
            }
            event.pressed ? poster.press(shortcut) : poster.release(shortcut)
        }
    }

    input = HIDInput(vendorID: vendorID,
                     onEvent: { event, _ in apply(mapper.handle(event)) },
                     onRemove: { apply(mapper.releaseAll()) })
    xinput = XInputUSB(vendorID: vendorID,
                       onEvent: { event, _ in apply(mapper.handle(event)) },
                       onRemove: { apply(mapper.releaseAll()) })
    onInterrupt { apply(mapper.releaseAll()) }
    print("loaded \(shortcuts.count) mappings from \(configPath)")

default:
    fail("unknown command '\(command)'\n\n\(usage)")
}

do {
    try input?.start()
} catch {
    fail("\(error.localizedDescription)")
}
xinput?.start()
print("waiting for \(vendorID == nil ? "any gamepad" : "8BitDo pad"); plug it in after starting keybitdo. Ctrl-C to quit")
CFRunLoopRun()

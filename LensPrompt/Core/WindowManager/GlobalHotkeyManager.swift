import Carbon.HIToolbox
import Foundation

enum GlobalHotkeyAction: UInt32, CaseIterable, Sendable {
    case playPause = 1
    case faster = 2
    case slower = 3
    case toggleVisibility = 4
    case toggleFocusMode = 5

    var keyCode: UInt32 {
        switch self {
        case .playPause: UInt32(kVK_Space)
        case .faster: UInt32(kVK_UpArrow)
        case .slower: UInt32(kVK_DownArrow)
        case .toggleVisibility: UInt32(kVK_ANSI_P)
        case .toggleFocusMode: UInt32(kVK_ANSI_F)
        }
    }

    var modifiers: UInt32 {
        UInt32(optionKey | cmdKey)
    }

    var displayShortcut: String {
        switch self {
        case .playPause: "⌥⌘Space"
        case .faster: "⌥⌘↑"
        case .slower: "⌥⌘↓"
        case .toggleVisibility: "⌥⌘P"
        case .toggleFocusMode: "⌥⌘F"
        }
    }

    var label: String {
        switch self {
        case .playPause: "Play / Pause"
        case .faster: "Faster Scroll"
        case .slower: "Slower Scroll"
        case .toggleVisibility: "Show / Hide Prompter"
        case .toggleFocusMode: "Toggle Focus Mode"
        }
    }
}

/// Registers system-wide macOS hotkeys via Carbon HIToolbox.
/// Works inside App Sandbox without Accessibility permissions and uses zero idle CPU.
@MainActor
final class GlobalHotkeyManager {
    private static let signature: OSType = 0x4C4E5350 // "LNSP"

    private let onAction: @MainActor (GlobalHotkeyAction) -> Void
    nonisolated(unsafe) private var eventHandlerRef: EventHandlerRef?
    nonisolated(unsafe) private var hotKeyRefs: [EventHotKeyRef] = []

    init(onAction: @escaping @MainActor (GlobalHotkeyAction) -> Void) {
        self.onAction = onAction
        registerHotkeys()
    }

    deinit {
        for ref in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
        }
    }

    private func registerHotkeys() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            Self.carbonEventCallback,
            1,
            &eventType,
            userData,
            &eventHandlerRef
        )

        guard installStatus == noErr else { return }

        for action in GlobalHotkeyAction.allCases {
            var hotKeyRef: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: Self.signature, id: action.rawValue)
            let status = RegisterEventHotKey(
                action.keyCode,
                action.modifiers,
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &hotKeyRef
            )
            if status == noErr, let hotKeyRef {
                hotKeyRefs.append(hotKeyRef)
            }
        }
    }

    private func handleHotkey(id: UInt32) {
        guard let action = GlobalHotkeyAction(rawValue: id) else { return }
        onAction(action)
    }

    private static let carbonEventCallback: EventHandlerUPP = { _, event, userData in
        guard let event, let userData else { return OSStatus(eventNotHandledErr) }

        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )

        guard status == noErr, hotKeyID.signature == GlobalHotkeyManager.signature else {
            return OSStatus(eventNotHandledErr)
        }

        let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
        let actionID = hotKeyID.id
        Task { @MainActor in
            manager.handleHotkey(id: actionID)
        }
        return noErr
    }
}

import Carbon
import Foundation

@MainActor
final class HotKeyController {
    private let actions: [UInt32: @MainActor () -> Void]
    private var hotKeys: [EventHotKeyRef] = []
    private var contextualHotKeys: [UInt32: EventHotKeyRef] = [:]
    private var eventHandler: EventHandlerRef?

    init(toggleVisibility: @escaping @MainActor () -> Void, attachSide: @escaping @MainActor () -> Void,
         deleteGuide: @escaping @MainActor () -> Void, addHorizontalGuide: @escaping @MainActor () -> Void,
         addVerticalGuide: @escaping @MainActor () -> Void,
         nextGuide: @escaping @MainActor () -> Void,
         moveLeft: @escaping @MainActor () -> Void,
         moveRight: @escaping @MainActor () -> Void,
         moveUp: @escaping @MainActor () -> Void,
         moveDown: @escaping @MainActor () -> Void,
         clearSelection: @escaping @MainActor () -> Void,
         toggleGuidesLocked: @escaping @MainActor () -> Void,
         toggleGuidesHidden: @escaping @MainActor () -> Void) {
        actions = [
            1: toggleVisibility, 2: attachSide, 3: deleteGuide, 4: addHorizontalGuide, 5: addVerticalGuide,
            6: nextGuide, 7: moveLeft, 8: moveRight, 9: moveUp, 10: moveDown, 11: clearSelection,
            12: toggleGuidesLocked, 13: toggleGuidesHidden
        ]
    }

    func setRulerKeysEnabled(_ enabled: Bool) {
        let keys: [(UInt32, UInt32)] = [
            (6, UInt32(kVK_Tab)),
            (7, UInt32(kVK_LeftArrow)),
            (8, UInt32(kVK_RightArrow)),
            (9, UInt32(kVK_UpArrow)),
            (10, UInt32(kVK_DownArrow)),
            (11, UInt32(kVK_Escape))
        ]
        if enabled {
            for (id, keyCode) in keys where contextualHotKeys[id] == nil {
                contextualHotKeys[id] = register(keyCode: keyCode, id: id, modifiers: 0)
            }
        } else {
            for (id, ref) in contextualHotKeys {
                UnregisterEventHotKey(ref)
                contextualHotKeys[id] = nil
            }
        }
    }

    func setDeleteEnabled(_ enabled: Bool) {
        if enabled && contextualHotKeys[3] == nil {
            contextualHotKeys[3] = register(keyCode: UInt32(kVK_Delete), id: 3, modifiers: 0)
        } else if !enabled, let hotKey = contextualHotKeys[3] {
            UnregisterEventHotKey(hotKey)
            contextualHotKeys[3] = nil
        }
    }

    func register() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard result == noErr, identifier.signature == 0x4C4E4A4C else {
                return OSStatus(eventNotHandledErr)
            }
            let controller = Unmanaged<HotKeyController>.fromOpaque(context).takeUnretainedValue()
            let id = identifier.id
            Task { @MainActor in controller.actions[id]?() }
            return noErr
        }, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
        guard status == noErr else {
            NSLog("Could not install hotkey handler: %d", status)
            return
        }

        register(keyCode: UInt32(kVK_ANSI_T), id: 1, modifiers: UInt32(optionKey | shiftKey))
        register(keyCode: UInt32(kVK_ANSI_A), id: 2, modifiers: UInt32(optionKey | shiftKey))
        register(keyCode: UInt32(kVK_ANSI_H), id: 4, modifiers: UInt32(optionKey | shiftKey))
        register(keyCode: UInt32(kVK_ANSI_V), id: 5, modifiers: UInt32(optionKey | shiftKey))
        register(keyCode: UInt32(kVK_ANSI_L), id: 12, modifiers: UInt32(optionKey | shiftKey))
        register(keyCode: UInt32(kVK_ANSI_G), id: 13, modifiers: UInt32(optionKey | shiftKey))
    }

    @discardableResult
    private func register(keyCode: UInt32, id: UInt32, modifiers: UInt32) -> EventHotKeyRef? {
        let identifier = EventHotKeyID(signature: 0x4C4E4A4C, id: id)
        var hotKey: EventHotKeyRef?
        let registration = RegisterEventHotKey(keyCode, modifiers, identifier, GetApplicationEventTarget(), 0, &hotKey)
        if registration != noErr {
            NSLog("Could not register hotkey %u: %d", id, registration)
            return nil
        }
        if id <= 5 || id >= 12, let hotKey { hotKeys.append(hotKey) }
        return hotKey
    }
}

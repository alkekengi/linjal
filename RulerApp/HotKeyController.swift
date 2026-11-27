import Carbon
import Foundation

@MainActor
final class HotKeyController {
    private let actions: [UInt32: @MainActor () -> Void]
    private var hotKeys: [EventHotKeyRef] = []
    private var eventHandler: EventHandlerRef?
    private var deleteHotKey: EventHotKeyRef?

    init(toggleVisibility: @escaping @MainActor () -> Void, attachSide: @escaping @MainActor () -> Void,
         deleteMarker: @escaping @MainActor () -> Void, addHorizontalRule: @escaping @MainActor () -> Void,
         addVerticalRule: @escaping @MainActor () -> Void) {
        actions = [1: toggleVisibility, 2: attachSide, 3: deleteMarker, 4: addHorizontalRule, 5: addVerticalRule]
    }

    func setDeleteEnabled(_ enabled: Bool) {
        if enabled && deleteHotKey == nil {
            let identifier = EventHotKeyID(signature: 0x52554C52, id: 3)
            let status = RegisterEventHotKey(UInt32(kVK_Delete), 0, identifier, GetApplicationEventTarget(), 0, &deleteHotKey)
            if status != noErr { NSLog("Could not register delete hotkey: %d", status) }
        } else if !enabled, let hotKey = deleteHotKey {
            UnregisterEventHotKey(hotKey)
            deleteHotKey = nil
        }
    }

    func register() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard result == noErr, identifier.signature == 0x52554C52 else {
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

        register(keyCode: UInt32(kVK_ANSI_T), id: 1)
        register(keyCode: UInt32(kVK_ANSI_A), id: 2)
        register(keyCode: UInt32(kVK_ANSI_H), id: 4)
        register(keyCode: UInt32(kVK_ANSI_V), id: 5)
    }

    private func register(keyCode: UInt32, id: UInt32) {
        let identifier = EventHotKeyID(signature: 0x52554C52, id: id)
        var hotKey: EventHotKeyRef?
        let registration = RegisterEventHotKey(keyCode, UInt32(optionKey | shiftKey), identifier, GetApplicationEventTarget(), 0, &hotKey)
        if registration != noErr {
            NSLog("Could not register hotkey %u: %d", id, registration)
        } else if let hotKey {
            hotKeys.append(hotKey)
        }
    }
}

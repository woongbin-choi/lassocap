import AppKit
import Carbon.HIToolbox

/// Carbon RegisterEventHotKey 기반 전역 단축키. 손쉬운 사용 권한이 필요 없다.
final class HotkeyManager {
    static let shared = HotkeyManager()

    var onTrigger: ((ShapeKind) -> Void)?

    private var refs: [EventHotKeyRef] = []
    private var idMap: [UInt32: ShapeKind] = [:]
    private var handlerInstalled = false
    private let signature: OSType = 0x4C53_4350 // 'LSCP'

    func installHandler() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hkID = EventHotKeyID()
            let st = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                       EventParamType(typeEventHotKeyID), nil,
                                       MemoryLayout<EventHotKeyID>.size, nil, &hkID)
            if st == noErr {
                let id = hkID.id
                DispatchQueue.main.async { HotkeyManager.shared.fire(id) }
            }
            return noErr
        }, 1, &spec, nil, nil)
    }

    private func fire(_ id: UInt32) {
        if let kind = idMap[id] { onTrigger?(kind) }
    }

    /// 설정값으로 전부 다시 등록. 등록에 실패한(다른 앱이 쓰는 등) 모양 목록을 돌려준다.
    @discardableResult
    func registerAll() -> [ShapeKind] {
        unregisterAll()
        if Settings.shared.hotkeysPaused { return [] }
        var failed: [ShapeKind] = []
        let hotkeys = Settings.shared.hotkeys
        for kind in ShapeKind.allCases {
            guard let combo = hotkeys[kind] else { continue }
            var ref: EventHotKeyRef?
            let hkID = EventHotKeyID(signature: signature, id: UInt32(kind.digit))
            let st = RegisterEventHotKey(combo.keyCode, combo.modifiers, hkID,
                                         GetApplicationEventTarget(), 0, &ref)
            if st == noErr, let ref {
                refs.append(ref)
                idMap[hkID.id] = kind
            } else {
                failed.append(kind)
            }
        }
        return failed
    }

    func unregisterAll() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        idMap.removeAll()
    }
}

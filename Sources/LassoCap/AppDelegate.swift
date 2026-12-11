import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var overlay: OverlayController?
    private var settingsWC: SettingsWindowController?
    private var capturing = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let icon = NSImage(systemSymbolName: "lasso", accessibilityDescription: "LassoCap")
            ?? NSImage(systemSymbolName: "scissors", accessibilityDescription: "LassoCap")
        icon?.isTemplate = true
        statusItem.button?.image = icon
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        HotkeyManager.shared.installHandler()
        HotkeyManager.shared.onTrigger = { [weak self] kind in self?.startCapture(kind) }
        applyHotkeys()

        Updater.shared.startAutomaticChecks()

        if !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
        }
    }

    // MARK: 메뉴

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if let r = Updater.shared.available {
            let up = NSMenuItem(title: "새 버전 \(r.version) 업데이트…", action: #selector(openSettings), keyEquivalent: "")
            up.target = self
            up.image = NSImage(systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: nil)
            menu.addItem(up)
            menu.addItem(.separator())
        }
        let hotkeys = Settings.shared.hotkeys
        let paused = Settings.shared.hotkeysPaused
        for kind in ShapeKind.allCases {
            let keyText = paused ? "" : "   \(hotkeys[kind]?.display ?? "")"
            let item = NSMenuItem(title: "\(kind.menuTitle)\(keyText)", action: #selector(captureFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.tag = kind.digit
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let pause = NSMenuItem(title: "단축키 일시정지", action: #selector(togglePause), keyEquivalent: "")
        pause.target = self
        pause.state = paused ? .on : .off
        menu.addItem(pause)
        let fill = NSMenuItem(title: "모양 바깥을 흰색으로 채우기", action: #selector(toggleFill), keyEquivalent: "")
        fill.target = self
        fill.state = Settings.shared.fillWhite ? .on : .off
        menu.addItem(fill)
        menu.addItem(colorMenuItem())
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "단축키 설정…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        let perm = NSMenuItem(title: "화면 기록 권한 열기…", action: #selector(openPermission), keyEquivalent: "")
        perm.target = self
        menu.addItem(perm)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "LassoCap 종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func captureFromMenu(_ sender: NSMenuItem) {
        guard let kind = ShapeKind.fromDigit(sender.tag) else { return }
        // 메뉴가 닫힌 뒤 찍히도록 살짝 늦춘다
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self.startCapture(kind) }
    }

    private var combine: CombineController?

    /// 이미지 합치기 창. 이미 떠 있으면 앞으로 가져온다.
    func openCombine() {
        overlay?.close()
        if let combine { combine.show(); return }
        let c = CombineController()
        c.onClose = { [weak self] in self?.combine = nil }
        combine = c
        c.show()
    }

    @objc private func togglePause() {
        Settings.shared.hotkeysPaused.toggle()
        applyHotkeys()
    }

    // MARK: 강조 색

    private func colorMenuItem() -> NSMenuItem {
        let current = Settings.shared.strokeColorHex
        let item = NSMenuItem(title: "강조 브러시 색", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        var matched = false
        for (i, preset) in Settings.presetColors.enumerated() {
            let mi = NSMenuItem(title: "\(preset.name)   (오버레이에서 \(i + 1))",
                                action: #selector(pickPreset(_:)), keyEquivalent: "")
            mi.target = self
            mi.representedObject = preset.hex
            mi.image = swatch(hex: preset.hex)
            if preset.hex == current { mi.state = .on; matched = true }
            sub.addItem(mi)
        }
        sub.addItem(.separator())
        let custom = NSMenuItem(title: matched ? "직접 고르기…" : "직접 고르기… (#\(current))",
                                action: #selector(openColorPanel), keyEquivalent: "")
        custom.target = self
        if !matched { custom.state = .on; custom.image = swatch(hex: current) }
        sub.addItem(custom)
        item.submenu = sub
        item.image = swatch(hex: current)
        return item
    }

    private func swatch(hex: String) -> NSImage {
        NSImage(size: NSSize(width: 14, height: 14), flipped: false) { r in
            NSColor(cgColor: Settings.color(hex: hex))?.setFill()
            let p = NSBezierPath(ovalIn: r.insetBy(dx: 1, dy: 1))
            p.fill()
            NSColor(white: 0.5, alpha: 0.6).setStroke()
            p.lineWidth = 0.5
            p.stroke()
            return true
        }
    }

    @objc private func pickPreset(_ sender: NSMenuItem) {
        if let hex = sender.representedObject as? String { Settings.shared.strokeColorHex = hex }
    }

    @objc private func openColorPanel() {
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.color = NSColor(cgColor: Settings.shared.strokeColor) ?? .red
        panel.setTarget(self)
        panel.setAction(#selector(colorPanelChanged(_:)))
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    @objc private func colorPanelChanged(_ sender: NSColorPanel) {
        Settings.shared.strokeColorHex = Settings.hex(from: sender.color)
    }

    @objc private func toggleFill() {
        Settings.shared.fillWhite.toggle()
    }

    /// 이미 실행 중인데 Finder·Spotlight 에서 다시 열면 설정 창을 띄운다.
    /// 메뉴바 아이콘이 노치에 가려지거나 메뉴 막대 설정에서 꺼져도 설정·종료할 수 있게.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return false
    }

    @objc func openSettings() {
        if settingsWC == nil {
            settingsWC = SettingsWindowController(onChange: { [weak self] in self?.applyHotkeys() })
        }
        settingsWC?.present()
    }

    @objc private func openPermission() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: 단축키

    func applyHotkeys() {
        let failed = HotkeyManager.shared.registerAll()
        guard !failed.isEmpty else { return }
        let hotkeys = Settings.shared.hotkeys
        let list = failed.map { "\($0.menuTitle) (\(hotkeys[$0]?.display ?? "?"))" }.joined(separator: ", ")
        let a = NSAlert()
        a.messageText = "단축키를 등록하지 못했습니다"
        a.informativeText = "\(list)\n다른 앱이 이미 쓰고 있을 수 있습니다. 설정에서 다른 조합으로 바꿔 주세요."
        NSApp.activate(ignoringOtherApps: true)
        a.runModal()
    }

    // MARK: 캡처

    private func startCapture(_ kind: ShapeKind) {
        if kind == .combine {
            openCombine()
            return
        }
        if let overlay {
            overlay.setShape(kind)
            return
        }
        guard !capturing else { return }
        capturing = true
        let previous = NSWorkspace.shared.frontmostApplication
        Task { @MainActor in
            defer { self.capturing = false }
            do {
                let shots = try await ScreenGrabber.captureAll()
                guard !shots.isEmpty else { return }
                if kind == .fullscreen {
                    // 전체 화면: 오버레이 없이 마우스가 있는 화면을 바로 복사
                    let mouse = NSEvent.mouseLocation
                    let shot = shots.first(where: { $0.screen.frame.contains(mouse) }) ?? shots[0]
                    let scale = shot.screen.backingScaleFactor
                    ClipboardWriter.write(shot.image, pointScale: scale)
                    NSSound(named: "Pop")?.play()
                    CopyToast.show(detail: OverlayController.detail(title: kind.title, image: shot.image, scale: scale),
                                   on: shot.screen)
                    return
                }
                let oc = OverlayController(shots: shots, shape: kind, previousApp: previous)
                oc.onClose = { [weak self] in self?.overlay = nil }
                self.overlay = oc
                oc.show()
            } catch {
                self.showPermissionAlert(error)
            }
        }
    }

    private func showPermissionAlert(_ error: Error) {
        let a = NSAlert()
        a.messageText = "화면을 캡처할 수 없습니다"
        a.informativeText = "시스템 설정 → 개인정보 보호 및 보안 → 화면 및 시스템 오디오 기록에서 LassoCap 을 켠 뒤 앱을 다시 실행해 주세요.\n\n(\(error.localizedDescription))"
        a.addButton(withTitle: "설정 열기")
        a.addButton(withTitle: "닫기")
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn { openPermission() }
    }
}

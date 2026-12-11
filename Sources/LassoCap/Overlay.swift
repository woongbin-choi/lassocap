import AppKit
import Carbon.HIToolbox

/// 다른 앱을 활성 상태로 둔 채로도 키 입력(ESC·Enter·숫자·색 키)을 받는 패널.
/// macOS 14+ 에서는 앱 활성화가 거절될 수 있어 일반 창이면 키가 안 먹는다.
final class OverlayWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// 캡처 한 번 동안 모든 디스플레이 위에 뜨는 오버레이 묶음.
final class OverlayController {
    private var windows: [OverlayWindow] = []
    private var views: [OverlayView] = []
    private let previousApp: NSRunningApplication?
    var onClose: (() -> Void)?
    /// 복사 대상(테스트에서는 전용 페이스트보드로 바꾼다)
    var pasteboard: NSPasteboard = .general
    /// 테스트용: 화면 없이 뷰를 직접 붙일 때
    func attachForTesting(_ view: OverlayView) { views.append(view); view.controller = self }

    init(shots: [ScreenShot], shape: ShapeKind, previousApp: NSRunningApplication?) {
        self.previousApp = previousApp
        for shot in shots {
            let win = OverlayWindow(contentRect: shot.screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                    backing: .buffered, defer: false)
            win.becomesKeyOnlyIfNeeded = false
            win.hidesOnDeactivate = false
            win.setFrame(shot.screen.frame, display: false)
            win.level = .screenSaver
            win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            win.isOpaque = false
            win.backgroundColor = .clear
            win.hasShadow = false
            win.acceptsMouseMovedEvents = true
            win.isReleasedWhenClosed = false
            let view = OverlayView(frame: NSRect(origin: .zero, size: shot.screen.frame.size),
                                   image: shot.image, scale: shot.screen.backingScaleFactor, shape: shape)
            view.controller = self
            win.contentView = view
            windows.append(win)
            views.append(view)
        }
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        let mouse = NSEvent.mouseLocation
        for (win, view) in zip(windows, views) {
            win.orderFrontRegardless()
            if win.frame.contains(mouse) {
                win.makeKey()
                win.makeFirstResponder(view)
            }
        }
        if !windows.contains(where: { $0.isKeyWindow }), let first = windows.first {
            first.makeKey()
            first.makeFirstResponder(first.contentView)
        }
        NSCursor.crosshair.set()
    }

    func setShape(_ kind: ShapeKind) {
        guard kind.isCaptureShape else { return }
        if kind == .fullscreen {
            // 오버레이가 떠 있을 때 전체 화면을 고르면 마우스가 있는 화면을 그대로 복사한다
            let mouse = NSEvent.mouseLocation
            if let view = views.first(where: { $0.window?.frame.contains(mouse) == true }) ?? views.first {
                copyFullScreen(from: view)
            }
            return
        }
        views.forEach { $0.setShape(kind) }
    }

    /// 마지막 복사 결과 설명 (알림 부제·테스트 확인용)
    private(set) var lastCopyDetail: String?
    /// 테스트에서는 알림·소리를 끈다
    var showsToast = true

    func copy(from view: OverlayView) {
        guard let clip = view.selection,
              let img = Cropper.render(screenImage: view.image, screenSize: view.bounds.size, clip: clip,
                                       strokes: view.strokes, fillWhite: Settings.shared.fillWhite)
        else { close(); return }
        finishCopy(img, scale: view.scale, title: view.shape.title)
    }

    func copyFullScreen(from view: OverlayView) {
        finishCopy(view.image, scale: view.scale, title: ShapeKind.fullscreen.title)
    }

    private func finishCopy(_ img: CGImage, scale: CGFloat, title: String) {
        ClipboardWriter.write(img, pointScale: scale, to: pasteboard)
        lastCopyDetail = OverlayController.detail(title: title, image: img, scale: scale)
        let screen = views.first(where: { $0.window?.frame.contains(NSEvent.mouseLocation) == true })?.window?.screen
        close()
        if showsToast {
            NSSound(named: "Pop")?.play()
            CopyToast.show(detail: lastCopyDetail, on: screen)
        }
    }

    /// "사각형 · 640 × 320" — 크기는 화면 point 기준
    static func detail(title: String, image: CGImage, scale: CGFloat) -> String {
        "\(title) · \(Int((CGFloat(image.width) / scale).rounded())) × \(Int((CGFloat(image.height) / scale).rounded()))"
    }

    func close() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        views.removeAll()
        previousApp?.activate()
        onClose?()
    }
}

/// 고정된 화면 이미지를 보여 주고 영역 지정 → 강조 → 복사를 처리한다.
final class OverlayView: NSView {
    let image: CGImage
    let scale: CGFloat
    weak var controller: OverlayController?

    private enum Phase { case idle, selecting, annotating, stroking }
    private var phase = Phase.idle
    private(set) var shape: ShapeKind
    /// 테스트용 현재 단계 이름
    var phaseName: String { "\(phase)" }
    var currentStrokeHex: String { Settings.hex(from: NSColor(cgColor: strokeColor) ?? .red) }

    private var start = CGPoint.zero
    private var current = CGPoint.zero
    private var points: [CGPoint] = []
    private var constrained = false
    private var spaceHeld = false
    /// 캡처 단축키(⇧1 등)를 누른 손이 아직 ⇧ 를 떼지 않았으면 비율 고정으로 오인하지 않는다.
    var shiftReleasedSinceOpen = !NSEvent.modifierFlags.contains(.shift)
    /// 직전 클릭이 선을 긋지 않은 '그냥 클릭'이었는지 (더블클릭 판정용)
    private var lastUpWasTap = false

    private(set) var selection: CGPath?
    private(set) var strokes: [Stroke] = []
    private var strokePoints: [CGPoint] = []
    /// 강조선 굵기 (고정)
    private let strokeWidth: CGFloat = 4
    private var strokeColor: CGColor = Settings.shared.strokeColor
    private var paletteRects: [(rect: CGRect, hex: String)] = []

    init(frame: NSRect, image: CGImage, scale: CGFloat, shape: ShapeKind) {
        self.image = image
        self.scale = scale
        self.shape = shape
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    func setShape(_ kind: ShapeKind) {
        guard phase == .idle || phase == .selecting else { return }
        shape = kind
        needsDisplay = true
    }

    private var livePath: CGPath? {
        switch phase {
        case .selecting:
            return shape.shape.path(start: start, current: current, points: points, constrained: constrained)
        case .annotating, .stroking:
            return selection
        case .idle:
            return nil
        }
    }

    // MARK: 그리기

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.draw(image, in: bounds)

        // 전체를 어둡게 한 뒤 선택 영역 안만 원본으로 다시 그린다.
        // 자르기(Cropper)와 같은 nonzero 규칙이라 선이 교차해도 구멍이 생기지 않고 결과와 똑같이 보인다.
        ctx.setFillColor(CGColor(gray: 0, alpha: 0.45))
        ctx.fill(bounds)
        if let p = livePath {
            ctx.saveGState()
            ctx.addPath(p)
            ctx.clip()
            ctx.draw(image, in: bounds)
            ctx.restoreGState()
        }

        // 테두리: 자유형을 그리는 중에는 닫힌 모양 대신 지나온 선만 보여 준다
        let drawingFreeform = phase == .selecting && shape == .freeform
        let outline: CGPath? = drawingFreeform ? smoothPath(points + [current], closed: false) : livePath
        if let p = outline {
            strokeOutline(ctx, p)
        }
        if drawingFreeform, let first = points.first, points.count > 2 {
            ctx.saveGState()
            if FreeformShape.isNearStart(points + [current]) {
                // 자석 표시: 여기서 놓으면 매끈하게 닫힌다
                ctx.setFillColor(CGColor(red: 0.2, green: 0.85, blue: 0.4, alpha: 0.9))
                ctx.fillEllipse(in: CGRect(x: first.x - 7, y: first.y - 7, width: 14, height: 14))
            } else {
                // 놓으면 이 직선으로 닫힌다는 흐린 안내선
                ctx.setLineWidth(1)
                ctx.setLineDash(phase: 0, lengths: [3, 5])
                ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.45))
                ctx.move(to: current)
                ctx.addLine(to: first)
                ctx.strokePath()
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.8))
                ctx.fillEllipse(in: CGRect(x: first.x - 4, y: first.y - 4, width: 8, height: 8))
            }
            ctx.restoreGState()
        }

        // 강조선은 선택 영역 안에만 보이게
        if let sel = selection, !(strokes.isEmpty && strokePoints.isEmpty) {
            ctx.saveGState()
            ctx.addPath(sel)
            ctx.clip()
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            for s in strokes {
                ctx.setStrokeColor(s.color)
                ctx.setLineWidth(s.width)
                ctx.addPath(s.path)
                ctx.strokePath()
            }
            if strokePoints.count > 1 {
                ctx.setStrokeColor(strokeColor)
                ctx.setLineWidth(strokeWidth)
                ctx.addPath(smoothPath(strokePoints, closed: false))
                ctx.strokePath()
            }
            ctx.restoreGState()
        }

        drawHint()
    }

    private func strokeOutline(_ ctx: CGContext, _ p: CGPath) {
        ctx.saveGState()
        ctx.setLineWidth(1.5)
        ctx.setLineJoin(.round)
        ctx.addPath(p)
        ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.8))
        ctx.strokePath()
        ctx.setLineDash(phase: 0, lengths: [6, 4])
        ctx.addPath(p)
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawHint() {
        let text: String
        switch phase {
        case .idle, .selecting:
            text = "\(shape.title) · 드래그로 영역 지정   1 전체 복사 · 2~4 모양 변경 · ⇧ 비율 고정 · Space 누른 채 놓기=바로 복사 · ESC 취소"
        case .annotating, .stroking:
            text = "드래그로 강조 · 숫자 1~8 또는 클릭으로 색 선택 · Enter/더블클릭 복사 · ⌘Z 되돌리기 · ESC 취소"
        }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let size = str.size()
        let box = NSRect(x: (bounds.width - size.width) / 2 - 14, y: bounds.height - size.height - 60,
                         width: size.width + 28, height: size.height + 12)
        NSColor(white: 0, alpha: 0.7).setFill()
        NSBezierPath(roundedRect: box, xRadius: 8, yRadius: 8).fill()
        str.draw(at: NSPoint(x: box.minX + 14, y: box.minY + 6))

        paletteRects = []
        if phase == .annotating || phase == .stroking { drawPalette(below: box) }
    }

    /// 힌트 아래에 색 동그라미 팔레트. 현재 색은 굵은 테두리로 표시한다.
    private func drawPalette(below box: NSRect) {
        let presets = Settings.presetColors
        let d: CGFloat = 22, gap: CGFloat = 10
        let total = CGFloat(presets.count) * d + CGFloat(presets.count - 1) * gap
        let bg = NSRect(x: (bounds.width - total) / 2 - 12, y: box.minY - d - 26, width: total + 24, height: d + 16)
        NSColor(white: 0, alpha: 0.7).setFill()
        NSBezierPath(roundedRect: bg, xRadius: bg.height / 2, yRadius: bg.height / 2).fill()
        let current = Settings.hex(from: NSColor(cgColor: strokeColor) ?? .red)
        for (i, preset) in presets.enumerated() {
            let r = NSRect(x: bg.minX + 12 + CGFloat(i) * (d + gap), y: bg.minY + 8, width: d, height: d)
            NSColor(cgColor: Settings.color(hex: preset.hex))?.setFill()
            NSBezierPath(ovalIn: r).fill()
            let ring = NSBezierPath(ovalIn: r.insetBy(dx: -3, dy: -3))
            if preset.hex == current {
                ring.lineWidth = 2.5
                NSColor.white.setStroke()
            } else {
                ring.lineWidth = 1
                NSColor(white: 1, alpha: 0.3).setStroke()
            }
            ring.stroke()
            // 왼쪽 위에 작은 숫자 (숫자 키로 고를 때 보는 번호)
            let num = NSAttributedString(string: "\(i + 1)", attributes: [
                .font: NSFont.systemFont(ofSize: 9, weight: .bold),
                .foregroundColor: NSColor(white: 1, alpha: 0.9),
            ])
            let ns = num.size()
            let badge = NSRect(x: r.minX - 6, y: r.maxY - ns.height + 2, width: max(ns.width + 5, ns.height + 1), height: ns.height + 1)
            NSColor(white: 0, alpha: 0.85).setFill()
            NSBezierPath(roundedRect: badge, xRadius: badge.height / 2, yRadius: badge.height / 2).fill()
            num.draw(at: NSPoint(x: badge.midX - ns.width / 2, y: badge.minY + 0.5))
            paletteRects.append((r.insetBy(dx: -4, dy: -4), preset.hex))
        }
    }

    private func setStrokeColor(hex: String) {
        strokeColor = Settings.color(hex: hex)
        Settings.shared.strokeColorHex = hex
        needsDisplay = true
    }

    // MARK: 마우스

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        switch phase {
        case .annotating:
            if let hit = paletteRects.first(where: { $0.rect.contains(p) }) {
                setStrokeColor(hex: hit.hex)
                return
            }
            // 더블클릭 = 복사. 강조선을 그린 뒤에도 동작한다.
            // 단, 선을 그은 직후 같은 자리를 누른 경우는 더블클릭으로 보지 않는다.
            if event.clickCount >= 2 && lastUpWasTap {
                controller?.copy(from: self)
                return
            }
            strokePoints = [p]
            phase = .stroking
        case .idle, .selecting:
            start = p
            current = p
            points = [p]
            constrained = shiftConstrains(event)
            phase = .selecting
        case .stroking:
            break
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        switch phase {
        case .selecting:
            current = p
            constrained = shiftConstrains(event)
            if let last = points.last, hypot(p.x - last.x, p.y - last.y) > 2 { points.append(p) }
        case .stroking:
            if let last = strokePoints.last, hypot(p.x - last.x, p.y - last.y) > 1.5 { strokePoints.append(p) }
        default:
            return
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        switch phase {
        case .selecting:
            guard let path = livePath else { return }
            let box = path.boundingBoxOfPath
            if box.width < 5 || box.height < 5 {
                phase = .idle   // 클릭이나 아주 작은 드래그는 무시
            } else {
                selection = path
                phase = .annotating
                lastUpWasTap = false
                if spaceHeld { controller?.copy(from: self); return }
            }
        case .stroking:
            lastUpWasTap = strokePoints.count <= 1
            if strokePoints.count > 1 {
                strokes.append(Stroke(path: smoothPath(strokePoints, closed: false), width: strokeWidth, color: strokeColor))
            }
            strokePoints = []
            phase = .annotating
        default:
            break
        }
        needsDisplay = true
    }

    // MARK: 키보드

    private func shiftConstrains(_ event: NSEvent) -> Bool {
        shiftReleasedSinceOpen && event.modifierFlags.contains(.shift)
    }

    override func flagsChanged(with event: NSEvent) {
        if !event.modifierFlags.contains(.shift) { shiftReleasedSinceOpen = true }
        if phase == .selecting {
            constrained = shiftConstrains(event)
            needsDisplay = true
        }
    }

    override func keyDown(with event: NSEvent) {
        let cmd = event.modifierFlags.contains(.command)
        switch event.keyCode {
        case 53: // ESC
            controller?.close()
            return
        case 36, 76: // Enter
            if selection != nil { controller?.copy(from: self) }
            return
        case 49: // Space
            spaceHeld = true
            return
        default:
            break
        }
        // 글자가 아니라 키 위치(keyCode)로 판별한다. 한글 입력 상태에서는 z 가 "ㅋ", g 가 "ㅎ" 로 들어오기 때문.
        if (cmd && event.keyCode == UInt16(kVK_ANSI_Z)) || event.keyCode == UInt16(kVK_Delete) {
            undo()
            return
        }
        if cmd { return }
        if let d = OverlayView.digitKeyCodes[event.keyCode] {
            switch phase {
            case .idle, .selecting:
                // 영역 지정 전: 1 전체 복사, 2~4 모양 바꾸기
                if let kind = ShapeKind.fromDigit(d) { controller?.setShape(kind) }
            case .annotating, .stroking:
                // 영역 지정 후: 1~8 강조 색
                let presets = Settings.presetColors
                if d >= 1 && d <= presets.count { setStrokeColor(hex: presets[d - 1].hex) }
            }
        }
    }

    /// 숫자 키 위치 → 숫자 (윗줄 숫자키와 숫자 패드)
    static let digitKeyCodes: [UInt16: Int] = [
        UInt16(kVK_ANSI_1): 1, UInt16(kVK_ANSI_2): 2, UInt16(kVK_ANSI_3): 3, UInt16(kVK_ANSI_4): 4,
        UInt16(kVK_ANSI_5): 5, UInt16(kVK_ANSI_6): 6, UInt16(kVK_ANSI_7): 7, UInt16(kVK_ANSI_8): 8,
        UInt16(kVK_ANSI_Keypad1): 1, UInt16(kVK_ANSI_Keypad2): 2, UInt16(kVK_ANSI_Keypad3): 3, UInt16(kVK_ANSI_Keypad4): 4,
        UInt16(kVK_ANSI_Keypad5): 5, UInt16(kVK_ANSI_Keypad6): 6, UInt16(kVK_ANSI_Keypad7): 7, UInt16(kVK_ANSI_Keypad8): 8,
    ]

    /// ⌘ 조합은 AppKit 이 keyDown 전에 여기로 먼저 보낸다. 메뉴가 없는 앱이라 여기서 직접 받아야 확실하다.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, event.modifierFlags.contains(.command), event.keyCode == UInt16(kVK_ANSI_Z) {
            undo()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func keyUp(with event: NSEvent) {
        if event.keyCode == 49 { spaceHeld = false }
    }

    /// 강조선이 있으면 마지막 획을, 없으면 영역 선택 자체를 취소한다.
    private func undo() {
        if !strokes.isEmpty {
            strokes.removeLast()
        } else if selection != nil {
            selection = nil
            phase = .idle
        }
        needsDisplay = true
    }
}

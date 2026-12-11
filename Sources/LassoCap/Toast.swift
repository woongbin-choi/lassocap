import AppKit

/// 화면 가운데 잠깐 떴다 사라지는 "복사되었습니다" 알림. 검은 둥근 배경 + 초록 체크.
enum CopyToast {
    private static var panel: NSPanel?
    private static var hideWork: DispatchWorkItem?

    /// 마우스가 있는 화면 가운데에 띄운다. 테스트에서 확인할 수 있게 만든 패널을 돌려준다.
    @discardableResult
    static func show(title: String = "복사되었습니다", detail: String?, on screen: NSScreen? = nil,
                     duration: TimeInterval = 1.4) -> NSPanel {
        hideWork?.cancel()
        panel?.orderOut(nil)

        let content = ToastView(title: title, detail: detail)
        let size = content.fittingSize
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .screenSaver
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.contentView = content

        let target = screen ?? NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
        if let f = target?.frame {
            p.setFrameOrigin(NSPoint(x: f.midX - size.width / 2, y: f.midY - size.height / 2))
        }
        p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.15; p.animator().alphaValue = 1 }
        panel = p

        let work = DispatchWorkItem { [weak p] in
            guard let p else { return }
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.25; p.animator().alphaValue = 0 },
                                                 completionHandler: { p.orderOut(nil) })
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
        return p
    }
}

final class ToastView: NSView {
    let titleLabel: NSTextField
    let detailLabel: NSTextField?

    init(title: String, detail: String?) {
        titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 17, weight: .bold)
        titleLabel.textColor = .white
        if let detail {
            let l = NSTextField(labelWithString: detail)
            l.font = .systemFont(ofSize: 13, weight: .medium)
            l.textColor = NSColor(white: 1, alpha: 0.65)
            l.lineBreakMode = .byTruncatingMiddle
            detailLabel = l
        } else {
            detailLabel = nil
        }
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 0.08, alpha: 0.92).cgColor
        layer?.borderColor = NSColor(white: 1, alpha: 0.14).cgColor
        layer?.borderWidth = 1

        let check = CheckBadge()
        let texts = NSStackView(views: [titleLabel] + (detailLabel.map { [$0] } ?? []))
        texts.orientation = .vertical
        texts.alignment = .leading
        texts.spacing = 2
        let row = NSStackView(views: [check, texts])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 14
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -28),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
            widthAnchor.constraint(greaterThanOrEqualToConstant: 240),
            widthAnchor.constraint(lessThanOrEqualToConstant: 560),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        layer?.cornerRadius = bounds.height / 2   // 양 끝이 둥근 알약 모양
    }
}

/// 초록 원 안의 흰 체크
final class CheckBadge: NSView {
    override var intrinsicContentSize: NSSize { NSSize(width: 40, height: 40) }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(srgbRed: 0.20, green: 0.78, blue: 0.35, alpha: 1).setFill()
        NSBezierPath(ovalIn: bounds).fill()
        let c = NSBezierPath()
        c.move(to: NSPoint(x: bounds.width * 0.29, y: bounds.height * 0.52))
        c.line(to: NSPoint(x: bounds.width * 0.44, y: bounds.height * 0.36))
        c.line(to: NSPoint(x: bounds.width * 0.72, y: bounds.height * 0.66))
        c.lineWidth = 3.5
        c.lineCapStyle = .round
        c.lineJoinStyle = .round
        NSColor.white.setStroke()
        c.stroke()
    }
}

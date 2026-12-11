import AppKit
import ScreenCaptureKit

struct ScreenShot {
    let screen: NSScreen
    let image: CGImage
}

enum ScreenGrabber {
    /// 모든 디스플레이를 지금 상태로 찍는다. 화면 기록 권한이 없으면 throw.
    @MainActor
    static func captureAll() async throws -> [ScreenShot] {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        var result: [ScreenShot] = []
        for screen in NSScreen.screens {
            guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                  let display = content.displays.first(where: { $0.displayID == num }) else { continue }
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let cfg = SCStreamConfiguration()
            let scale = screen.backingScaleFactor
            cfg.width = Int(screen.frame.width * scale)
            cfg.height = Int(screen.frame.height * scale)
            cfg.showsCursor = false
            cfg.captureResolution = .best
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
            result.append(ScreenShot(screen: screen, image: image))
        }
        return result
    }
}

enum Cropper {
    /// 화면 이미지에서 clip 모양만 잘라 강조선을 합성한다. 좌표는 화면 point(좌하단 원점).
    static func render(screenImage: CGImage, screenSize: CGSize, clip: CGPath,
                       strokes: [Stroke], fillWhite: Bool) -> CGImage? {
        let scale = CGFloat(screenImage.width) / screenSize.width
        let bbox = clip.boundingBoxOfPath
            .intersection(CGRect(origin: .zero, size: screenSize))
            .integral
        guard !bbox.isNull, bbox.width >= 1, bbox.height >= 1 else { return nil }
        let w = Int((bbox.width * scale).rounded())
        let h = Int((bbox.height * scale).rounded())
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.interpolationQuality = .high
        if fillWhite {
            ctx.setFillColor(CGColor(gray: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        }
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -bbox.minX, y: -bbox.minY)
        ctx.addPath(clip)
        ctx.clip()
        ctx.draw(screenImage, in: CGRect(origin: .zero, size: screenSize))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        for s in strokes {
            ctx.addPath(s.path)
            ctx.setStrokeColor(s.color)
            ctx.setLineWidth(s.width)
            ctx.strokePath()
        }
        return ctx.makeImage()
    }
}

enum ClipboardWriter {
    /// PNG + TIFF 를 함께 올린다(앱마다 읽는 형식이 달라서). pointScale 은 Retina 배율.
    static func write(_ image: CGImage, pointScale: CGFloat, to pb: NSPasteboard = .general) {
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = NSSize(width: CGFloat(image.width) / pointScale, height: CGFloat(image.height) / pointScale)
        pb.clearContents()
        if let png = rep.representation(using: .png, properties: [:]) { pb.setData(png, forType: .png) }
        if let tiff = rep.tiffRepresentation { pb.setData(tiff, forType: .tiff) }
    }
}

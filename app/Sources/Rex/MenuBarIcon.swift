import AppKit

/// Menu bar glyph: a solid shield with the state knocked out of it. Drawn in
/// code as a template image so it matches the weight of other status items.
enum MenuBarIcon {
    enum State: CaseIterable { case idle, pending, auto, disconnected }

    static let size = NSSize(width: 18, height: 18)

    static func image(_ state: State) -> NSImage {
        cache[state] ?? {
            let img = NSImage(size: size, flipped: false) { _ in
                draw(state)
                return true
            }
            img.isTemplate = true
            cache[state] = img
            return img
        }()
    }

    private static var cache: [State: NSImage] = [:]

    private static func shield(inset d: CGFloat = 0) -> NSBezierPath {
        let l = 1.9 + d, r = 16.1 - d, top = 17.5 - d, shoulder = 15.0 - d, bottom = 0.6 + d * 1.3
        let p = NSBezierPath()
        p.move(to: NSPoint(x: 9, y: top))
        p.curve(to: NSPoint(x: r, y: shoulder), controlPoint1: NSPoint(x: 11.2, y: top - 1.3), controlPoint2: NSPoint(x: 13.8, y: shoulder + 0.3))
        p.line(to: NSPoint(x: r, y: 9.4))
        p.curve(to: NSPoint(x: 9, y: bottom), controlPoint1: NSPoint(x: r, y: 5.0), controlPoint2: NSPoint(x: 12.8, y: 2.2 + d))
        p.curve(to: NSPoint(x: l, y: 9.4), controlPoint1: NSPoint(x: 5.2, y: 2.2 + d), controlPoint2: NSPoint(x: l, y: 5.0))
        p.line(to: NSPoint(x: l, y: shoulder))
        p.curve(to: NSPoint(x: 9, y: top), controlPoint1: NSPoint(x: 4.2, y: shoulder + 0.3), controlPoint2: NSPoint(x: 6.8, y: top - 1.3))
        p.close()
        p.lineJoinStyle = .round
        return p
    }

    private static func stroke(_ points: [NSPoint], width: CGFloat) -> NSBezierPath {
        let p = NSBezierPath()
        p.move(to: points[0])
        points.dropFirst().forEach { p.line(to: $0) }
        p.lineWidth = width
        p.lineCapStyle = .round
        p.lineJoinStyle = .round
        return p
    }

    private static func draw(_ state: State) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        NSColor.black.set()

        if state == .disconnected {
            let outline = shield(inset: 0.8)
            outline.lineWidth = 1.6
            outline.stroke()
            stroke([NSPoint(x: 6.6, y: 11.6), NSPoint(x: 11.4, y: 6.8)], width: 1.7).stroke()
            stroke([NSPoint(x: 11.4, y: 11.6), NSPoint(x: 6.6, y: 6.8)], width: 1.7).stroke()
            return
        }

        shield().fill()
        ctx.setBlendMode(.destinationOut)
        switch state {
        case .idle:
            // ">_" shell prompt
            stroke([NSPoint(x: 5.3, y: 12.4), NSPoint(x: 8.3, y: 9.7), NSPoint(x: 5.3, y: 7.0)], width: 1.8).stroke()
            stroke([NSPoint(x: 9.6, y: 6.6), NSPoint(x: 12.7, y: 6.6)], width: 1.8).stroke()
        case .pending:
            stroke([NSPoint(x: 9, y: 13.4), NSPoint(x: 9, y: 8.6)], width: 2.2).stroke()
            NSBezierPath(ovalIn: NSRect(x: 7.75, y: 4.3, width: 2.5, height: 2.5)).fill()
        case .auto:
            let bolt = NSBezierPath()
            bolt.move(to: NSPoint(x: 10.4, y: 14.4))
            bolt.line(to: NSPoint(x: 5.6, y: 8.5))
            bolt.line(to: NSPoint(x: 8.5, y: 8.5))
            bolt.line(to: NSPoint(x: 7.6, y: 3.6))
            bolt.line(to: NSPoint(x: 12.4, y: 9.7))
            bolt.line(to: NSPoint(x: 9.5, y: 9.7))
            bolt.close()
            bolt.lineJoinStyle = .round
            bolt.lineWidth = 0.6
            bolt.fill()
            bolt.stroke()
        case .disconnected:
            break
        }
    }
}

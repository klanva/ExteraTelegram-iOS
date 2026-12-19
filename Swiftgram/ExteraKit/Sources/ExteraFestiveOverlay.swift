import Foundation
import UIKit
import SGSimpleSettings

/// Live non-interactive festive particle overlay (exteraGram 13.4.6 Snowflakes & Festive Event Type).
/// Mounts a single `CAEmitterLayer` over the active key window with zero touch interception.
@MainActor
public final class ExteraFestiveOverlayManager {
    public static let shared = ExteraFestiveOverlayManager()

    private weak var overlayView: UIView?
    private var currentStyleKey: String = ""

    private init() {}

    public func syncFromPreferences() {
        let prefs = ExteraConfigStore.shared.preferences
        let forceSnow = SGSimpleSettings.shared.nyStyle == SGSimpleSettings.NYStyle.snow.rawValue
        let effectiveEvent: Int
        if forceSnow {
            effectiveEvent = 1
        } else if prefs.festiveEventType == 0 {
            let month = Calendar.current.component(.month, from: Date())
            effectiveEvent = (month == 12 || month == 1) ? 1 : 4
        } else {
            effectiveEvent = prefs.festiveEventType
        }

        guard effectiveEvent != 4 else {
            removeOverlay()
            return
        }

        let symbol: String
        let tint: UIColor
        switch effectiveEvent {
        case 2:
            symbol = "♥"
            tint = UIColor.systemPink.withAlphaComponent(0.55)
        case 3:
            symbol = "✦"
            tint = UIColor.systemOrange.withAlphaComponent(0.55)
        default:
            symbol = "❄"
            tint = UIColor.white.withAlphaComponent(0.62)
        }

        let styleKey = "\(effectiveEvent)_\(symbol)"
        guard let window = activeKeyWindow() else { return }

        if let existing = overlayView, existing.superview === window, currentStyleKey == styleKey {
            existing.frame = window.bounds
            return
        }

        removeOverlay()

        let host = PassthroughFestiveView(frame: window.bounds)
        host.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.isUserInteractionEnabled = false
        host.backgroundColor = .clear

        let emitter = CAEmitterLayer()
        emitter.frame = host.bounds
        emitter.emitterPosition = CGPoint(x: host.bounds.midX, y: -16)
        emitter.emitterSize = CGSize(width: host.bounds.width * 1.2, height: 1)
        emitter.emitterShape = .line
        emitter.emitterMode = .surface

        let cell = CAEmitterCell()
        cell.contents = makeParticleCGImage(symbol: symbol, color: tint)
        cell.birthRate = (ProcessInfo.processInfo.isLowPowerModeEnabled || UIAccessibility.isReduceMotionEnabled) ? 2.5 : 7.0
        cell.lifetime = 16.0
        cell.lifetimeRange = 4.0
        cell.velocity = 34.0
        cell.velocityRange = 18.0
        cell.emissionLongitude = .pi
        cell.emissionRange = .pi / 8.0
        cell.spin = -0.3
        cell.spinRange = 0.8
        cell.scale = 0.45
        cell.scaleRange = 0.25
        cell.alphaSpeed = -0.04

        emitter.emitterCells = [cell]
        host.layer.addSublayer(emitter)
        window.addSubview(host)

        self.overlayView = host
        self.currentStyleKey = styleKey
    }

    public func removeOverlay() {
        overlayView?.removeFromSuperview()
        overlayView = nil
        currentStyleKey = ""
    }

    private func activeKeyWindow() -> UIWindow? {
        for scene in UIApplication.shared.connectedScenes {
            guard let ws = scene as? UIWindowScene else { continue }
            if let key = ws.windows.first(where: { $0.isKeyWindow }) {
                return key
            }
            if let first = ws.windows.first {
                return first
            }
        }
        return nil
    }

    private func makeParticleCGImage(symbol: String, color: UIColor) -> CGImage? {
        if symbol == "❄", let bundled = UIImage(named: "SGSnowflake")?.cgImage {
            return bundled
        }
        let size = CGSize(width: 28, height: 28)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { _ in
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 22),
                .foregroundColor: color
            ]
            let s = symbol as NSString
            let sz = s.size(withAttributes: attrs)
            s.draw(at: CGPoint(x: (size.width - sz.width) / 2, y: (size.height - sz.height) / 2), withAttributes: attrs)
        }
        return img.cgImage
    }
}

private final class PassthroughFestiveView: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        return nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let emitter = layer.sublayers?.first as? CAEmitterLayer {
            emitter.frame = bounds
            emitter.emitterPosition = CGPoint(x: bounds.midX, y: -16)
            emitter.emitterSize = CGSize(width: bounds.width * 1.2, height: 1)
        }
    }
}

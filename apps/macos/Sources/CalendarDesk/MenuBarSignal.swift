import Cocoa

// MARK: - The menu bar signal (REQ-REM-20 to 28)
// A capsule behind the menu bar item: a soft accent glow that breathes in the last minute (12 % to 32 %, 2 s cycle), then red with
// white text "Title · now" breathing between 78 % and 100 % (3 s cycle) for 60 s and steady after that. It is Core Animation on the
// status button's own layer (its background colour), so nothing redraws on a timer. With Reduce Motion: steady, no loop.

final class MenuBarSignal {
    private var applied: BarSignal = .none
    private var appliedUntil: Date?
    private static let key = "reminder-signal"

    /// Idempotent: called on every title refresh with the same state, it changes nothing.
    func apply(_ signal: BarSignal, breatheUntil: Date?, title: String?, spoken: String?, to button: NSStatusBarButton, usualTitle: String) {
        if signal == .none {
            if applied != .none, let layer = button.layer { clear(button, layer) }
            applied = .none; appliedUntil = nil
            return
        }
        guard let layer = prepare(button) else { return }
        // text: the signalled meeting replaces the usual title while the signal runs
        let red = signal != .glow
        if let t = title {
            if red {   // white on red; the picture follows
                button.attributedTitle = NSAttributedString(string: " " + t, attributes: [.font: NSFont.menuBarFont(ofSize: 0), .foregroundColor: NSColor.white])
                button.contentTintColor = .white
            } else { button.title = " " + t; button.contentTintColor = nil }
            button.imagePosition = .imageLeading
        }
        if let s = spoken { button.setAccessibilityLabel(s) }
        if applied == signal && appliedUntil == breatheUntil { return }   // the animation already runs
        applied = signal; appliedUntil = breatheUntil
        layer.removeAnimation(forKey: MenuBarSignal.key)
        layer.cornerRadius = max(8, button.bounds.height / 2)
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        button.effectiveAppearance.performAsCurrentDrawingAppearance {
            let accent = NSColor.controlAccentColor, redColor = NSColor.systemRed
            switch signal {
            case .glow:
                if reduce {   // steady capsule with a 1 pt accent outline
                    layer.backgroundColor = accent.withAlphaComponent(0.22).cgColor
                    layer.borderColor = accent.withAlphaComponent(0.7).cgColor; layer.borderWidth = 1
                } else {
                    layer.borderWidth = 0
                    layer.backgroundColor = accent.withAlphaComponent(0.12).cgColor
                    layer.add(MenuBarSignal.breath(from: accent.withAlphaComponent(0.12), to: accent.withAlphaComponent(0.32), half: 1.0, repeats: .infinity), forKey: MenuBarSignal.key)
                }
            case .nowBreathing, .nowSteady:
                layer.borderWidth = 0
                layer.backgroundColor = redColor.cgColor   // the model value is the steady state: where the animation ends
                if signal == .nowBreathing && !reduce {
                    let left = max(1, breatheUntil?.timeIntervalSince(now()) ?? 60)
                    layer.add(MenuBarSignal.breath(from: redColor.withAlphaComponent(0.78), to: redColor, half: 1.5, repeats: Float(left / 3)), forKey: MenuBarSignal.key)
                }
            case .none: break
            }
        }
    }

    /// Opacity 12 % → 32 % → 12 % as an animation of the background colour, ease in, ease out.
    static func breath(from: NSColor, to: NSColor, half: CFTimeInterval, repeats: Float) -> CABasicAnimation {
        let a = CABasicAnimation(keyPath: "backgroundColor")
        a.fromValue = from.cgColor; a.toValue = to.cgColor
        a.duration = half; a.autoreverses = true; a.repeatCount = repeats
        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return a
    }

    private func prepare(_ button: NSStatusBarButton) -> CALayer? {
        button.wantsLayer = true
        return button.layer
    }

    private func clear(_ button: NSStatusBarButton, _ layer: CALayer) {
        layer.removeAnimation(forKey: MenuBarSignal.key)
        layer.backgroundColor = nil; layer.borderWidth = 0
        button.contentTintColor = nil
        // the usual title is set by the caller (updateTitle), which also resets attributedTitle by assigning `title`
    }
}

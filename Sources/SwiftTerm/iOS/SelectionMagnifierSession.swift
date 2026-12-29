#if os(iOS) || os(visionOS)
import UIKit

/// The loupe behind two closures: gesture tests record the geometry it
/// is given without a loupe on screen.
@MainActor
struct SelectionMagnifierSession {
    /// The touch and the caret, in the host's coordinates.
    let move: (CGPoint, CGRect) -> Void
    let invalidate: () -> Void

    /// A loupe in `host` that magnifies `source` around the caret.
    static func begin(in host: UIView, magnifying source: UIView) -> Self {
        let loupe = SelectionLoupeView(source: source)
        host.addSubview(loupe)
        return Self(move: { loupe.move(touch: $0, caret: $1) }, invalidate: { loupe.removeFromSuperview() })
    }
}
#endif

#if os(iOS) || os(visionOS)
import UIKit

/// The selection loupe, drawn here rather than by `UITextLoupeSession`.
///
/// The system loupe magnifies what lies under its own body, and its body
/// stays inside the screen: nothing closer than some 25 pt to a screen
/// edge can ever appear in it, the first and last three or four columns
/// of a terminal that runs edge to edge. This one magnifies around the
/// caret. Its body stops at the host's edge and what it shows goes on
/// following the caret.
@MainActor
final class SelectionLoupeView: UIView {
    static let size = CGSize(width: 148, height: 54)
    static let magnification: CGFloat = 1.6
    /// Between the loupe and the caret's row, or the finger if that is
    /// higher: the hand must not cover it.
    static let gap: CGFloat = 26
    static let margin: CGFloat = 6
    /// How much past the source's edge the loupe shows, in the source's points.
    static let edge: CGFloat = 8

    private weak var source: UIView?
    /// The point of the source at the loupe's middle.
    private var focus = CGPoint.zero
    private let lens = Lens()

    init(source: UIView) {
        self.source = source
        super.init(frame: CGRect(origin: .zero, size: Self.size))
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.28
        layer.shadowRadius = 10
        layer.shadowOffset = CGSize(width: 0, height: 4)
        lens.frame = bounds
        lens.owner = self
        lens.isOpaque = true
        lens.layer.cornerRadius = Self.size.height / 2
        lens.layer.cornerCurve = .continuous
        lens.layer.masksToBounds = true
        // A rim that shows on a terminal of any colour: the loupe is the
        // terminal's own ground over the terminal.
        lens.layer.borderWidth = 1
        lens.layer.borderColor = UIColor.systemGray.withAlphaComponent(0.7).cgColor
        addSubview(lens)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Where the loupe's frame goes in a host of `bounds` (already inset
    /// to where it may be) for a caret and a touch in the host's
    /// coordinates: centred over the caret, above the caret's row and the
    /// finger, under them when there is no room above.
    static func frame(caret: CGRect, touch: CGPoint, in bounds: CGRect) -> CGRect {
        let x = min(max(caret.midX - size.width / 2, bounds.minX + margin), bounds.maxX - margin - size.width)
        var y = min(caret.minY, touch.y) - gap - size.height
        if y < bounds.minY + margin { y = max(caret.maxY, touch.y) + gap }
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    /// The source's x at the loupe's middle for a caret at `caret`: the
    /// caret, until the loupe would show what lies past the source's edge.
    /// There it shows the source up to its edge, a little past it so the
    /// last column clears the loupe's round end, and the caret moves off
    /// the middle towards that end.
    static func focusX(caret: CGFloat, in source: CGRect) -> CGFloat {
        let reach = size.width / (2 * magnification) - edge
        guard source.width > 2 * reach else { return source.midX }
        return min(max(caret, source.minX + reach), source.maxX - reach)
    }

    func move(touch: CGPoint, caret: CGRect) {
        guard let host = superview, let source else { return }
        frame = Self.frame(caret: caret, touch: touch, in: host.bounds.inset(by: host.safeAreaInsets))
        let point = host.convert(CGPoint(x: caret.midX, y: caret.midY), to: source)
        focus = CGPoint(x: Self.focusX(caret: point.x, in: source.bounds), y: point.y)
        lens.setNeedsDisplay()
    }

    /// The source drawn again, larger, with `focus` at the middle. Drawn
    /// from the source's layer and not from the screen: the loupe then
    /// never shows itself, and shows the selection as the source has it
    /// now, before the screen does.
    fileprivate func drawLens(in context: CGContext, bounds: CGRect) {
        guard let source else { return }
        context.setFillColor((source.backgroundColor ?? source.layer.backgroundColor.map(UIColor.init(cgColor:)) ?? .black).cgColor)
        context.fill(bounds)
        context.translateBy(x: bounds.midX, y: bounds.midY)
        context.scaleBy(x: Self.magnification, y: Self.magnification)
        context.translateBy(x: -focus.x, y: -focus.y)
        // A scroll view's layer draws from its bounds' origin.
        context.translateBy(x: source.bounds.minX, y: source.bounds.minY)
        // What the source has to draw it draws now: its layer is read as
        // it is, and the selection has just changed.
        source.layer.displayIfNeeded()
        source.layer.render(in: context)
    }

    private final class Lens: UIView {
        weak var owner: SelectionLoupeView?

        override func draw(_ rect: CGRect) {
            guard let context = UIGraphicsGetCurrentContext() else { return }
            owner?.drawLens(in: context, bounds: bounds)
        }
    }
}
#endif

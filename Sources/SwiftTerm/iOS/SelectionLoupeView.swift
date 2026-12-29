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
    private let lens = UIView()
    private var picture: UIView?
    private var frames: CADisplayLink?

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
        lens.backgroundColor = source.backgroundColor ?? source.layer.backgroundColor.map(UIColor.init(cgColor:)) ?? .black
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

    /// While it is on show the loupe takes a new picture every frame: the
    /// picture is of what the source has on screen, which a change of the
    /// selection reaches one frame after the loupe was moved for it, and
    /// which a running program changes with no move at all.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        frames?.invalidate()
        frames = nil
        guard window != nil else { return }
        let link = CADisplayLink(target: FrameTarget(self), selector: #selector(FrameTarget.frame))
        link.add(to: .main, forMode: .common)
        frames = link
    }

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
        refresh()
    }

    /// The part of the source the loupe shows, in the source's coordinates,
    /// and where its picture goes in the loupe: `focus` at the loupe's
    /// middle, cut to what the source has in view.
    static func picture(focus: CGPoint, in visible: CGRect) -> (source: CGRect, lens: CGRect)? {
        let shown = CGSize(width: size.width / magnification, height: size.height / magnification)
        let wanted = CGRect(x: focus.x - shown.width / 2, y: focus.y - shown.height / 2, width: shown.width, height: shown.height)
        let part = wanted.intersection(visible)
        guard !part.isNull, part.width >= 1, part.height >= 1 else { return nil }
        return (part, CGRect(x: (part.minX - wanted.minX) * magnification, y: (part.minY - wanted.minY) * magnification,
                             width: part.width * magnification, height: part.height * magnification))
    }

    /// A picture of the source as it is on screen, not the source drawn
    /// again: drawing a terminal again costs a screen of text for every
    /// move of the finger and goes through the caches its own drawing
    /// keeps. The loupe is not in the source's tree, so it is not in the
    /// picture.
    fileprivate func refresh() {
        guard let source, let parts = Self.picture(focus: focus, in: source.bounds),
              let next = source.resizableSnapshotView(from: parts.source, afterScreenUpdates: false, withCapInsets: .zero) else { return }
        next.frame = parts.lens
        lens.addSubview(next)
        picture?.removeFromSuperview()
        picture = next
    }

    /// A display link keeps its target: the loupe is held weakly so that
    /// removing it is enough to end it.
    private final class FrameTarget {
        weak var loupe: SelectionLoupeView?
        init(_ loupe: SelectionLoupeView) { self.loupe = loupe }
        @MainActor @objc func frame() { loupe?.refresh() }
    }
}
#endif

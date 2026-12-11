#if os(iOS)
import UIKit
import XCTest
@testable import SwiftTerm

/// `updateScroller` follows output to the bottom; it must not write an
/// offset the scroll view would refuse, nor one under the user's finger.
@MainActor
final class IOSScrollerOffsetTests: XCTestCase {
    private final class View: TerminalView {
        var inDrag = false
        override var isDragging: Bool { inDrag }
    }

    private func makeView() -> View {
        // 603 pt, as a phone's terminal area is: not a whole number of rows.
        let view = View(frame: CGRect(x: 0, y: 0, width: 390, height: 603))
        view.feed(text: (0..<120).map { "row \($0)" }.joined(separator: "\r\n"))
        view.updateScroller()
        return view
    }

    private func bottom(_ view: TerminalView) -> CGFloat { max(0, view.contentSize.height - view.bounds.height) }

    func testFollowingStaysWithinTheScrollableRange() {
        let view = makeView()
        XCTAssertGreaterThan(bottom(view).truncatingRemainder(dividingBy: view.cellDimension.height), 0.5,
                             "the fixture needs a part-row viewport")
        XCTAssertEqual(view.contentOffset.y, bottom(view), accuracy: 0.01)
        view.feed(text: "\r\nanother row")
        view.updateScroller()
        XCTAssertEqual(view.contentOffset.y, bottom(view), accuracy: 0.01)
    }

    func testAnUpdateLeavesTheOffsetUnderADragAlone() {
        let view = makeView()
        let dragged = bottom(view) - 10
        view.inDrag = true
        view.contentOffset.y = dragged
        view.feed(text: "\rstatus line redrawn")
        view.updateScroller()
        XCTAssertEqual(view.contentOffset.y, dragged, accuracy: 0.01)
        view.feed(text: "\r\nmore output")
        view.updateScroller()
        XCTAssertEqual(view.contentOffset.y, dragged, accuracy: 0.01, "new rows grow the content, not move the finger's place")
        // Once the scroll is over the view follows again.
        view.inDrag = false
        view.updateScroller()
        XCTAssertEqual(view.contentOffset.y, bottom(view), accuracy: 0.01)
    }
}
#endif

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

    /// The furthest offset is the bottom. With a part row to spare it falls
    /// inside the row before the last screen's first; read as that row, the
    /// cursor's own row counted as off screen and the caret was taken away.
    func testTheFurthestOffsetIsTheLastScreenAndKeepsItsCaret() {
        let view = makeView()
        let buffer = view.getTerminal().displayBuffer
        let lastScreen = buffer.lines.count - buffer.rows
        XCTAssertEqual(buffer.y, buffer.rows - 1, "the fixture leaves the cursor on the last row")
        // A scroll that ends at the bottom, as a finger's does.
        view.contentOffset.y = bottom(view) - 40
        view.contentOffset.y = bottom(view)
        XCTAssertEqual(view.getTerminal().displayBuffer.yDisp, lastScreen)
        view.updateCursorPosition()
        XCTAssertTrue(view.caretView?.superview === view, "the caret is shown on the last row")
        // One row short of the bottom is not the bottom.
        view.contentOffset.y = bottom(view) - view.cellDimension.height
        XCTAssertLessThan(view.getTerminal().displayBuffer.yDisp, lastScreen)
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

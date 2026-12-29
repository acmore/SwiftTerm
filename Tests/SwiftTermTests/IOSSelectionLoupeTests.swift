#if os(iOS)
import UIKit
import XCTest
@testable import SwiftTerm

@MainActor
final class IOSSelectionLoupeTests: XCTestCase {
    private let host = CGRect(x: 0, y: 0, width: 390, height: 800)

    func testTheLoupeIsCentredOverTheCaretAndStopsAtTheHostEdges() {
        let size = SelectionLoupeView.size, margin = SelectionLoupeView.margin
        func frame(_ x: CGFloat, _ y: CGFloat = 400) -> CGRect {
            SelectionLoupeView.frame(caret: CGRect(x: x, y: y, width: 1, height: 14), touch: CGPoint(x: x + 10, y: y + 30), in: host)
        }
        XCTAssertEqual(frame(200).midX, 200.5, accuracy: 0.01)
        XCTAssertEqual(frame(200).maxY, 400 - SelectionLoupeView.gap, "above the caret's row")
        XCTAssertEqual(frame(0).minX, margin, "the body stops at the left edge")
        XCTAssertEqual(frame(389).maxX, host.maxX - margin, "and at the right edge")
        XCTAssertEqual(frame(200, 20).minY, 50 + SelectionLoupeView.gap, "no room above: under the finger")
        XCTAssertEqual(frame(200).size, size)
    }

    func testTheLoupeShowsUpToTheSourceEdgeAndNotWhatLiesPastIt() {
        let source = CGRect(x: 0, y: 0, width: 390, height: 600)
        let reach = SelectionLoupeView.size.width / (2 * SelectionLoupeView.magnification) - SelectionLoupeView.edge
        XCTAssertEqual(SelectionLoupeView.focusX(caret: 200, in: source), 200, "in the middle the caret is the middle")
        XCTAssertEqual(SelectionLoupeView.focusX(caret: 0, in: source), reach, "column 0 is in the loupe, near its left end")
        XCTAssertEqual(SelectionLoupeView.focusX(caret: 390, in: source), 390 - reach)
        XCTAssertLessThan(0, reach)
    }

    func testThePictureIsCutToWhatTheSourceHasInViewAndKeepsTheFocusInTheMiddle() throws {
        let size = SelectionLoupeView.size, m = SelectionLoupeView.magnification
        // A scrolled terminal: its bounds start at the content offset.
        let visible = CGRect(x: 0, y: 5000, width: 390, height: 600)
        let middle = try XCTUnwrap(SelectionLoupeView.picture(focus: CGPoint(x: 200, y: 5300), in: visible))
        XCTAssertEqual(middle.lens, CGRect(origin: .zero, size: size), "all of the loupe")
        XCTAssertEqual(middle.source.midX, 200, accuracy: 0.01)
        XCTAssertEqual(middle.source.midY, 5300, accuracy: 0.01)
        XCTAssertEqual(middle.source.width, size.width / m, accuracy: 0.01)
        // The first row: what lies above the view is not in the picture, and
        // the rows that are stay where the focus puts them.
        let top = try XCTUnwrap(SelectionLoupeView.picture(focus: CGPoint(x: 200, y: 5004), in: visible))
        XCTAssertEqual(top.source.minY, 5000)
        XCTAssertEqual(top.lens.maxY, size.height, accuracy: 0.01)
        XCTAssertEqual(top.lens.minY, size.height / 2 - 4 * m, accuracy: 0.01)
        XCTAssertNil(SelectionLoupeView.picture(focus: CGPoint(x: 200, y: 100), in: visible), "nothing in view")
    }

    /// The loupe is in the host for as long as a handle is dragged, on screen at both edges.
    func testTheLoupeStaysOnScreenAtBothEdgesAndGoesWithTheDrag() throws {
        let window = UIWindow(frame: host)
        let root = UIViewController()
        window.rootViewController = root
        window.isHidden = false
        defer { window.isHidden = true }
        root.view.frame = window.bounds
        let view = TerminalView(frame: CGRect(x: 0, y: 80, width: 390, height: 600))
        root.view.addSubview(view)
        view.showsSelectionMagnifier = true
        view.showsSelectionEditMenu = false
        let cols = view.getTerminal().cols
        view.feed(text: (0..<30).map { _ in String(repeating: "x", count: cols) }.joined(separator: "\r\n"))
        view.contentOffset = .zero
        for (name, col) in [("left", 0), ("middle", cols / 2), ("right", cols)] {
            view.selection.setSelection(start: Position(col: col == 0 ? 0 : 4, row: 12), end: Position(col: col == 0 ? 8 : col, row: 12))
            let pan = DragPan()
            pan.origin = CGPoint(x: CGFloat(col) * view.cellDimension.width, y: 12.5 * view.cellDimension.height)
            pan.point = pan.origin
            view.panSelectionHandler(pan)
            let loupe = try XCTUnwrap(root.view.subviews.compactMap { $0 as? SelectionLoupeView }.first, name)
            XCTAssertTrue(root.view.bounds.contains(loupe.frame), "\(name): the body is on screen")
            pan.phase = .ended
            view.panSelectionHandler(pan)
            XCTAssertTrue(root.view.subviews.allSatisfy { !($0 is SelectionLoupeView) }, "\(name): gone with the drag")
        }
    }

    private final class DragPan: SelectionPanGestureRecognizer {
        var point = CGPoint.zero
        var origin = CGPoint.zero
        var phase: UIGestureRecognizer.State = .began
        override var touchDownLocation: CGPoint? { get { origin } set {} }
        override var state: UIGestureRecognizer.State { get { phase } set { phase = newValue } }
        override func location(in view: UIView?) -> CGPoint { point }
    }
}
#endif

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

    /// The reason for the loupe (#191): the first and the last columns are
    /// in it. Each frame is also written to SWIFTTERM_LOUPE_SHOTS for a look.
    func testTheLoupeShowsTheColumnsAtBothScreenEdges() throws {
        let window = UIWindow(frame: host)
        let root = UIViewController()
        window.rootViewController = root
        window.isHidden = false
        defer { window.isHidden = true }
        root.view.frame = window.bounds
        root.view.backgroundColor = .black
        let view = TerminalView(frame: CGRect(x: 0, y: 80, width: 390, height: 600))
        root.view.addSubview(view)
        view.showsSelectionMagnifier = true
        view.showsSelectionEditMenu = false
        let cols = view.getTerminal().cols
        let line = String((0..<cols).map { Character(UnicodeScalar(UInt8(65 + $0 % 26))) })
        view.feed(text: (0..<30).map { _ in line }.joined(separator: "\r\n"))
        view.contentOffset = .zero
        // The window's first drawing leaves out views added after it began.
        _ = UIGraphicsImageRenderer(bounds: window.bounds).image { window.layer.render(in: $0.cgContext) }
        for (name, col) in [("left", 0), ("middle", cols / 2), ("right", cols)] {
            view.selection.setSelection(start: Position(col: col == 0 ? 0 : 4, row: 12), end: Position(col: col == 0 ? 8 : col, row: 12))
            let pan = DragPan()
            let x = CGFloat(col) * view.cellDimension.width
            pan.origin = CGPoint(x: x, y: 12.5 * view.cellDimension.height)
            pan.point = pan.origin
            view.panSelectionHandler(pan)
            let loupe = try XCTUnwrap(root.view.subviews.compactMap { $0 as? SelectionLoupeView }.first, name)
            XCTAssertTrue(root.view.bounds.contains(loupe.frame), "\(name): the body is on screen")
            // The test's window is not on a screen: its layers are drawn, not the screen read.
            window.layoutIfNeeded()
            loupe.subviews.forEach { $0.layer.displayIfNeeded() }
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { window.layer.render(in: $0.cgContext) }
            if let folder = ProcessInfo.processInfo.environment["SWIFTTERM_LOUPE_SHOTS"] {
                try image.pngData()?.write(to: URL(fileURLWithPath: folder).appendingPathComponent("loupe-\(name).png"))
            }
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

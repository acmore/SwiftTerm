//
//  LinkLookupTests.swift
//
//
//  Created by Codex on 1/31/26.
//

import Foundation
import Testing

@testable import SwiftTerm

final class LinkLookupTests: TerminalDelegate {
    func send(source: Terminal, data: ArraySlice<UInt8>) {
    }

    private func write(_ text: String, terminal: Terminal, row: Int, col: Int = 0) {
        guard row >= 0 && row < terminal.displayBuffer.lines.count else {
            return
        }
        let line = terminal.displayBuffer.lines[row]
        var x = col
        for ch in text {
            guard x < terminal.cols else { break }
            line[x] = terminal.makeCharData(attribute: CharData.defaultAttr, char: ch)
            x += 1
        }
    }

    @Test func testExplicitLinkLookup() {
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 10, rows: 1))
        terminal.feed(text: "abc")

        let payload = "id;https://example.com"
        let atom = TinyAtom.lookup(value: payload)!
        let line = terminal.displayBuffer.lines[0]
        var cd = line[1]
        cd.setPayload(atom: atom)
        line[1] = cd

        let link = terminal.link(at: .buffer(Position(col: 1, row: 0)), mode: .explicitOnly)
        #expect(link == "https://example.com")
    }

    /// The atom table is shared by every terminal in the process. Terminals
    /// fed on different threads used to race on it and crash (Swift
    /// Testing runs suites in parallel). Each terminal must still read back
    /// its own links while others create theirs.
    @Test func testTerminalsOnDifferentThreadsShareTheLinkTableSafely() {
        let failures = NSLock()
        nonisolated(unsafe) var mismatches: [String] = []
        DispatchQueue.concurrentPerform(iterations: 8) { worker in
            let delegate = LinkLookupTests()
            let terminal = Terminal(delegate: delegate, options: TerminalOptions(cols: 40, rows: 4, scrollback: 0))
            for round in 0..<300 {
                let url = "https://example.com/\(worker)/\(round)"
                terminal.feed(text: "\u{1b}[H\u{1b}]8;;\(url)\u{07}link\u{1b}]8;;\u{07}\r\n")
                let link = terminal.link(at: .buffer(Position(col: 1, row: 0)), mode: .explicitOnly)
                if link != url {
                    failures.lock()
                    mismatches.append("\(worker)/\(round): \(link ?? "nil")")
                    failures.unlock()
                }
            }
        }
        #expect(mismatches.isEmpty, "\(mismatches.prefix(5))")
    }

    /// Programs re-emit their links on every repaint. A repaint of the
    /// same link takes no new slot, so repainting more often than the atom
    /// table has slots leaves new links working.
    @Test func testRepaintingALinkReusesItsAtom() {
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 40, rows: 2, scrollback: 0))
        let repaint = "\u{1b}[H\u{1b}]8;id=pr;https://example.com/repaint\u{1b}\\PR #1\u{1b}]8;;\u{1b}\\"
        terminal.feed(text: repaint)
        let first = terminal.displayBuffer.lines[0][0].payload.code
        terminal.feed(text: String(repeating: repaint, count: Int(UInt16.max) + 10))
        #expect(terminal.displayBuffer.lines[0][0].payload.code == first)

        terminal.feed(text: "\u{1b}[2;1H\u{1b}]8;;https://example.com/after\u{07}next\u{1b}]8;;\u{07}")
        #expect(explicit(terminal, col: 0, row: 0) == "https://example.com/repaint")
        #expect(explicit(terminal, col: 0, row: 1) == "https://example.com/after")
    }

    /// Swift considers each pair equal, but the host can serve different
    /// resources at the two paths. The atom table is shared across terminals.
    @Test(arguments: [("caf\u{00E9}", "cafe\u{0301}"), ("\u{212A}", "K")])
    func testCanonicallyEquivalentLinksKeepTheirUTF8(first: String, second: String) throws {
        for path in [first, second] {
            let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 20, rows: 2))
            let url = "https://example.com/\(path)"
            terminal.feed(text: "\u{1b}]8;;\(url)\u{07}link\u{1b}]8;;\u{07}")
            let link = try #require(explicit(terminal, col: 0, row: 0))
            #expect(link.utf8.elementsEqual(url.utf8))
        }
    }

    private func explicit(_ terminal: Terminal, col: Int, row: Int) -> String? {
        terminal.link(at: .screen(Position(col: col, row: row)), mode: .explicitOnly)
    }

    /// A full-screen program prints a link, moves the cursor to draw rows
    /// further down, and closes the link only when it next prints a cell
    /// without one. The rows it passed over are not that link.
    @Test func testCursorMovesWhileALinkIsOpenLinkOnlyThePrintedCells() {
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 20, rows: 8))
        terminal.feed(text: "\u{1b}[2;1Hplain row\u{1b}[5;1Hfooter row")
        terminal.feed(text: "\u{1b}[1;3H\u{1b}]8;;https://example.com\u{07}link")
        terminal.feed(text: "\u{1b}[7;1H\u{1b}]8;;\u{07}status")

        #expect(explicit(terminal, col: 2, row: 0) == "https://example.com")
        #expect(explicit(terminal, col: 5, row: 0) == "https://example.com")
        #expect(explicit(terminal, col: 1, row: 0) == nil)
        #expect(explicit(terminal, col: 6, row: 0) == nil)
        for row in 1...6 {
            for col in [0, 3, 19] {
                #expect(explicit(terminal, col: col, row: row) == nil, "row \(row) col \(col)")
            }
        }
    }

    /// The link is a pen attribute: what is printed after a cursor move,
    /// with the link still open, belongs to it too.
    @Test func testCellsPrintedAfterAMoveUnderAnOpenLinkAreTheLink() {
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 20, rows: 4))
        terminal.feed(text: "\u{1b}]8;;https://example.com\u{07}one\u{1b}[3;5Htwo\u{1b}]8;;\u{07} x")

        #expect(explicit(terminal, col: 0, row: 0) == "https://example.com")
        #expect(explicit(terminal, col: 4, row: 2) == "https://example.com")
        #expect(explicit(terminal, col: 6, row: 2) == "https://example.com")
        #expect(explicit(terminal, col: 8, row: 2) == nil)
        #expect(explicit(terminal, col: 0, row: 1) == nil)
        #expect(explicit(terminal, col: 0, row: 2) == nil)
    }

    @Test func testALinkThatWrapsCoversBothRowsAndWideCells() {
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 6, rows: 3))
        terminal.feed(text: "ab\u{1b}]8;;https://example.com\u{07}cd中文ef\u{1b}]8;;\u{07}gh")

        #expect(explicit(terminal, col: 1, row: 0) == nil)
        #expect(explicit(terminal, col: 2, row: 0) == "https://example.com")
        #expect(explicit(terminal, col: 4, row: 0) == "https://example.com")
        #expect(explicit(terminal, col: 5, row: 0) == "https://example.com", "the second half of a wide cell")
        #expect(explicit(terminal, col: 0, row: 1) == "https://example.com")
        #expect(explicit(terminal, col: 3, row: 1) == "https://example.com")
        #expect(explicit(terminal, col: 4, row: 1) == nil)
    }

    @Test func testPrintingOverALinkWithoutOneRemovesIt() {
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 20, rows: 2))
        terminal.feed(text: "\u{1b}]8;;https://example.com\u{07}link\u{1b}]8;;\u{07}")
        terminal.feed(text: "\u{1b}[1;1Hxy")

        #expect(explicit(terminal, col: 0, row: 0) == nil)
        #expect(explicit(terminal, col: 1, row: 0) == nil)
        #expect(explicit(terminal, col: 2, row: 0) == "https://example.com")
    }

    @Test func testANewLinkReplacesTheOpenOneWithoutAClose() {
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 20, rows: 2))
        terminal.feed(text: "\u{1b}]8;;https://a.example\u{07}aa\u{1b}]8;;https://b.example\u{07}bb\u{1b}]8;;\u{07}")

        #expect(explicit(terminal, col: 1, row: 0) == "https://a.example")
        #expect(explicit(terminal, col: 2, row: 0) == "https://b.example")
    }

    @Test func testImplicitUrlLookup() {
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 40, rows: 1))
        terminal.feed(text: "https://example.com tail")

        let link = terminal.link(at: .buffer(Position(col: 5, row: 0)), mode: .explicitAndImplicit)
        #expect(link == "https://example.com")
    }

    @Test func testImplicitFilePathLookup() {
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 30, rows: 1))
        terminal.feed(text: "/tmp/example.txt")

        let link = terminal.link(at: .buffer(Position(col: 2, row: 0)), mode: .explicitAndImplicit)
        #expect(link == "/tmp/example.txt")
    }

    @Test func testImplicitUrlLookupAcrossWrappedLines() {
        let url = "https://example.com/path"
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 8, rows: 4))
        terminal.feed(text: url)

        let topRowLink = terminal.link(at: .buffer(Position(col: 2, row: 0)), mode: .explicitAndImplicit)
        #expect(topRowLink == url)

        let wrappedRowLink = terminal.link(at: .buffer(Position(col: 1, row: 1)), mode: .explicitAndImplicit)
        #expect(wrappedRowLink == url)
    }

    @Test func testImplicitMatchReportsPerRowRangesAcrossWrap() {
        let url = "https://example.com/path"
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 8, rows: 4))
        terminal.feed(text: url)

        guard let match = terminal.linkMatch(at: .buffer(Position(col: 1, row: 1)), mode: .explicitAndImplicit) else {
            Issue.record("Expected implicit link match on wrapped row")
            return
        }
        #expect(match.text == url)
        #expect(match.rowRanges.count >= 2)
        #expect(match.rowRanges.contains { $0.row == 0 })
        #expect(match.rowRanges.contains { $0.row == 1 })
        #expect(match.rowRanges.first(where: { $0.row == 1 })?.range.contains(1) == true)
    }

    @Test func testImplicitUrlLookupAcrossWrappedContinuationWithIndentation() {
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 20, rows: 3))
        write("https://example.", terminal: terminal, row: 0)
        write("    com/path", terminal: terminal, row: 1)
        terminal.displayBuffer.lines[1].isWrapped = true

        let wrappedRowLink = terminal.link(at: .buffer(Position(col: 6, row: 1)), mode: .explicitAndImplicit)
        #expect(wrappedRowLink == "https://example.com/path")
    }

    @Test func testImplicitUrlLookupAcrossEditorSoftWrapWithoutWrappedFlag() {
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 92, rows: 4))
        let firstSegment = "https://example.com/this/is/a/long/url/segment/that/reaches/the/visual/wrap/"
        write(firstSegment, terminal: terminal, row: 0)
        write("    and/keeps/going", terminal: terminal, row: 1)

        let firstRowLink = terminal.link(at: .buffer(Position(col: 20, row: 0)), mode: .explicitAndImplicit)
        #expect(firstRowLink == firstSegment + "and/keeps/going")

        let wrappedRowLink = terminal.link(at: .buffer(Position(col: 8, row: 1)), mode: .explicitAndImplicit)
        #expect(wrappedRowLink == firstSegment + "and/keeps/going")
    }

    @Test func testImplicitUrlLookupDoesNotJoinUnrelatedRows() {
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 92, rows: 3))
        write("https://example.com", terminal: terminal, row: 0)
        write("nextline", terminal: terminal, row: 1)

        let urlRowLink = terminal.link(at: .buffer(Position(col: 10, row: 0)), mode: .explicitAndImplicit)
        #expect(urlRowLink == "https://example.com")

        let nextRowLink = terminal.link(at: .buffer(Position(col: 2, row: 1)), mode: .explicitAndImplicit)
        #expect(nextRowLink == nil)
    }

    @Test func testImplicitBareDomainDoesNotMatch() {
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 30, rows: 1))
        terminal.feed(text: "example.com")

        let link = terminal.link(at: .buffer(Position(col: 3, row: 0)), mode: .explicitAndImplicit)
        #expect(link == nil)
    }

    @Test func testWhitespaceReturnsNil() {
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 10, rows: 1))
        terminal.feed(text: "a b")

        let link = terminal.link(at: .buffer(Position(col: 1, row: 0)), mode: .explicitAndImplicit)
        #expect(link == nil)
    }

    @Test func testScreenCoordinates() {
        let terminal = Terminal(delegate: self, options: TerminalOptions(cols: 32, rows: 2))
        terminal.feed(text: "https://www.example.com")

        let link = terminal.link(at: .screen(Position(col: 10, row: 0)), mode: .explicitAndImplicit)
        #expect(link == "https://www.example.com")
    }
}

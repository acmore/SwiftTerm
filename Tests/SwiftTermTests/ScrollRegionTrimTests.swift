import Testing
@testable import SwiftTerm

/// A line scrolled off the top of a region that ends above the last row
/// (a status line, a split pane's margin) goes into the history through
/// `splice`. With the history full that drops the oldest row, and the
/// views move a selection by `trimmedCount`: it has to count that row.
struct ScrollRegionTrimTests {
    private func full() -> Terminal {
        let (terminal, _) = TerminalTestHarness.makeTerminal(cols: 8, rows: 4, scrollback: 1)
        terminal.feed(text: "one\r\ntwo\r\nthree\r\nfour\r\nstatus")
        #expect(terminal.buffer.lines.isFull)
        return terminal
    }

    @Test func scrollUpUnderAFixedStatusLineCountsTheDroppedRow() {
        let terminal = full()
        let before = terminal.buffer.lines.trimmedCount
        let top = terminal.buffer.linesTop
        terminal.feed(text: "\u{1b}[1;3r\u{1b}[S")
        #expect(terminal.buffer.linesTop == top + 1)
        #expect(TerminalTestHarness.visibleLinesText(buffer: terminal.buffer) == ["three", "four", "", "status"])
        #expect(terminal.buffer.lines.trimmedCount - before == 1)
    }

    @Test func aLinefeedAtTheRegionsBottomCountsTheDroppedRowToo() {
        let terminal = full()
        let before = terminal.buffer.lines.trimmedCount
        terminal.feed(text: "\u{1b}[1;3r\u{1b}[3;1H\n")
        #expect(TerminalTestHarness.visibleLinesText(buffer: terminal.buffer) == ["three", "four", "", "status"])
        #expect(terminal.buffer.lines.trimmedCount - before == 1)
    }

    @Test func aFullScreenScrollStillCountsEachRowOnce() {
        let (terminal, _) = TerminalTestHarness.makeTerminal(cols: 8, rows: 3, scrollback: 1)
        terminal.feed(text: "a\r\nb\r\nc\r\nd")
        #expect(terminal.buffer.lines.isFull)
        let before = terminal.buffer.lines.trimmedCount
        terminal.feed(text: "\r\ne\r\nf")
        #expect(terminal.buffer.lines.trimmedCount - before == 2)
        terminal.feed(text: "\u{1b}[2S")
        #expect(terminal.buffer.lines.trimmedCount - before == 4)
    }

    @Test func aHistoryWithRoomDropsNothing() {
        let (terminal, _) = TerminalTestHarness.makeTerminal(cols: 8, rows: 4, scrollback: 50)
        terminal.feed(text: "one\r\ntwo\r\nthree\r\nfour")
        let before = terminal.buffer.lines.trimmedCount
        terminal.feed(text: "\u{1b}[1;3r\u{1b}[S")
        #expect(terminal.buffer.lines.trimmedCount == before)
    }
}

import Testing
@testable import SwiftTerm

struct SparseResizeTests {
    @Test func resizingAnAlmostEmptyTerminalLeavesHistorySlotsEmpty() {
        let (terminal, _) = TerminalTestHarness.makeTerminal(cols: 58, rows: 43, scrollback: 5_000)
        terminal.feed(text: "prompt")
        for (cols, rows) in [(58, 29), (59, 29), (58, 43)] {
            terminal.resize(cols: cols, rows: rows)
            let allocated = terminal.buffer.lines.getArray().compactMap { $0 }
            #expect(allocated.count <= 43)
            #expect(allocated.allSatisfy { $0.count == cols })
            TerminalTestHarness.assertLineText(terminal.buffer, row: 0, equals: "prompt")
        }
    }

    @Test func wideningAlsoCoversRowsOutsideTheLogicalCount() {
        let (terminal, _) = TerminalTestHarness.makeTerminal(cols: 10, rows: 8, scrollback: 100)
        let ring = terminal.buffer.lines
        // Shrinking the viewport pops blank rows but their slots can be reused.
        let popped = ring[7]
        terminal.resize(cols: 10, rows: 4)
        #expect(ring.count == 4)
        // A read past the end creates a line without increasing the count.
        let spare = ring[12]
        #expect(ring.count == 4)
        terminal.resize(cols: 20, rows: 4)
        #expect(popped.count == 20)
        #expect(spare.count == 20)
        #expect(ring[13].count == 20)
    }

    @Test func wideningAfterReflowKeepsEveryScreenRowWritable() {
        let (terminal, _) = TerminalTestHarness.makeTerminal(cols: 80, rows: 24, scrollback: 500)
        terminal.resize(cols: 3, rows: 43)
        terminal.feed(text: String(repeating: "a", count: 127))
        terminal.resize(cols: 4, rows: 43)
        let allocated = terminal.buffer.lines.getArray().compactMap { $0 }
        let narrow = allocated.filter { $0.count < terminal.cols }
        #expect(narrow.isEmpty)
        guard narrow.isEmpty else { return }
        for row in 1...terminal.rows {
            terminal.feed(text: "\u{1b}[\(row);1Hwxyz")
        }
        TerminalTestHarness.assertLineText(terminal.buffer, row: 42, equals: "wxyz")
    }

    @Test func resizingWithWrappedHistoryAndAnAlternateScreen() {
        let (terminal, _) = TerminalTestHarness.makeTerminal(cols: 10, rows: 4, scrollback: 6)
        for i in 0..<30 {
            terminal.feed(text: "row\(i)\r\n")
        }
        #expect(terminal.buffer.lines.isFull)
        terminal.feed(text: "\u{1b}[?1049h")
        terminal.resize(cols: 16, rows: 5)
        terminal.feed(text: "\u{1b}[5;1H0123456789abcdef")
        TerminalTestHarness.assertLineText(terminal.buffer, row: 4, equals: "0123456789abcdef")
        terminal.feed(text: "\u{1b}[?1049l")
        let history = terminal.buffer.lines.getArray().compactMap { $0 }
        #expect(history.allSatisfy { $0.count == 16 })
        #expect(TerminalTestHarness.visibleLinesText(buffer: terminal.buffer).contains("row29"))
    }
}

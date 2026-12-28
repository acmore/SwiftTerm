import Testing
@testable import SwiftTerm

struct RectangularAreaChecksumTests {
    private func terminal(cols: Int, rows: Int, enabled: Bool) -> (Terminal, TerminalTestDelegate) {
        let delegate = TerminalTestDelegate()
        let options = TerminalOptions(cols: cols, rows: rows, enableRectangularAreaChecksum: enabled)
        return (Terminal(delegate: delegate, options: options), delegate)
    }

    private func answer(_ delegate: TerminalTestDelegate) -> String {
        String(decoding: delegate.sentData.last ?? [], as: UTF8.self)
    }

    @Test func theRequestIsAnsweredWithZerosByDefault() {
        #expect(TerminalOptions.default.enableRectangularAreaChecksum == false)
        let (terminal, delegate) = terminal(cols: 10, rows: 2, enabled: false)
        terminal.feed(text: "ABC\u{1b}[7;1;1;1;1;3*y")
        #expect(answer(delegate) == "\u{1b}P7!~0000\u{1b}\\")
    }

    @Test func theChecksumIsTheSumOfTheScalars() {
        let (terminal, delegate) = terminal(cols: 10, rows: 2, enabled: true)
        terminal.feed(text: "ABC\u{1b}[7;1;1;1;1;3*y")
        // 0x41 + 0x42 + 0x43
        #expect(answer(delegate) == "\u{1b}P7!~00c6\u{1b}\\")
    }

    // The sum is the low 16 bits, as four digits.
    @Test func theAnswerIsFourDigits() {
        let (terminal, delegate) = terminal(cols: 10, rows: 1, enabled: true)
        terminal.feed(text: String(repeating: "\u{ffee}", count: 10) + "\u{1b}[1;1;1;1;1;10*y")
        // 10 * 0xffee = 0x9ff4c
        #expect(answer(delegate) == "\u{1b}P1!~ff4c\u{1b}\\")
    }

    // The sum of a full screen passes UInt32.max: it wraps, it does not trap.
    @Test func aSumPastUInt32DoesNotTrap() {
        let (terminal, delegate) = terminal(cols: 120, rows: 40, enabled: true)
        let row = String(repeating: "\u{10fffd}", count: 120)
        for _ in 0..<40 { terminal.feed(text: row) }
        terminal.feed(text: "\u{1b}[1;1;1;1;40;120*y")
        let sum = (UInt64(0x10fffd) * 120 * 40) & 0xffff
        #expect(answer(delegate) == "\u{1b}P1!~" + String(format: "%04x", sum) + "\u{1b}\\")
    }
}

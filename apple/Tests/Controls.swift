import Foundation
import SwiftTerm
import Testing

@Test func phoneAndSplitView() {
  let sizes = [
    CGSize(width: 312, height: 196), .init(width: 385, height: 280),
    .init(width: 1010, height: 680), .init(width: 820, height: 137),
  ]
  for size in sizes {
    func cell(_ n: CGFloat) -> CGSize { CGSize(width: ceil(n * 0.6), height: ceil(n * 1.25)) }
    let chosen = DeckInput.fittedSize(preferred: 19, viewport: size, measure: cell)
    #expect(cell(chosen).width * 40 <= size.width)
    #expect(cell(chosen).height * 12 <= size.height)
    if chosen < 19 {
      let next = cell(chosen + 1)
      #expect(next.width * 40 > size.width || next.height * 12 > size.height)
    }
  }
}
@Test func precisionAndRouting() {
  let start = CGPoint(x: 80, y: 93)
  let bounds = CGRect(x: 0, y: 16, width: 320, height: 400)
  #expect(
    DeckInput.aim(start: start, finger: .init(x: 76, y: 127), viewport: bounds)
      == CGPoint(x: 76, y: 110))
  #expect(DeckInput.aim(start: start, finger: .init(x: 76, y: 14), viewport: bounds) == nil)
  #expect(DeckInput.wheelDistance(translation: -64, cellHeight: 15) == -30)
  #expect(DeckInput.terminalOwnsClicks(mouse: true, enabled: true, selecting: false))
  #expect(!DeckInput.terminalOwnsClicks(mouse: true, enabled: false, selecting: false))
  #expect(!DeckInput.terminalOwnsClicks(mouse: true, enabled: true, selecting: true))
  #expect(!DeckInput.terminalOwnsClicks(mouse: false, enabled: true, selecting: false))
}
private final class Sink: TerminalDelegate {
  var bytes = [UInt8]()
  func send(source: Terminal, data: ArraySlice<UInt8>) { bytes.append(contentsOf: data) }
}
@Test func mouseReports() {
  let sink = Sink()
  let terminal = Terminal(
    delegate: sink, options: TerminalOptions(cols: 47, rows: 38, scrollback: 0))
  func click(_ action: TerminalMouseAction) -> Bool {
    terminal.sendHostMouse(
      action: action, button: .left, modifiers: 0, col: 11, row: 5, pixelX: 94, pixelY: 88)
  }
  #expect(!click(.press))
  terminal.feed(text: "\u{1b}[?1002h\u{1b}[?1006h")
  for _ in 0..<2 {
    #expect(click(.press))
    #expect(click(.release))
  }
  let tap = "\u{1b}[<0;12;6M\u{1b}[<0;12;6m"
  #expect(sink.bytes == Array((tap + tap).utf8))
  terminal.feed(text: "\u{1b}[?1002l")
  #expect(!click(.press))
}
@Test func composingText() {
  let draft = "检查终端 👩🏻‍💻"
  #expect(DeckInput.insertion(draft, bracketed: false) == Array(draft.utf8))
  #expect(
    DeckInput.insertion("甲\r\n乙", bracketed: true) == Array("\u{1b}[200~甲\n乙\u{1b}[201~".utf8))
  #expect(DeckInput.insertion("a\nb", bracketed: false) == nil)
  for sample in ["", "\u{1b}[201~", "\u{11}", "\u{03}", String(repeating: "字", count: 22000)] {
    #expect(DeckInput.insertion(sample, bracketed: true) == nil)
  }
}

@Test func defaultPreviewWidth() {
  for width: CGFloat in [375, 390, 393, 430, 640, 820] {
    func cell(_ n: CGFloat) -> CGFloat { (n * 0.602 * 3).rounded() / 3 }
    let n = DeckInput.initialSize(width: width, cellWidth: cell)
    #expect(n >= 11)
    #expect(cell(n) * 52 <= width - 8)
    if width == 390 { #expect(n == 12) }
    if width == 820 { #expect(n == 16) }
  }
}

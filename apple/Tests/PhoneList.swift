import DeckKit
import Foundation
import SwiftTerm
import Testing

private let leaveList = Array("\u{1b}[?2004l\u{1b}[?25h\u{1b}[?1002l\u{1b}[?1003l\u{1b}[?1006l\u{1b}[?1049l\u{1b}[?25h\u{1b}[?1049h\u{1b}[22;0;0t\u{1b}[?1h".utf8)
private let returnList = Array("\u{1b}[?25l\u{1b}[?1049h\u{1b}[2J\u{1b}[H\u{1b}[?25l\u{1b}[?2004h\u{1b}[<u\u{1b}[?1002h\u{1b}[?1006h".utf8)

@Test func nativeTransitions() {
  for split in 0...max(leaveList.count, returnList.count) {
    var mode = DeckDisplayMode()
    #expect(mode.inList)
    mode.consume(Array(leaveList.prefix(split)))
    mode.consume(Array(leaveList.dropFirst(split)))
    #expect(!mode.inList)
    mode.consume(Array("Agent Deck SESSIONS PREVIEW\u{1b}[?1049h\u{1b}[?1002h".utf8))
    #expect(!mode.inList)
    mode.consume(Array(returnList.prefix(split)))
    mode.consume(Array(returnList.dropFirst(split)))
    #expect(mode.inList)
  }
  var mode = DeckDisplayMode()
  for byte in leaveList { mode.consume([byte]) }
  #expect(!mode.inList)
  for byte in returnList { mode.consume([byte]) }
  #expect(mode.inList)
  let changed = mode.consume(leaveList + returnList)
  #expect(!changed)
}

@Test func listSizingAndToolbar() {
  for w in 320...960 {
    let width = CGFloat(w)
    for typing in [true, false] {
      let keys = StripKey.listLayout(width: width, typing: typing)
      #expect(keys.suffix(5) == [.up,.down,.enter,.keyboard,.more])
      #expect(!keys.contains(.back))
      #expect(!keys.contains(.paste))
      #expect(CGFloat(keys.count)*44 + CGFloat(keys.count-1)*StripKey.spacing(width)+10 <= width)
      if w >= 350 && !typing { #expect(keys.contains(.search)) }
    }
    let point = DeckInput.listSize(width: width) { ($0 * 1.8).rounded() / 3 }
    let cell = (point * 1.8).rounded() / 3
    let available = min(width - 8, cell * (CGFloat(DeckInput.listColumns) + 0.4))
    #expect((40...49).contains(Int(available/cell)))
  }
}

@Test func shortLandscapeKeys() {
  for h in 92...245 {
    let rows = StripKey.sideRows(width: 645, height: CGFloat(h), phone: true, typing: true)
    let keys = rows.flatMap { $0 }
    #expect(Set(keys).count == keys.count)
    #expect(rows.count*44 + (rows.count-1)*4 <= h)
    #expect(Set(keys).isSuperset(of: [.keyboard, .more, .up, .down, .enter, .escape, .left, .right]))
    #expect(StripKey.sideRows(width: 645, height: CGFloat(h), phone: false, typing: true).isEmpty)
    #expect(StripKey.sideRows(width: 645, height: CGFloat(h), phone: true, typing: false).isEmpty)
    #expect(StripKey.sideRows(width: 390, height: CGFloat(h), phone: true, typing: true).isEmpty)
  }
}

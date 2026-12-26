import DeckKit
import Foundation
import Testing

@Test func copyLongLinesAndUnicode() {
  let screen = FrozenScreen([
    ("日志 👩🏽‍💻   ", false), ("a", false), ("b", true), ("  结束  ", false), ("  ", false),
  ])
  #expect(screen.text == "日志 👩🏽‍💻\nab\n  结束")
  #expect(screen.selection(screen.range(for: 0)) == "日志 👩🏽‍💻")
  #expect(screen.selection(screen.range(for: 3)) == "  结束")
  #expect(screen.range(for: 88).length == 0)
  #expect(screen.selection(NSRange(location: 400, length: 1)) == nil)
}
@Test func clipboardNeverAppendsReturn() {
  #expect(DraftText.paste("echo ok\r\n") == "echo ok")
  #expect(DraftText.paste("甲\r乙\n\n") == "甲\n乙")
  #expect(DraftText.paste("  保留空格  ") == "  保留空格  ")
  #expect(DraftText.paste("\r\n\r") == "")
}

@Test func compactStrip() {
  for width: CGFloat in [320, 365, 375, 390, 414, 430, 480, 520, 640, 768, 820, 1024, 1366] {
    for typing in [true, false] {
      let keys = StripKey.layout(width: width, typing: typing, mobile: true)
      let minimum =
        CGFloat(keys.count) * 44 + CGFloat(keys.count - 1) * StripKey.spacing(width) + 10
      #expect(minimum <= width)
      #expect(keys.last == .more && keys.dropLast().last == .keyboard)
      #expect(keys.contains(.left) == keys.contains(.right))
      #expect(keys.contains(.up) == keys.contains(.down))
      #expect(keys.contains(.escape))
      if typing {
        #expect(keys.contains(.tab) && keys.contains(.right))
      } else {
        #expect(keys.contains(.enter) && keys.contains(.up))
        if width >= 365 { #expect(keys.contains(.back)) }
      }
    }
  }
}

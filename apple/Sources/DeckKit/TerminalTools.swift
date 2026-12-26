import CoreGraphics
import Foundation

/// Plain-text copy preserves intentional spaces and joins only soft wraps.
public struct FrozenScreen: Equatable, Sendable {
  public let text: String
  public let lines: [NSRange]
  public init(_ rows: [(text: String, wrapped: Bool)]) {
    var value = ""
    var ranges = [NSRange]()
    var offset = 0
    for (index, row) in rows.enumerated() {
      if index > 0 && !row.wrapped {
        value += "\n"
        offset += 1
      }
      let continues = index + 1 < rows.count && rows[index + 1].wrapped
      let str =
        continues ? row.text : String(row.text.reversed().drop(while: { $0 == " " }).reversed())
      ranges.append(NSRange(location: offset, length: str.utf16.count))
      offset += str.utf16.count
      value += str
    }
    while value.last == "\n" { value.removeLast() }
    text = value
    lines = ranges
  }
  public func range(for row: Int?) -> NSRange {
    guard let row, lines.indices.contains(row), NSMaxRange(lines[row]) <= text.utf16.count else {
      return NSRange(location: 0, length: 0)
    }
    return lines[row]
  }
  public func selection(_ range: NSRange) -> String? {
    guard range.length > 0, let slice = Range(range, in: text) else { return nil }
    return String(text[slice])
  }
}

/// Pasting opens the local editor. A trailing newline must never become Enter.
public enum DraftText {
  public static func paste(_ raw: String) -> String {
    var text = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(
      of: "\r", with: "\n")
    while text.last == "\n" { text.removeLast() }
    return text
  }
}

/// Choose keys by available 44-point hit targets instead of by device model.
public enum StripKey: String, Equatable, Sendable {
  case escape, tab, ctrl, left, up, down, right, pageUp, pageDown, back, enter
  case copy, paste, draft, search, keyboard, more

  public static func inKey(_ location: CGPoint, size: CGSize) -> Bool {
    CGRect(origin: .zero, size: size).contains(location)
  }

  public static func spacing(_ width: CGFloat) -> CGFloat {
    width <= 375 ? 1.5 : (width < 410 ? 2 : (width < 630 ? 4 : 6))
  }
  /// Reclaim the toolbar's height for very short iPhone landscape keyboards.
  /// Layout is chosen from the safe viewport, never from the device name.
  public static func sideRows(width: CGFloat, height: CGFloat, phone: Bool, typing: Bool)
    -> [[Self]] {
    guard phone, typing, width >= 490, height < 246, height >= 92 else { return [] }
    if height < 140 {
      return [[.escape, .up, .enter, .keyboard], [.left, .down, .right, .more]]
    }
    return [[.escape, .tab, .keyboard], [.left, .up, .right], [.more, .down, .enter]]
  }

  public static func listLayout(width: CGFloat, typing: Bool) -> [Self] {
    let gap = spacing(width)
    let slots = max(0, Int((width - 10 + gap) / (44 + gap)))
    // Keep navigation and Return together regardless of the search keyboard.
    if typing && slots >= 8 {
      return [.escape, .left, .right, .up, .down, .enter, .keyboard, .more]
    }
    if !typing && slots >= 7 {
      return [.escape, .search, .up, .down, .enter, .keyboard, .more]
    }
    return [.escape, .up, .down, .enter, .keyboard, .more]
  }

  public static func layout(width: CGFloat, typing: Bool, mobile: Bool) -> [Self] {
    let gap = spacing(width)
    let slots = max(0, Int((width - 10 + gap) / (44 + gap)))
    var chosen: [Self] = mobile ? [.keyboard, .more] : [.more]
    let priority: [Self] =
      typing
      ? [
        .escape, .left, .right, .tab, .up, .down, .paste, .back, .ctrl, .enter, .copy, .draft,
        .pageUp, .pageDown,
      ]
      : [
        .up, .down, .enter, .escape, .back, .paste, .tab, .left, .right, .copy, .draft, .ctrl,
        .pageUp, .pageDown,
      ]
    chosen += priority.prefix(max(0, slots - chosen.count))
    if chosen.contains(.left) != chosen.contains(.right) {
      chosen.removeAll { $0 == .left || $0 == .right }
      if let next = priority.first(where: { $0 != .left && $0 != .right && !chosen.contains($0) }) {
        chosen.append(next)
      }
    }
    if chosen.contains(.up) != chosen.contains(.down) {
      chosen.removeAll { $0 == .up || $0 == .down }
      chosen.append(.paste)
    }
    if chosen.contains(.pageUp) != chosen.contains(.pageDown) {
      chosen.removeAll { $0 == .pageUp || $0 == .pageDown }
    }
    let order: [Self] = [
      .escape, .tab, .ctrl, .pageUp, .pageDown, .left, .up, .down, .right, .back, .enter, .copy,
      .paste, .draft, .keyboard, .more,
    ]
    return order.filter { chosen.contains($0) }
  }
}

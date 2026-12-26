// DeckTerm additions to SwiftTerm 1.99.6. These rules are shared by the view and tests.
import Foundation

public enum DeckInput {
  public static let minimumColumns = 40
  public static let minimumRows = 12

  /// Agent Deck renders its native single-column list below 50 columns.
  public static let listColumns = 49

  public static func listSize(width: CGFloat, cellWidth: (CGFloat) -> CGFloat) -> CGFloat {
    var size: CGFloat = width >= 560 ? 21 : 16
    while size > 11 && cellWidth(size) * 44 > width - 8 { size -= 1 }
    return size
  }

  /// Normal terminals and iPad keep the wider grid.
  public static func initialSize(width: CGFloat, cellWidth: (CGFloat) -> CGFloat) -> CGFloat {
    var n: CGFloat = width >= 700 ? 16 : 14
    while n > 11 && cellWidth(n) * 52 > width - 8 { n -= 1 }
    return n
  }

  /// Prefer a readable font and shrink only as much as necessary. Use measured
  /// cells, since SF Mono is snapped to physical pixels by TerminalView.
  public static func fittedSize(
    preferred: CGFloat, viewport: CGSize,
    measure: (CGFloat) -> CGSize
  ) -> CGFloat {
    var size = min(28, max(8, preferred.rounded()))
    guard viewport.width > 0 && viewport.height > 0 else { return size }
    while size > 7 {
      let cell = measure(size)
      if cell.width * CGFloat(minimumColumns) <= viewport.width
        && cell.height * CGFloat(minimumRows) <= viewport.height
      {
        break
      }
      size -= 1
    }
    return size
  }

  // A thumb can move farther than one tiny cell while tracking a single row.
  public static func aim(start: CGPoint, finger: CGPoint, viewport: CGRect) -> CGPoint? {
    guard viewport.contains(finger) else { return nil }
    return CGPoint(x: finger.x, y: start.y + (finger.y - start.y) * 0.5)
  }

  /// Selection is the default. Only motion that was actually displayed to the
  /// user can promote it to a click, and leaving the viewport cancels the hold.
  public struct Hold: Sendable {
    public enum Action: Equatable, Sendable { case select, click, cancel }
    public let start: CGPoint
    public private(set) var action: Action = .select
    public init(at start: CGPoint) { self.start = start }

    public mutating func update(finger: CGPoint, viewport: CGRect, reports: Bool) -> CGPoint? {
      guard action != .cancel,
        let aim = DeckInput.aim(start: start, finger: finger, viewport: viewport)
      else {
        action = .cancel
        return nil
      }
      if action == .click && !reports {
        action = .cancel
        return nil
      }
      if reports && abs(finger.y - start.y) >= 12 { action = .click }
      return aim
    }

    public func finish(at point: CGPoint, viewport: CGRect, reports: Bool) -> Action {
      guard viewport.contains(point), action != .cancel else { return .cancel }
      if action == .click { return reports ? .click : .cancel }
      return .select
    }
  }

  public static func terminalOwnsClicks(mouse: Bool, enabled: Bool, selecting: Bool) -> Bool {
    mouse && enabled && !selecting
  }

  public static func wheelDistance(translation: CGFloat, cellHeight: CGFloat) -> CGFloat {
    // One deliberate motion of about 32 pt equals one scroll notch.
    let stride = max(32, cellHeight * 1.65)
    return translation * cellHeight / stride
  }

  /// Never synthesize Return or allow an embedded control byte to escape a paste.
  public static func insertion(_ text: String, bracketed: Bool) -> [UInt8]? {
    let content = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(
      of: "\r", with: "\n")
    guard !content.isEmpty, content.utf8.count <= 65536,
      content.unicodeScalars.allSatisfy({
        $0.value == 10 || $0.properties.generalCategory != .control
      })
    else { return nil }
    guard case .encoded(let bytes) = TerminalPaste.encode(content, bracketed: bracketed) else {
      return nil
    }
    return bytes
  }
}


// Agent Deck 1.16.x releases Bubble Tea's terminal before attaching tmux and
// re-enters it when the user detaches. Observe only the mode switches. The
// matcher retains offsets across SSH chunks, never terminal text or keypresses.
public struct DeckDisplayMode: Sendable {
  public private(set) var inList = true
  private var entering = 0
  private var leaving = 0
  private static let resume = Array("\u{1b}[?25l\u{1b}[?1049h\u{1b}[2J\u{1b}[H\u{1b}[?25l\u{1b}[?2004h".utf8)
  private static let release = Array("\u{1b}[?1003l\u{1b}[?1006l\u{1b}[?1049l".utf8)
  public init() {}

  // Restart on another ESC when a control sequence is unrelated.
  private static func advance(_ byte: UInt8, _ word: [UInt8], _ index: inout Int) -> Bool {
    if byte != word[index] { index = 0 }
    if byte == word[index] { index += 1 }
    guard index == word.count else { return false }
    index = 0
    return true
  }
  @discardableResult
  public mutating func consume(_ bytes: [UInt8]) -> Bool {
    let wasList = inList
    for byte in bytes {
      if inList {
        if Self.advance(byte, Self.release, &leaving) { inList = false }
      } else if Self.advance(byte, Self.resume, &entering) {
        inList = true
      }
    }
    return wasList != inList
  }
}

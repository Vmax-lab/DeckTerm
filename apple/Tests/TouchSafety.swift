import DeckKit
import Foundation
import SwiftTerm
import Testing

private let viewport = CGRect(x: 0, y: 24, width: 382, height: 324)
private let origin = CGPoint(x: 70, y: 70)

@Test func smallHoldIsAlwaysLocal() {
  for reports in [true, false] {
    var hold = DeckInput.Hold(at: origin)
    for y in 59...81 {
      let point = CGPoint(x: 70, y: y)
      #expect(hold.update(finger: point, viewport: viewport, reports: reports) != nil)
      #expect(hold.action == .select)
    }
    // A final move reported only at touch-up cannot trigger a remote click.
    #expect(hold.finish(at: CGPoint(x: 70, y: 95), viewport: viewport, reports: reports) == .select)
  }
}

@Test func longPressCanBeCancelled() {
  var hold = DeckInput.Hold(at: origin)
  let drag = CGPoint(x: 85, y: 115)
  #expect(hold.update(finger: drag, viewport: viewport, reports: true) == CGPoint(x: 85, y: 92.5))
  #expect(hold.action == .click)
  #expect(hold.finish(at: drag, viewport: viewport, reports: true) == .click)
  #expect(hold.finish(at: drag, viewport: viewport, reports: false) == .cancel)
  #expect(hold.update(finger: CGPoint(x: 100, y: 18), viewport: viewport, reports: true) == nil)
  #expect(hold.update(finger: drag, viewport: viewport, reports: true) == nil)
  #expect(hold.finish(at: drag, viewport: viewport, reports: true) == .cancel)
  var local = DeckInput.Hold(at: origin)
  _ = local.update(finger: drag, viewport: viewport, reports: false)
  #expect(local.finish(at: drag, viewport: viewport, reports: false) == .select)
}

@Test func slidingOffKeyCancels() {
  let size = CGSize(width: 44, height: 44)
  for point in [
    CGPoint(x: -1, y: 9), CGPoint(x: 44, y: 10), CGPoint(x: 17, y: 44), CGPoint(x: 20, y: -1),
  ] {
    #expect(!StripKey.inKey(point, size: size))
  }
  #expect(StripKey.inKey(CGPoint(x: 43.5, y: 43.5), size: size))
  #expect(StripKey.inKey(.zero, size: size))
}

@Test func phoneToFullTabletWidth() {
  for width in 320...1366 {
    let w = CGFloat(width)
    let gap = StripKey.spacing(w)
    for typing in [true, false] {
      let keys = StripKey.layout(width: w, typing: typing, mobile: true)
      let keyWidth = min(68, floor((w - 10 + gap) / CGFloat(keys.count) - gap))
      #expect(keyWidth >= 44)
      #expect((keyWidth + gap) * CGFloat(keys.count) - gap + 10 <= w)
      #expect(Set(keys).count == keys.count)
      #expect(keys.suffix(2) == [.keyboard, .more])
      #expect(keys.contains(.escape))
      #expect(keys.contains(.left) == keys.contains(.right))
      #expect(keys.contains(.up) == keys.contains(.down))
      if !typing && width >= 375 { #expect(keys.contains(.paste)) }
      if typing { #expect(keys.contains(.tab)) }
    }
  }
}

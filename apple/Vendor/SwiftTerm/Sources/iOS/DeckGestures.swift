// DeckTerm fork. TUI taps use normal mouse reports, never an inferred Return.
#if os(iOS) || os(visionOS)
  import UIKit
  import CoreText

  @MainActor
  final class DeckGestures: NSObject {
    weak var view: TerminalView?
    var localTaps: [UIGestureRecognizer] = []
    private var click: UITapGestureRecognizer?
    private var tracking: DeckInput.Hold?
    private var target: CGPoint?
    private var row: Int?
    private let guide = UIView()
    private let readout = UILabel()
    private var previousSize: CGFloat = 13
    private var preferred: CGFloat = 13
    private var active = false
    private var enabled = false
    #if os(iOS)
      private let haptic = UISelectionFeedbackGenerator()
    #endif
    var resized: ((CGFloat) -> Void)?

    func install(in view: TerminalView, preferred: CGFloat) {
      guard !enabled else { return }
      self.view = view
      self.preferred = preferred
      enabled = true
      view.touchLinkActivation = .none
      view.inputAccessoryView = nil
      view.keyboardAppearance = .dark
      view.contentInsetAdjustmentBehavior = .never
      view.showsVerticalScrollIndicator = false

      // Separate single-tap recognizer has no failure dependency on double or
      // triple tap. Every completed tap goes to the PTY without waiting.
      let tap = UITapGestureRecognizer(target: self, action: #selector(clicked(_:)))
      view.addGestureRecognizer(tap)
      click = tap
      let pinch = UIPinchGestureRecognizer(target: self, action: #selector(zoom(_:)))
      view.addGestureRecognizer(pinch)
      view.panGestureRecognizer.require(toFail: pinch)
      let keyboard = UITapGestureRecognizer(target: self, action: #selector(toggleKeyboard))
      keyboard.numberOfTouchesRequired = 2
      view.addGestureRecognizer(keyboard)
      let press = UILongPressGestureRecognizer(target: self, action: #selector(aim(_:)))
      press.minimumPressDuration = 0.34
      press.allowableMovement = 10
      view.addGestureRecognizer(press)

      for overlay in [guide, readout] {
        overlay.isUserInteractionEnabled = false
        overlay.isAccessibilityElement = false
        overlay.isHidden = true
        view.addSubview(overlay)
      }
      guide.backgroundColor = UIColor.systemMint.withAlphaComponent(0.18)
      guide.layer.borderColor = UIColor.systemMint.cgColor
      guide.layer.borderWidth = 1
      guide.layer.cornerRadius = 4
      readout.font = .monospacedSystemFont(ofSize: 16, weight: .medium)
      readout.textColor = .white
      readout.backgroundColor = UIColor(red: 0.07, green: 0.21, blue: 0.22, alpha: 0.98)
      readout.layer.cornerRadius = 11
      readout.clipsToBounds = true
      readout.numberOfLines = 2
      readout.lineBreakMode = .byTruncatingTail
      updateRouting()
      fit()
    }

    func updateRouting() {
      guard let view, enabled else { return }
      let reports = view.withTerminal { $0.mouseMode.sendButtonPress() }
      let owns = DeckInput.terminalOwnsClicks(
        mouse: reports, enabled: view.allowMouseReporting, selecting: view.hasActiveSelection)
      guard owns != active || click?.isEnabled != owns else { return }
      active = owns
      click?.isEnabled = owns
      // A stationary press is always local. Only an intentional drag can
      // become a precision click in a mouse-tracking program.
      for tap in localTaps { tap.isEnabled = !owns && !(tap is UILongPressGestureRecognizer) }
      if !owns { clearAim() }
    }

    func changeSize(_ size: CGFloat) {
      guard enabled else { return }
      preferred = max(8, min(28, size.rounded()))
      fit()
    }

    func cell(at size: CGFloat, in view: TerminalView) -> CGSize {
      let scale = max(1, view.traitCollection.displayScale)
      let f = UIFont.monospacedSystemFont(ofSize: size, weight: .regular)
      let width = "W".size(withAttributes: [.font: f]).width
      let height = ceil(
        (CTFontGetAscent(f) + CTFontGetDescent(f) + CTFontGetLeading(f)) * view.lineSpacing)
      return CGSize(width: (width * scale).rounded() / scale, height: height)
    }

    func fit() {
      guard let view, enabled, view.bounds.width > 0, view.bounds.height > 0 else { return }
      let size = DeckInput.fittedSize(preferred: preferred, viewport: view.bounds.size) {
        self.cell(at: $0, in: view)
      }
      if view.font.pointSize != size {
        view.font = .monospacedSystemFont(ofSize: size, weight: .regular)
      }
    }

    @objc private func zoom(_ recognizer: UIPinchGestureRecognizer) {
      guard let view else { return }
      switch recognizer.state {
      case .began:
        clearAim()
        previousSize = view.font.pointSize
      case .changed:
        let next = (previousSize * recognizer.scale).rounded()
        if next != preferred { changeSize(next) }
      case .ended:
        preferred = max(8, view.font.pointSize)
        resized?(preferred)
      case .cancelled, .failed: changeSize(previousSize)
      default: break
      }
    }

    @objc private func toggleKeyboard() {
      guard let view else { return }
      if view.isFirstResponder { view.resignFirstResponder() } else { view.becomeFirstResponder() }
    }

    @objc private func clicked(_ tap: UITapGestureRecognizer) {
      guard let view, active, !view.hasActiveSelection, tap.state == .ended else { return }
      let point = tap.location(in: view)
      if view.bounds.contains(point) { view.forwardTap(at: point) }
    }

    @objc private func aim(_ hold: UILongPressGestureRecognizer) {
      guard let view else {
        clearAim()
        return
      }
      let point = hold.location(in: view)
      if hold.state == .began { tracking = DeckInput.Hold(at: point) }
      guard var current = tracking else { return }
      switch hold.state {
      case .began, .changed:
        let previous = current.action
        guard let aim = current.update(finger: point, viewport: view.bounds, reports: active) else {
          clearAim()
          return
        }
        tracking = current
        let changed = current.action != previous
        let moved = current.action == .click
        let cell = view.cellDimension.height
        guard cell > 0 else { return }
        let index = Int(floor((aim.y - view.bounds.minY) / cell))
        guard index >= 0, index < view.terminalDimensions.rows else {
          clearAim()
          return
        }
        let top = view.bounds.minY + CGFloat(index) * cell
        target = CGPoint(x: aim.x, y: top + cell / 2)
        guide.frame = CGRect(x: view.bounds.minX, y: top, width: view.bounds.width, height: cell)
        let above = point.y - view.bounds.minY > 114
        let y = above ? min(point.y - 106, top - 64) : max(point.y + 48, top + cell + 8)
        readout.frame = CGRect(
          x: view.bounds.minX + 6, y: max(view.bounds.minY, min(y, view.bounds.maxY - 56)),
          width: max(1, view.bounds.width - 12), height: 56)
        if index != row || readout.isHidden || changed {
          let text = (view.visibleRowsText(index..<(index + 1)).first ?? "").trimmingCharacters(
            in: .whitespaces)
          readout.text =
            "  " + (moved ? "松开点选" : "松开选取") + "  " + (text.isEmpty ? "第 \(index+1) 行" : text)
          row = index
          #if os(iOS)
            haptic.selectionChanged()
            haptic.prepare()
          #endif
        }
        guide.isHidden = false
        readout.isHidden = false
        view.bringSubviewToFront(guide)
        view.bringSubviewToFront(readout)
      case .ended:
        defer { clearAim() }
        guard view.bounds.contains(point), let target, !view.hasActiveSelection else { return }
        switch current.finish(at: point, viewport: view.bounds, reports: active) {
        case .click: view.forwardTap(at: target)
        case .select:
          if let row { _ = view.deckSelectLine?(row) }
        case .cancel: break
        }
      default: clearAim()
      }
    }
    func clearAim() {
      guide.isHidden = true
      readout.isHidden = true
      tracking = nil
      target = nil
      row = nil
    }
  }

  extension TerminalView {
    /// Opt into DeckTerm touch handling only on a view dedicated to an SSH TUI.
    public func configureDeckTouch(pointSize: CGFloat, didResize: @escaping (CGFloat) -> Void) {
      deckGestures.resized = didResize
      deckGestures.install(in: self, preferred: pointSize)
      deckTouchEnabled = true
    }
    public func setDeckList(_ enabled: Bool) {
      guard deckSingleColumn != enabled else { return }
      deckSingleColumn = enabled
      deckGestures.clearAim()
      if bounds.width > 0 && bounds.height > 0 {
        processSizeChange(newSize: bounds.size)
        updateCursorPosition()
      }
    }

    /// Center the real terminal, including its touch coordinates, in wide space.
    public func deckListWidth(in space: CGSize, preferred: CGFloat) -> CGFloat {
      guard space.width > 0, space.height > 0 else { return space.width }
      let point = DeckInput.fittedSize(preferred: preferred, viewport: space) {
        self.deckGestures.cell(at: $0, in: self)
      }
      let cell = deckGestures.cell(at: point, in: self)
      return min(space.width, (CGFloat(DeckInput.listColumns) + 0.4) * cell.width)
    }

    public func setDeckPointSize(_ n: CGFloat) { deckGestures.changeSize(n) }
  }
#endif

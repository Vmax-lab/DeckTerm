import DeckKit
import Observation
import SwiftTerm
import SwiftUI

#if os(iOS)
  import UIKit
#else
  import AppKit
#endif

typealias ViewState<T> = SwiftUI.State<T>

enum Stage: Equatable {
  case idle, connecting, online
  case retry(Int)
  case ended, paused
  case failure(String)
  var label: String {
    switch self {
    case .connecting: return "连接中"
    case .idle: return "选择连接"
    case .online: return "已连接"
    case .retry(let delay): return "\(delay) 秒后重连"
    case .paused: return "已暂停"
    case .ended: return "已退出"
    case .failure: return "未连接"
    }
  }
}

@MainActor @Observable
final class Session: NSObject {
  var stage = Stage.idle
  var dimensions = TerminalDimensions(cols: 80, rows: 24)
  var frozen: FrozenScreen?
  var selection = NSRange(location: 0, length: 0)
  var keyboard = false
  var toast = ""
  var confirmBreak = false
  @ObservationIgnored private var focusBeforeTool = false
  @ObservationIgnored private var toastJob: Task<Void, Never>?
  @ObservationIgnored private var inputGeneration = UUID()
  var copyMode: Bool { frozen != nil }
  var chosenText: String? { frozen?.selection(selection) }
  var pendingPaste = ""
  var confirmPaste = false
  var showPairing = false
  var editing = false
  var draft = ""
  var fontSize: CGFloat = 13
  var message = ""
  var needsPassword = false
  @ObservationIgnored private var containerWidth: CGFloat = 390
  @ObservationIgnored private var wide = false
  @ObservationIgnored private var started = false
  @ObservationIgnored private var retry = Retry()
  @ObservationIgnored private var generation = UUID()
  @ObservationIgnored private var runner: Task<Void, Never>?
  @ObservationIgnored private var timer: Task<Void, Never>?
  @ObservationIgnored private var resumeAfterPause = false
  private var key: Login?
  private(set) var book = ProfileBook.load()
  private(set) var currentRoute: Route?
  private(set) var challenge: TrustRequest?
  private(set) var keyError = ""
  @ObservationIgnored private var drafts: [UUID: String] = [:]
  @ObservationIgnored private var connection: Connection?
  @ObservationIgnored private var resizing: Task<Void, Never>?
  var selected: SSHProfile? { book.current }
  var preferredRoute: Route { selected?.route ?? .direct }
  var destinationLabel: String {
    let name = selected?.title ?? "主机"
    return currentRoute.map { name + " · " + $0.label } ?? name
  }

  func prepareKey() {
    guard key == nil else { return }
    do { key = try Login.deviceKey(); keyError = "" }
    catch { keyError = error.localizedDescription }
  }

  func save(_ profile: SSHProfile, auto: Bool, start: Bool) throws {
    let value = try profile.checked()
    let old = book.items.first { $0.id == profile.id }
    let changedServer = old?.host != value.host || old?.relay != value.relay ||
      old?.relayTarget != value.relayTarget
    let selectedBefore = book.selected
    try book.put(value, auto: auto)
    if changedServer {
      drafts.removeValue(forKey: value.id)
      if selectedBefore == value.id { draft = "" }
    }
    book.persist()
    if start { openProfile(value.id) }
    else if selectedBefore == value.id, let old, changedServer || old.route != value.route {
      disconnect()
    }
  }

  func choose(_ route: Route) {
    guard var value = selected, value.route != route else { return }
    value.route = route
    do { try save(value, auto: book.startup == value.id, start: true) }
    catch { notify(error.localizedDescription) }
  }

  func openProfile(_ id: UUID) {
    guard book.items.contains(where: { $0.id == id }) else { return }
    if book.selected != id {
      if let current = book.selected { drafts[current] = draft }
      draft = drafts[id] ?? ""
      book.select(id)
      book.persist()
    }
    reconnect()
  }

  func deleteProfile(_ id: UUID) {
    if book.selected == id {
      disconnect()
      draft = ""
    }
    drafts.removeValue(forKey: id)
    book.remove(id)
    book.persist()
  }

  func disconnect() {
    resumeAfterPause = false
    needsPassword = false
    generation = UUID()
    runner?.cancel()
    timer?.cancel()
    resizing?.cancel()
    connection?.close()
    connection = nil
    currentRoute = nil
    challenge = nil
    resetTools()
    view.resetToInitialState()
    stage = .idle
  }

  func confirmHost() {
    guard let question = challenge, var profile = selected else { return }
    do {
      try profile.trust(question)
      try book.put(profile, auto: book.startup == profile.id)
      book.persist()
      challenge = nil
      reconnect()
    } catch {
      challenge = nil
      stage = .failure(error.localizedDescription)
    }
  }

  #if os(iOS)
    let view = TerminalView(
      frame: CGRect(x: 0, y: 0, width: 380, height: 650),
      font: .monospacedSystemFont(ofSize: 13, weight: .regular))
    @ObservationIgnored private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    @ObservationIgnored private var grace: Task<Void, Never>?
    @ObservationIgnored private var backgrounded = false
  #else
    let view = TerminalView(frame: CGRect(x: 0, y: 0, width: 930, height: 650))
  #endif

  #if os(iOS)
    let phone = UIDevice.current.userInterfaceIdiom == .phone
    @ObservationIgnored private var displayMode = DeckDisplayMode()
    private(set) var browsing = true
    private(set) var previewRequested = UserDefaults.standard.bool(forKey: "DeckTerm.phone.preview")
    var phoneList: Bool { phone && browsing }
    var singleColumn: Bool { phoneList && !previewRequested }

    func togglePreview() {
      guard phoneList else { return }
      previewRequested.toggle()
      UserDefaults.standard.set(previewRequested, forKey: "DeckTerm.phone.preview")
      applyDisplayMode()
    }

    private func applyDisplayMode() {
      view.setDeckList(singleColumn)
      viewport(containerWidth)
    }

    func receive(_ bytes: [UInt8]) {
      if phone, displayMode.consume(bytes) {
        browsing = displayMode.inList
        applyDisplayMode()
        if browsing && !editing && !copyMode { dismissKeyboard() }
      }
      view.feed(byteArray: bytes[...])
    }

    func searchList() {
      guard active, phoneList, !copyMode, !editing else { return }
      view.send([47])
      restoreKeyboard()
    }
  #endif

  var active: Bool { stage == .online }
  var publicKey: String { key?.publicKey ?? "" }
  var fontKey: String {
    #if os(iOS)
      if singleColumn { return containerWidth >= 560 ? "DeckTerm.list.landscape" : "DeckTerm.list.portrait" }
    #endif
    return wide ? "DeckTerm.zoom.wide" : "DeckTerm.zoom.compact"
  }
  private var defaultSize: CGFloat {
    let measure: (CGFloat) -> CGFloat = { [self] n in
      #if os(iOS)
        let scale = max(1, view.traitCollection.displayScale)
        let f = UIFont.monospacedSystemFont(ofSize: n, weight: .regular)
      #else
        let scale = view.window?.backingScaleFactor ?? 2
        let f = NSFont.monospacedSystemFont(ofSize: n, weight: .regular)
      #endif
      let width = "W".size(withAttributes: [.font: f]).width
      return (width * scale).rounded() / scale
    }
    #if os(iOS)
      if singleColumn { return DeckInput.listSize(width: containerWidth, cellWidth: measure) }
    #endif
    return DeckInput.initialSize(width: containerWidth, cellWidth: measure)
  }

  override init() {
    super.init()
    view.deckPaste = { [weak self] in self?.readPasteboard() }
    #if os(iOS)
      view.terminalDelegate = self
      view.setDeckList(singleColumn)
      view.deckFocus = { [weak self] focused in
        Task { @MainActor in self?.keyboard = focused }
      }
      view.deckSelectLine = { [weak self] line in
        guard let self, self.active else { return false }
        self.beginCopy(line: line)
        return true
      }
      view.configureDeckTouch(pointSize: fontSize) { [weak self] n in
        self?.fontSize = n
        if let name = self?.fontKey { UserDefaults.standard.set(Double(n), forKey: name) }
      }
    #else
      view.terminalDelegate = self
      view.font = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
    #endif
    view.nativeBackgroundColor = .init(red: 0.047, green: 0.065, blue: 0.082, alpha: 1)
    view.nativeForegroundColor = .init(red: 0.89, green: 0.92, blue: 0.93, alpha: 1)
    view.minimumContrastRatio = 3.2
    view.optionAsMetaKey = true
  }

  func start(width: CGFloat) {
    viewport(width)
    guard !started else { return }
    started = true
    if let target = book.startupProfile {
      openProfile(target.id)
    } else {
      stage = .idle
      showPairing = true
    }
  }

  func viewport(_ width: CGFloat) {
    guard width > 0 else { return }
    containerWidth = width
    wide = width >= 700
    let size = CGFloat(UserDefaults.standard.double(forKey: fontKey))
    let target = size > 0 ? size : defaultSize
    if !started || target != fontSize { setSize(target, remember: false) }
  }
  func restoreSize() {
    UserDefaults.standard.removeObject(forKey: fontKey)
    setSize(defaultSize, remember: false)
  }
  func setSize(_ n: CGFloat, remember: Bool = true) {
    fontSize = max(8, min(28, n))
    if remember { UserDefaults.standard.set(Double(fontSize), forKey: fontKey) }
    #if os(iOS)
      view.setDeckPointSize(fontSize)
    #else
      let actual = DeckInput.fittedSize(preferred: fontSize, viewport: view.bounds.size) { n in
        let f = NSFont.monospacedSystemFont(ofSize: n, weight: .regular)
        return CGSize(
          width: "W".size(withAttributes: [.font: f]).width,
          height: ceil(f.ascender - f.descender + f.leading))
      }
      view.font = .monospacedSystemFont(ofSize: actual, weight: .regular)
    #endif
  }

  func notify(_ text: String) {
    toastJob?.cancel()
    toast = text
    #if os(iOS)
      UIAccessibility.post(notification: .announcement, argument: text)
    #endif
    toastJob = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(1600))
      if !Task.isCancelled { self?.toast = "" }
    }
  }

  func copyText(_ text: String) {
    guard !text.isEmpty else { return }
    #if os(iOS)
      UIPasteboard.general.string = text
      UINotificationFeedbackGenerator().notificationOccurred(.success)
    #else
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(text, forType: .string)
    #endif
    notify("已复制")
  }
  func beginCopy(line: Int? = nil) {
    guard active, !editing, !copyMode, let screen = view.terminalContentSnapshot(region: .viewport)
    else { return }
    let frame = FrozenScreen(screen.rows.map { ($0.text, $0.isWrapped) })
    guard !frame.text.isEmpty else {
      notify("当前屏幕没有文字")
      return
    }
    takeFocus()
    view.allowMouseReporting = false
    selection = frame.range(for: line)
    frozen = frame
  }
  func selectAllText() {
    selection = NSRange(location: 0, length: frozen?.text.utf16.count ?? 0)
  }
  func copySelection() {
    guard let frozen else { return }
    if selection.length == 0 {
      copyText(frozen.text)
    } else if let text = chosenText {
      copyText(text)
    } else {
      notify("请重新选择文字")
      return
    }
    endCopy()
  }
  func endCopy() {
    guard copyMode else { return }
    frozen = nil
    selection = NSRange(location: 0, length: 0)
    view.allowMouseReporting = true
    restoreAfterTool()
  }

  private func takeFocus() {
    #if os(iOS)
      focusBeforeTool = view.isFirstResponder
    #else
      focusBeforeTool = true
    #endif
    dismissKeyboard()
  }
  func dismissKeyboard() {
    #if os(iOS)
      _ = view.resignFirstResponder()
    #else
      if view.window?.firstResponder === view { view.window?.makeFirstResponder(nil) }
    #endif
  }
  func restoreKeyboard() {
    guard active, !editing, !copyMode else { return }
    #if os(iOS)
      _ = view.becomeFirstResponder()
    #else
      view.window?.makeFirstResponder(view)
    #endif
  }
  private func restoreAfterTool() {
    let focus = focusBeforeTool
    focusBeforeTool = false
    let token = generation
    Task { [weak self] in
      await Task.yield()
      guard let self, self.generation == token, focus else { return }
      self.restoreKeyboard()
    }
  }
  func toggleKeyboard() {
    #if os(iOS)
      if view.isFirstResponder { dismissKeyboard() } else { restoreKeyboard() }
    #else
      restoreKeyboard()
    #endif
  }
  func openEditor() {
    guard active, !copyMode else { return }
    if !editing { takeFocus() }
    inputGeneration = generation
    message = ""
    editing = true
  }
  func closeEditor() {
    editing = false
    restoreAfterTool()
  }
  func readPasteboard() {
    guard active, !copyMode else { return }
    #if os(iOS)
      acceptPaste(UIPasteboard.general.string ?? "")
    #else
      acceptPaste(NSPasteboard.general.string(forType: .string) ?? "")
    #endif
  }
  func acceptPaste(_ raw: String) {
    guard active, !copyMode else { return }
    guard raw.utf8.count <= 65536 else {
      notify("文本超过 64 KB")
      return
    }
    let value = DraftText.paste(raw)
    guard !value.isEmpty else {
      notify("没有可粘贴的文字")
      return
    }
    if !draft.isEmpty {
      pendingPaste = value
      confirmPaste = true
      return
    }
    openEditor()
    draft = value
  }
  func usePendingPaste(append: Bool) {
    guard active, !pendingPaste.isEmpty else { return }
    openEditor()
    draft = append ? draft + pendingPaste : pendingPaste
    pendingPaste = ""
  }

  func insert() {
    guard active, generation == inputGeneration, editing else {
      message = "请先确认目标会话。"
      return
    }
    let bracketed = view.terminalInputStateSnapshot()?.bracketedPasteMode == true
    guard let bytes = DeckInput.insertion(draft, bracketed: bracketed) else {
      message =
        !bracketed && (draft.contains("\n") || draft.contains("\r"))
        ? "当前程序不支持多行粘贴，请分行插入。"
        : "文字含有控制符或超过 64 KB。"
      return
    }
    view.send(bytes)
    draft = ""
    closeEditor()
    notify("已插入，按回车提交")
  }
  func control(_ byte: UInt8) {
    guard active, !copyMode, !editing else { return }
    if byte == 3 { confirmBreak = true } else { view.send([byte]) }
  }
  func press(_ key: PadKey) {
    guard active, !copyMode, !editing else { return }
    switch key {
    case .up: view.sendKeyUp()
    case .down: view.sendKeyDown()
    case .left: view.sendKeyLeft()
    case .right: view.sendKeyRight()
    case .tab: view.send([9])
    case .esc: view.send([27])
    case .enter: view.send([13])
    case .back: view.send([17])
    case .interrupt: view.send([3])
    case .space: view.send([32])
    case .pageUp: view.send(txt: "\u{1b}[5~")
    case .pageDown: view.send(txt: "\u{1b}[6~")
    }
  }
  func reconnect() {
    retry = Retry()
    connect()
  }

  private func connected() {
    stage = .online
    timer?.cancel()
    timer = Task { [weak self] in
      try? await Task.sleep(for: .seconds(12))
      if !Task.isCancelled { self?.retry = Retry() }
    }
  }

  private func resetTools() {
    toastJob?.cancel()
    toast = ""
    focusBeforeTool = false
    pendingPaste = ""
    confirmBreak = false
    confirmPaste = false
    editing = false
    frozen = nil
    view.allowMouseReporting = true
    dismissKeyboard()
  }
  func stopped(_ error: Error?) {
    #if os(iOS)
      if backgrounded, let failure = error as? LinkError,
        [.lost, .network, .relayNetwork, .relayForward].contains(failure) {
        suspendSession()
        return
      }
    #endif
    resetTools()
    timer?.cancel()
    if editing { editing = false }
    if let e = error as? LinkError, let delay = retry.next(for: e), !needsPassword {
      stage = .retry(delay)
      timer = Task { [weak self] in
        try? await Task.sleep(for: .seconds(delay))
        if !Task.isCancelled { self?.connect() }
      }
    } else if let error {
      challenge = error as? TrustRequest
      stage = .failure(error.localizedDescription)
        if let reason = error as? LinkError,
          reason == .authentication || reason == .relayAuthentication { showPairing = true }
    } else {
      stage = .ended
    }
  }

  func connect(password: String? = nil) {
    guard let profile = selected else {
      stage = .idle
      showPairing = true
      return
    }
    challenge = nil
    generation = UUID()
    let token = generation
    timer?.cancel()
    runner?.cancel()
    resumeAfterPause = false
    showPairing = false
    editing = false
    stage = .connecting
    currentRoute = nil
    resetTools()
    connection?.close()
    connection = nil
    resizing?.cancel()
    #if os(iOS)
      displayMode = DeckDisplayMode()
      browsing = true
      applyDisplayMode()
    #endif
    view.resetToInitialState()
    view.nativeBackgroundColor = .init(red: 0.047, green: 0.065, blue: 0.082, alpha: 1)
    view.nativeForegroundColor = .init(red: 0.89, green: 0.92, blue: 0.93, alpha: 1)
    runner = Task { [weak self] in
      // Let SwiftUI lay out the actual grid before sending the first PTY request.
      try? await Task.sleep(for: .milliseconds(120))
      guard let self, !Task.isCancelled, self.generation == token else { return }
      self.dimensions = self.view.terminalDimensions
      self.needsPassword = password != nil
      do {
        let key = try Login.deviceKey()
        self.key = key
        #if DEBUG
          // Wired development pairing can read this public line via devicectl.
          if let text = key.publicKey, let cache = FileManager.default.urls(
            for: .cachesDirectory, in: .userDomainMask).first {
            try? Data((text + "\n").utf8).write(
              to: cache.appendingPathComponent("DeckTerm.pub"), options: .atomic)
          }
        #endif
        let pipe = try await Connection.connect(
          profile: profile, device: key, login: password.map(Login.password) ?? key,
          cols: self.dimensions.cols, rows: self.dimensions.rows)
        guard token == self.generation, !Task.isCancelled else {
          pipe.close()
          return
        }
        self.currentRoute = pipe.route
        self.connection = pipe
        pipe.resize(cols: self.dimensions.cols, rows: self.dimensions.rows)
        self.connected()
        #if os(macOS)
          self.restoreKeyboard()
        #endif
        defer { pipe.close() }
        for try await bytes in pipe.output {
          guard token == self.generation, !Task.isCancelled else { return }
          #if os(iOS)
            self.receive(bytes)
          #else
            self.view.feed(byteArray: bytes[...])
          #endif
        }
        if token == self.generation {
          self.connection = nil
          self.stopped(nil)
        }
      } catch {
        guard token == self.generation, !Task.isCancelled else { return }
        self.connection = nil
        self.stopped(error)
      }
    }
  }
  func pause() {
    #if os(iOS)
      guard !backgrounded else { return }
      backgrounded = true
      guard active else { suspendSession(); return }
      backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Close DeckTerm SSH") {
        [weak self] in
        Task { @MainActor in
          guard let self, self.backgrounded else { return }
          self.suspendSession()
        }
      }
      guard backgroundTask != .invalid else { suspendSession(); return }
      grace = Task { @MainActor [weak self] in
        try? await Task.sleep(for: .seconds(15))
        guard !Task.isCancelled, let self, self.backgrounded else { return }
        self.suspendSession()
      }
    #endif
  }

  #if os(iOS)
    private func endGrace() {
      grace?.cancel()
      grace = nil
      if backgroundTask != .invalid {
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
      }
    }
    private func suspendSession() {
      defer { endGrace() }
      guard stage != .paused else { return }
      switch stage {
      case .online, .connecting, .retry: resumeAfterPause = true
      default: resumeAfterPause = false
      }
      if resumeAfterPause {
        stage = .paused
        resetTools()
        generation = UUID()
        runner?.cancel()
        timer?.cancel()
        resizing?.cancel()
        connection?.close()
        connection = nil
        editing = false
      }
    }
  #endif
  func resume() {
    #if os(iOS)
      backgrounded = false
      endGrace()
    #endif
    if resumeAfterPause {
      if needsPassword {
        showPairing = true
        stage = .failure("请重新输入本次登录密码。")
        resumeAfterPause = false
      } else {
        reconnect()
      }
    }
  }
  func stop() {
    #if os(iOS)
      endGrace()
      backgrounded = false
    #endif
    timer?.cancel()
    runner?.cancel()
    generation = UUID()
    stage = .ended
    started = false
    resetTools()
    resizing?.cancel()
    connection?.close()
    connection = nil
  }
}

  extension Session: TerminalViewDelegate {
    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
      resizing?.cancel()
      resizing = Task { [weak self] in
        try? await Task.sleep(for: .milliseconds(65))
        guard let self, !Task.isCancelled else { return }
        let live = self.view.terminalDimensions
        self.dimensions = live
        self.connection?.resize(cols: live.cols, rows: live.rows)
      }
    }
    func send(source: TerminalView, data: ArraySlice<UInt8>) {
      guard active else { return }
      connection?.send(Array(data))
    }
    func scrolled(source: TerminalView, position: Double) {}
    func setTerminalTitle(source: TerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
    func clipboardCopy(source: TerminalView, content: Data) {}
    func clipboardRead(source: TerminalView) -> Data? { nil }
    func requestOpenLink(source: TerminalView, request: TerminalLinkRequest) {}
  }

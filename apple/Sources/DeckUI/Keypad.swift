import DeckKit
import SwiftUI

enum PadKey: String, CaseIterable, Identifiable {
  case esc = "Esc"
  case tab = "Tab"
  case left = "左"
  case up = "上"
  case down = "下"
  case right = "右"
  case enter = "回车"
  case space = "空格"
  case back = "⌃Q"
  case interrupt = "Ctrl C"
  case pageUp = "PgUp"
  case pageDown = "PgDn"
  var id: String { rawValue }
  var repeatable: Bool { [.left, .up, .down, .right, .pageUp, .pageDown].contains(self) }
  var symbol: String? {
    switch self {
    case .left: return "arrow.left"
    case .right: return "arrow.right"
    case .up: return "arrow.up"
    case .down: return "arrow.down"
    case .enter: return "return"
    case .tab: return nil
    default: return nil
    }
  }
  var hint: String {
    switch self {
    case .back: return "Ctrl Q，分离 Agent Deck 会话"
    case .interrupt: return "Ctrl C，中断当前操作"
    case .tab: return "Tab，切换焦点"
    case .pageDown: return "向下翻页"
    case .pageUp: return "向上翻页"
    default: return rawValue
    }
  }
}

struct Keypad: View {
  @Bindable var session: Session
  let width: CGFloat
  @Binding var help: Bool
  let sideRows: [[StripKey]]
  private var keys: [StripKey] {
    #if os(iOS)
      if !sideRows.isEmpty { return sideRows.flatMap { $0 } }
      if session.phoneList { return StripKey.listLayout(width: width, typing: session.keyboard) }
      return StripKey.layout(width: width, typing: session.keyboard, mobile: true)
    #else
      StripKey.layout(width: width, typing: false, mobile: false)
    #endif
  }
  var body: some View {
    if sideRows.isEmpty {
      strip
    } else {
      VStack(spacing: 4) {
        ForEach(sideRows.indices, id: \.self) { i in
          HStack(spacing: 4) {
            ForEach(sideRows[i], id: \.self) { entry in
              cell(entry).frame(width: 44, height: 44)
            }
          }
        }
      }.padding(.horizontal, 5)
    }
  }

  private var strip: some View {
    let gap = StripKey.spacing(width)
    let size = min(68, floor((width - 10 + gap) / CGFloat(max(1, keys.count)) - gap))
    return HStack(spacing: gap) {
      ForEach(keys, id: \.self) { entry in
        cell(entry).frame(width: max(44, size), height: 44)
      }
    }.frame(maxWidth: .infinity).padding(.vertical, 5)
  }
  @ViewBuilder private func cell(_ entry: StripKey) -> some View {
    switch entry {
    case .escape: key(.esc)
    case .tab: key(.tab)
    case .up: key(.up)
    case .down: key(.down)
    case .left: key(.left)
    case .right: key(.right)
    case .back: key(.back)
    case .enter: key(.enter)
    case .pageUp: key(.pageUp)
    case .pageDown: key(.pageDown)
    case .search:
      #if os(iOS)
        ToolButton("magnifyingglass", "搜索会话") { session.searchList() }
      #else
        EmptyView()
      #endif
    case .copy: ToolButton("character.cursor.ibeam", "选取文字") { session.beginCopy() }
    case .paste:
      #if os(iOS)
        PasteButton(payloadType: String.self) { values in
          if let value = values.first { session.acceptPaste(value) }
        }.labelStyle(.iconOnly).buttonStyle(.plain).controlSize(.large)
          .frame(minWidth: 44, minHeight: 44).accessibilityLabel("粘贴到草稿")
      #else
        ToolButton("doc.on.clipboard", "粘贴到草稿") { session.readPasteboard() }
      #endif
    case .draft:
      ToolButton("square.and.pencil", "编辑文字") { session.openEditor() }
        .foregroundStyle(session.draft.isEmpty ? Palette.paper : Palette.mint)
    case .keyboard:
      ToolButton(
        session.keyboard ? "keyboard.chevron.compact.down" : "keyboard",
        session.keyboard ? "收起键盘" : "键盘"
      ) {
        session.toggleKeyboard()
      }.foregroundStyle(Palette.mint)
    case .ctrl:
      Menu {
        combinations
      } label: {
        Text("Ctrl").font(.system(size: 14, weight: .medium)).frame(minWidth: 44, minHeight: 44)
          .contentShape(Rectangle())
      }.menuIndicator(.hidden).fixedSize()
    case .more:
      Menu {
        #if os(iOS)
          if session.phoneList {
            if !keys.contains(.search) { Button("搜索会话") { session.searchList() } }
            Button(session.previewRequested ? "隐藏预览" : "恢复原生预览布局") {
              session.togglePreview()
            }
          }
        #endif
        Button("选取文字") { session.beginCopy() }
        Button("粘贴到草稿") { session.readPasteboard() }
        Button(session.draft.isEmpty ? "编辑文字" : "继续编辑草稿") { session.openEditor() }
          .keyboardShortcut("e", modifiers: .command)
        Divider()
        if !keys.contains(.back) {
          #if os(iOS)
            if !session.phoneList { Button("分离会话  ⌃Q") { session.press(.back) } }
          #else
            Button("分离会话  ⌃Q") { session.press(.back) }
          #endif
        }
        if !keys.contains(.tab) { Button("Tab") { session.press(.tab) } }
        Menu("Ctrl 组合键") { combinations }
        Menu("移动和翻页") {
          Button("左移") { session.press(.left) }
          Button("右移") { session.press(.right) }
          Button("上移") { session.press(.up) }
          Button("下移") { session.press(.down) }
          Button("向上翻页") { session.press(.pageUp) }
          Button("向下翻页") { session.press(.pageDown) }
          Button("空格") { session.press(.space) }
        }
        Divider()
        Menu("\(session.destinationLabel) · \(session.dimensions.cols)×\(session.dimensions.rows)") {
          Button("放大字号") { session.setSize(session.view.font.pointSize + 1) }
          Button("缩小字号") { session.setSize(session.view.font.pointSize - 1) }
          Button("自动适应") { session.restoreSize() }
          Divider()
          Button("重新连接") { session.reconnect() }
          if session.selected?.hasRelay == true {
            Menu("连接线路 · \(session.preferredRoute.label)") {
              ForEach(Route.allCases, id: \.self) { route in
                Button { session.choose(route) } label: {
                  if session.preferredRoute == route { Label(route.label, systemImage: "checkmark") }
                  else { Text(route.label) }
                }
              }
            }
          }
        }
        Button {
          session.showPairing = true
        } label: { Label("连接设置", systemImage: "server.rack") }
        Button("快捷操作") { help = true }
      } label: {
        Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).frame(
          width: 44, height: 44
        )
        .overlay(alignment: .topTrailing) {
          if !session.draft.isEmpty {
            Circle().fill(Palette.mint).frame(width: 6, height: 6).padding(6)
          }
        }.contentShape(Rectangle())
      }.menuIndicator(.hidden).fixedSize().accessibilityLabel("更多操作")
    }
  }
  @ViewBuilder private var combinations: some View {
    Button("行首  Ctrl A") { session.control(1) }
    Button("行尾  Ctrl E") { session.control(5) }
    Button("删除前一个词  Ctrl W") { session.control(23) }
    Button("删除至行首  Ctrl U") { session.control(21) }
    Button("搜索历史  Ctrl R") { session.control(18) }
    Button("清屏  Ctrl L") { session.control(12) }
    Button("分离会话  Ctrl Q") { session.control(17) }
    Button("中断  Ctrl C", role: .destructive) { session.confirmBreak = true }
  }
  private func key(_ k: PadKey) -> some View {
    KeyButton(key: k) { session.press(k) }
  }
}
struct KeyButton: View {
  let key: PadKey
  let perform: () -> Void
  @Environment(\.isEnabled) private var enabled
  @ViewState private var task: Task<Void, Never>?
  @GestureState private var tracking = false
  @ViewState private var pressed = false
  @ViewState private var outside = false

  private func end() {
    task?.cancel()
    task = nil
    pressed = false
    outside = false
  }
  var body: some View {
    GeometryReader { proxy in
      ZStack {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
          .fill(key == .enter ? Palette.mint : (pressed ? Palette.glow : Palette.key))
        if let symbol = key.symbol {
          Image(systemName: symbol).font(.system(size: 18, weight: .medium))
        } else {
          Text(key.rawValue).font(.system(size: 14, weight: .medium)).minimumScaleFactor(0.75)
            .lineLimit(1)
        }
      }.foregroundStyle(key == .enter ? Palette.bg : Color.white)
        .opacity(pressed ? 0.8 : 1)
        .contentShape(Rectangle())
        .gesture(
          DragGesture(minimumDistance: 0, coordinateSpace: .local).updating($tracking) {
            _, state, _ in state = true
          }.onChanged { touch in
            guard enabled, !outside else { return }
            if !StripKey.inKey(touch.location, size: proxy.size) {
              end()
              outside = true
              return
            }
            if !pressed {
              pressed = true
              if key.repeatable {
                perform()
                task = Task { @MainActor in
                  try? await Task.sleep(for: .milliseconds(390))
                  for _ in 0..<80 {
                    guard !Task.isCancelled, pressed, !outside else { return }
                    perform()
                    try? await Task.sleep(for: .milliseconds(95))
                  }
                }
              }
            }
          }.onEnded { touch in
            if pressed && enabled && !outside && !key.repeatable
              && StripKey.inKey(touch.location, size: proxy.size)
            {
              perform()
            }
            end()
          }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(key.hint).accessibilityAddTraits(.isButton)
        .accessibilityAction { if enabled { perform() } }
        .help(key.hint)
        .onDisappear { end() }
        .onChange(of: tracking) { _, v in if !v { end() } }
        .onChange(of: enabled) { _, v in if !v { end() } }
    }.frame(minWidth: 44, maxWidth: 76, minHeight: 44, maxHeight: 44)
  }
}

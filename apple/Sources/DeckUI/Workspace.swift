import DeckKit
import SwiftUI

import class SwiftTerm.TerminalView

#if os(macOS)
  import AppKit
#else
  import UIKit
#endif

enum Palette {
  static let bg = Color(red: 0.045, green: 0.056, blue: 0.078)
  static let bar = Color(red: 0.074, green: 0.089, blue: 0.116)
  static let key = Color(red: 0.133, green: 0.155, blue: 0.193)
  static let glow = Color(red: 0.15, green: 0.27, blue: 0.28)
  static let mint = Color(red: 0.42, green: 0.89, blue: 0.77)
  static let gray = Color(red: 0.64, green: 0.69, blue: 0.76)
  static let line = Color.white.opacity(0.095)
  static let paper = Color(red: 0.94, green: 0.95, blue: 0.97)
}

struct ToolButton: View {
  let symbol: String
  let title: String
  let showTitle: Bool
  let action: () -> Void
  init(_ symbol: String, _ title: String, showTitle: Bool = false, action: @escaping () -> Void) {
    self.symbol = symbol
    self.title = title
    self.showTitle = showTitle
    self.action = action
  }
  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: symbol).font(.system(size: 17, weight: .medium))
        if showTitle { Text(title).font(.system(size: 14, weight: .medium)).lineLimit(1) }
      }.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
    }.accessibilityLabel(title).help(title)
  }
}

@MainActor public struct DeckRoot: View {
  @ViewState private var session = Session()
  @Environment(\.scenePhase) private var phase
  @ViewState private var help = false
  public init() {}
  public var body: some View {
    GeometryReader { geometry in
      DeckViewport(session: session, width: geometry.size.width,
                   height: geometry.size.height, help: $help)
    }
    .foregroundStyle(Palette.paper).background(Palette.bar.ignoresSafeArea())
    .preferredColorScheme(.dark).tint(Palette.mint).buttonStyle(.plain)
    .accessibilityHidden(session.showPairing)
    .sheet(isPresented: $session.showPairing) { Pairing(session: session) }
    .sheet(isPresented: $help) { Help() }
    .confirmationDialog(
      "向当前终端发送 Ctrl+C？", isPresented: $session.confirmBreak, titleVisibility: .visible
    ) {
      Button("中断当前操作", role: .destructive) { session.press(.interrupt) }
    }
    .confirmationDialog("已有未插入的草稿", isPresented: $session.confirmPaste, titleVisibility: .visible) {
      Button("追加到草稿末尾") { session.usePendingPaste(append: true) }
      Button("替换草稿", role: .destructive) { session.usePendingPaste(append: false) }
      Button("取消", role: .cancel) { session.pendingPaste = "" }
    }
    #if os(iOS)
      .overlay { if phase == .background { Palette.bg.ignoresSafeArea() } }
    #endif
    .onChange(of: phase) { _, phase in
      if phase == .background { session.pause() } else if phase == .active { session.resume() }
    }
    .onDisappear { session.stop() }
  }

}

// Observe the session where the stack is built. Geometry can remain constant while
// SSH finishes connecting or a touch changes the toolbar.
@MainActor private struct DeckViewport: View {
  @Bindable var session: Session
  let width: CGFloat
  let height: CGFloat
  @Binding var help: Bool
  private var sideRows: [[StripKey]] {
    #if os(iOS)
      guard session.active, !session.copyMode, !session.editing else { return [] }
      return StripKey.sideRows(width: width, height: height, phone: session.phone, typing: session.keyboard)
    #else
      return []
    #endif
  }

  var body: some View {
    let rows = sideRows
    // Preserve the UIView and its first responder while the keyboard animates.
    let layout = rows.isEmpty ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
    layout {
      ZStack {
        terminal
          .padding(.horizontal, 4).padding(.vertical, 4)
          .allowsHitTesting(
            session.active && !session.copyMode && !session.editing
          )
          .accessibilityHidden(
            session.copyMode || session.editing || !session.active)
        if let frozen = session.frozen {
          FrozenView(session: session, screen: frozen)
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.bg)
        } else if !session.active {
          ScrollView {
            connectionStatus.frame(maxWidth: .infinity)
          }.scrollBounceBehavior(.basedOnSize)
            .defaultScrollAnchor(.center).background(Palette.bg)
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity).clipped().background(Palette.bg)
        .overlay(alignment: .bottom) {
          if !session.toast.isEmpty {
            Text(session.toast).font(.callout.weight(.medium)).padding(.horizontal, 16).padding(
              .vertical, 9
            )
            .background(Palette.key, in: Capsule()).padding(.bottom, 14).allowsHitTesting(false)
          }
        }
      if session.active {
        if rows.isEmpty { Palette.line.frame(height: 1) } else { Palette.line.frame(width: 1) }
        if session.copyMode {
          copyBar
        } else if session.editing {
          Editor(session: session, short: height < 340)
        } else {
          Keypad(session: session, width: width, help: $help, sideRows: rows)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.bar)
    .onAppear { session.start(width: width) }
    .onChange(of: width) { _, value in session.viewport(value) }
  }

  @ViewBuilder private var terminal: some View {
    #if os(iOS)
      TerminalCanvas(session: session, singleColumn: session.singleColumn, preferred: session.fontSize)
    #else
      TerminalCanvas(session: session)
    #endif
  }

  private var copyBar: some View {
    HStack(spacing: 8) {
      Button {
        session.endCopy()
      } label: {
        Text("取消").frame(minWidth: 48, minHeight: 44).contentShape(Rectangle())
      }
      Button {
        session.selectAllText()
      } label: {
        Text("全选").frame(minWidth: 48, minHeight: 44).contentShape(Rectangle())
      }
      Spacer(minLength: 2)
      Text(session.chosenText.map { "已选 \($0.count) 字" } ?? "双击选词")
        .font(.system(size: 13)).foregroundStyle(Palette.gray).lineLimit(1).minimumScaleFactor(0.75)
      Button {
        session.copySelection()
      } label: {
        Text(session.selection.length > 0 ? "复制" : "复制整屏")
          .font(.system(size: 15, weight: .semibold)).padding(.horizontal, 14).frame(height: 44)
          .foregroundStyle(Palette.bg).background(
            Palette.mint, in: RoundedRectangle(cornerRadius: 10))
      }
    }.frame(maxWidth: 700).padding(.horizontal, 10).padding(.vertical, 5)
  }
  @ViewBuilder private var connectionStatus: some View {
    VStack(spacing: 15) {
      switch session.stage {
      case .idle: Text("连接 Agent Deck").font(.headline)
      case .connecting, .retry:
        ProgressView().tint(Palette.mint)
        Text(session.stage == .connecting ? "正在连接 " + session.destinationLabel : session.stage.label)
          .font(.headline)
      case .failure(let detail):
        Text(detail).multilineTextAlignment(.center).font(.callout).foregroundStyle(Palette.gray)
        if let q = session.challenge {
          Text(q.host.endpoint).font(.callout.monospaced()).lineLimit(2)
          Text(q.fingerprint).font(.caption.monospaced()).textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
          Text("请与主机所有者核对。确认后才会登录。").font(.caption)
          Button("指纹一致，信任并连接") { session.confirmHost() }
            .buttonStyle(.borderedProminent).foregroundStyle(Palette.bg).controlSize(.large)
        }
      case .ended: Text("已退出 Agent Deck").font(.headline)
      case .paused: Text("SSH 已暂停").font(.headline)
      case .online: EmptyView()
      }
      if session.selected != nil && session.stage != .connecting && session.challenge == nil {
        Button("连接 " + session.destinationLabel) { session.reconnect() }
          .buttonStyle(.borderedProminent).foregroundStyle(Palette.bg).controlSize(.large)
      }
      Button {
        switch session.stage {
        case .connecting, .retry: session.disconnect()
        default: break
        }
        session.showPairing = true
      } label: { Label("连接设置", systemImage: "server.rack").frame(minHeight: 44) }
    }.padding(22).frame(maxWidth: 340).background(
      Palette.bar.opacity(0.97), in: RoundedRectangle(cornerRadius: 22))
  }
}

#if os(iOS)
  private struct TerminalCanvas: UIViewRepresentable {
    let session: Session
    let singleColumn: Bool
    let preferred: CGFloat
    func makeUIView(context: Context) -> TerminalView { session.view }
    func updateUIView(_ view: TerminalView, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: TerminalView, context: Context)
      -> CGSize?
    {
      var size = proposal.replacingUnspecifiedDimensions()
      if singleColumn { size.width = uiView.deckListWidth(in: size, preferred: preferred) }
      return size
    }
  }
#else
  private struct TerminalCanvas: NSViewRepresentable {
    let session: Session
    func makeNSView(context: Context) -> TerminalView { session.view }
    func updateNSView(_ view: TerminalView, context: Context) {}
  }
#endif

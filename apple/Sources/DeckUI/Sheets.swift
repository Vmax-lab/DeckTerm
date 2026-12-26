import DeckKit
import SwiftUI

#if os(iOS)
  import UIKit
#else
  import AppKit
#endif

struct Editor: View {
  @Bindable var session: Session
  let short: Bool
  @FocusState private var focused: Bool
  @ViewState private var composing = false
  var body: some View {
    VStack(spacing: 4) {
      HStack(spacing: 10) {
        Button {
          session.closeEditor()
        } label: {
          Text("收起").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        if !short { Text("本地草稿").font(.subheadline.weight(.semibold)) }
        Spacer(minLength: 0)
        Text("\(session.draft.count) 字").font(.caption).foregroundStyle(Palette.gray)
        ToolButton("doc.on.clipboard", "粘贴") { session.readPasteboard() }
        Button {
          session.insert()
        } label: {
          Text("插入").font(.system(size: 15, weight: .semibold)).frame(width: 62, height: 36)
            .background(Palette.mint, in: RoundedRectangle(cornerRadius: 10)).foregroundStyle(
              Palette.bg
            )
            .frame(minHeight: 44).contentShape(Rectangle())
        }.disabled(composing || session.draft.isEmpty || !session.active)
          .opacity(composing || session.draft.isEmpty ? 0.48 : 1).keyboardShortcut(
            .return, modifiers: .command)
      }
      #if os(iOS)
        PlainInput(text: $session.draft, composing: $composing)
          .padding(.horizontal, 6)
          .background(Palette.bg, in: RoundedRectangle(cornerRadius: 12))
          .frame(height: short ? 46 : 90)
          .accessibilityLabel("编辑要插入的文字")
      #else
        TextEditor(text: $session.draft).font(.system(size: 17))
          .scrollContentBackground(.hidden).padding(.horizontal, 6).padding(.vertical, 3)
          .focused($focused)
          .background(Palette.bg, in: RoundedRectangle(cornerRadius: 12))
          .frame(height: short ? 46 : 90)
          .autocorrectionDisabled()
          .accessibilityLabel("编辑要插入的文字")
      #endif
      if !short || !session.message.isEmpty {
        Text(session.message.isEmpty ? "插入不会发送回车，收起会保留草稿。" : session.message)
          .font(.footnote).foregroundStyle(session.message.isEmpty ? Palette.gray : Color.orange)
          .frame(maxWidth: .infinity, alignment: .leading).fixedSize(
            horizontal: false, vertical: true)
      }
    }.padding(.horizontal, 14).padding(.bottom, short ? 3 : 10).frame(maxWidth: 900)
      .onAppear { focused = true }
      .onChange(of: session.draft) { _, _ in session.message = "" }
  }
}

// The system text view owns selection handles, magnification, copy and
// accessibility. The content is a local snapshot, never an editable PTY.
#if os(iOS)
  // Preserve shell syntax while keeping the native IME, dictation, cursor,
  // undo, and text-editing menu. Never overwrite a marked composition.
  private struct PlainInput: UIViewRepresentable {
    @Binding var text: String
    @Binding var composing: Bool
    @MainActor final class Coordinator: NSObject, UITextViewDelegate {
      var binding: Binding<String>
      var composing: Binding<Bool>
      init(_ binding: Binding<String>, _ composing: Binding<Bool>) {
        self.binding = binding
        self.composing = composing
      }
      func textViewDidChange(_ textView: UITextView) {
        composing.wrappedValue = textView.markedTextRange != nil
        if textView.markedTextRange == nil { binding.wrappedValue = textView.text }
      }
      func textViewDidEndEditing(_ textView: UITextView) {
        composing.wrappedValue = false
        if textView.markedTextRange == nil && textView.text != binding.wrappedValue
          && !binding.wrappedValue.isEmpty
        {
          binding.wrappedValue = textView.text
        }
      }
    }
    func makeCoordinator() -> Coordinator { Coordinator($text, $composing) }
    func makeUIView(context: Context) -> UITextView {
      let input = UITextView()
      input.accessibilityIdentifier = "deck.draft"
      input.accessibilityLabel = "编辑要插入的文字"
      input.backgroundColor = .clear
      input.font = .systemFont(ofSize: 17)
      input.textColor = .white
      input.autocapitalizationType = .none
      input.autocorrectionType = .no
      input.spellCheckingType = .no
      input.smartQuotesType = .no
      input.smartDashesType = .no
      input.smartInsertDeleteType = .no
      input.keyboardAppearance = .dark
      input.text = text
      input.selectedRange = NSRange(location: text.utf16.count, length: 0)
      input.delegate = context.coordinator
      DispatchQueue.main.async { [weak input] in
        guard let input, input.window != nil else { return }
        input.becomeFirstResponder()
        input.scrollRangeToVisible(input.selectedRange)
      }
      return input
    }
    func updateUIView(_ input: UITextView, context: Context) {
      context.coordinator.binding = $text
      guard input.markedTextRange == nil, input.text != text else { return }
      input.text = text
      input.selectedRange = NSRange(location: text.utf16.count, length: 0)
      input.scrollRangeToVisible(input.selectedRange)
    }
  }

  struct FrozenView: UIViewRepresentable {
    @Bindable var session: Session
    let screen: FrozenScreen
    @MainActor final class Coordinator: NSObject, UITextViewDelegate {
      weak var session: Session?
      var setting = false
      func textViewDidChangeSelection(_ textView: UITextView) {
        guard !setting, let session, session.copyMode else { return }
        session.selection = textView.selectedRange
      }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> UITextView {
      let view = UITextView()
      view.isEditable = false
      view.isSelectable = true
      view.alwaysBounceVertical = true
      view.backgroundColor = .clear
      view.textColor = .white
      view.font = .monospacedSystemFont(
        ofSize: max(15, session.view.font.pointSize), weight: .regular)
      view.textContainerInset = UIEdgeInsets(top: 14, left: 10, bottom: 16, right: 10)
      view.textContainer.lineBreakMode = .byCharWrapping
      view.text = screen.text
      view.accessibilityLabel = "已暂停滚动的终端文字"
      context.coordinator.session = session
      view.delegate = context.coordinator
      return view
    }
    func updateUIView(_ view: UITextView, context: Context) {
      let range = session.selection
      guard range != view.selectedRange, NSMaxRange(range) <= screen.text.utf16.count else {
        return
      }
      context.coordinator.setting = true
      view.selectedRange = range
      if range.length > 0 { view.scrollRangeToVisible(range) }
      context.coordinator.setting = false
    }
  }
#else
  struct FrozenView: NSViewRepresentable {
    @Bindable var session: Session
    let screen: FrozenScreen
    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
      weak var session: Session?
      var setting = false
      func textViewDidChangeSelection(_ notification: Notification) {
        guard !setting, let view = notification.object as? NSTextView, let session, session.copyMode
        else { return }
        session.selection = view.selectedRange()
      }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSScrollView {
      let scroll = NSTextView.scrollableTextView()
      scroll.drawsBackground = false
      let view = scroll.documentView as! NSTextView
      view.isEditable = false
      view.isSelectable = true
      view.isRichText = false
      view.drawsBackground = false
      view.string = screen.text
      view.font = .monospacedSystemFont(
        ofSize: max(14, session.view.font.pointSize), weight: .regular)
      view.textColor = .white
      view.textContainerInset = NSSize(width: 12, height: 14)
      view.selectedTextAttributes = [
        .backgroundColor: NSColor(Palette.glow), .foregroundColor: NSColor.white,
      ]
      view.delegate = context.coordinator
      context.coordinator.session = session
      DispatchQueue.main.async { [weak view] in
        if let view { view.window?.makeFirstResponder(view) }
      }
      return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
      let range = session.selection
      guard let view = scroll.documentView as? NSTextView, range != view.selectedRange(),
        NSMaxRange(range) <= screen.text.utf16.count
      else { return }
      context.coordinator.setting = true
      view.setSelectedRange(range)
      if range.length > 0 { view.scrollRangeToVisible(range) }
      context.coordinator.setting = false
    }
  }
#endif

struct Help: View {
  @Environment(\.dismiss) private var dismiss
  var body: some View {
    NavigationStack {
      List {
        Section("终端") {
          Text("单击选中，双击进入。方向键支持长按。会话内点 ⌃Q 发送 Ctrl+Q 返回列表。")
          #if os(iOS)
            if UIDevice.current.userInterfaceIdiom == .phone {
              Text("列表默认隐藏预览，点放大镜搜索，点回车进入。会话恢复全宽，⌃Q 返回列表。列表和会话分别记住字号。")
            }
            Text("双指轻点开关键盘，捏合调整字号。长按松手选中一行。程序支持鼠标时，长按再拖动可精确点选，拖出取消。")
          #endif
        }
        Section("文字") {
          Text("选取时画面固定，终端继续接收输出。双击选词、拖动调整，或直接复制整屏。")
          Text("粘贴先打开本地草稿。请确认当前程序正等你输入，再点插入。按回车提交。")
          Text("更多菜单里有 Tab、翻页、Ctrl 组合键和字号。外接键盘按 ⌘E 编辑，⌘V 粘贴，⌘回车插入草稿。")
        }
      }.navigationTitle("快捷操作")
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
    }
    #if os(macOS)
      .frame(width: 510, height: 370)
    #endif
  }
}

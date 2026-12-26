import DeckKit
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
  import UIKit
#else
  import AppKit
#endif

/// All server configuration lives in a native sheet. The PTY remains the only working surface.
struct Pairing: View {
  @Bindable var session: Session
  @Environment(\.dismiss) private var dismiss
  @ViewState private var editing: SSHProfile?
  @ViewState private var removing: SSHProfile?
  @ViewState private var password = ""
  @ViewState private var importFile = false
  @ViewState private var problem = ""
  @ViewState private var initialized = false

  var body: some View {
    NavigationStack {
      Group {
        if let value = editing {
          ProfileEditor(session: session, value: value, finish: { editing = nil },
                        importAction: { importFile = true })
          .id(value.id)
        } else { hosts }
      }
      .navigationTitle(editing == nil ? "连接设置" : (existing ? "编辑主机" : "添加主机"))
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(editing == nil ? "完成" : "取消") {
            if editing != nil && !session.book.items.isEmpty { editing = nil }
            else { dismiss() }
          }
        }
        if editing == nil {
          ToolbarItem(placement: .primaryAction) {
            Button { password = ""; editing = SSHProfile() }
              label: { Label("添加主机", systemImage: "plus") }
              .accessibilityLabel("添加主机")
          }
        }
      }
    }
    .onAppear {
      if initialized { return }
      initialized = true
      if session.book.items.isEmpty { editing = SSHProfile() }
    }
    .onDisappear { password = "" }
    .fileImporter(isPresented: $importFile, allowedContentTypes: [.json]) { result in
      do {
        let url = try result.get()
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let value = try SSHProfile.imported(try file.read(upToCount: 16385) ?? Data())
        password = ""
        editing = value
      } catch { problem = error.localizedDescription }
    }
    .alert("无法导入", isPresented: Binding(get: { !problem.isEmpty },
      set: { if !$0 { problem = "" } })) { Button("知道了") { problem = "" } }
      message: { Text(problem) }
    .confirmationDialog("移除这台主机？", isPresented: Binding(get: { removing != nil },
        set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { host in
      Button("移除 " + host.title, role: .destructive) {
        password = ""
        session.deleteProfile(host.id)
        if session.book.items.isEmpty { editing = SSHProfile() }
      }
      Button("取消", role: .cancel) {}
    } message: { _ in Text("只移除本机配置和草稿。服务器上的公钥授权需要单独撤销。") }
    #if os(macOS)
      .frame(minWidth: 490, idealWidth: 550, minHeight: 520, idealHeight: 640)
    #endif
  }

  private var existing: Bool { session.book.items.contains { $0.id == editing?.id } }

  private func hostRow(_ h: SSHProfile) -> some View {
    let detail = h.host.endpoint + " · " + h.route.label
    return HStack(spacing: 8) {
      Button {
        password = ""
        if session.active && session.book.selected == h.id { dismiss() }
        else { session.openProfile(h.id) }
      } label: {
        HStack {
          Image(systemName: session.active && h.id == session.book.selected
              ? "checkmark.circle.fill" : "server.rack")
            .foregroundStyle(Palette.mint)
          VStack(alignment: .leading, spacing: 4) {
            HStack {
              Text(h.title).font(.headline).lineLimit(1)
              if session.book.startup == h.id {
                Text("启动时连接").font(.caption2).foregroundStyle(.secondary)
              }
            }
            Text(detail)
              .font(.caption).foregroundStyle(.secondary).lineLimit(2)
          }
          Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
      }.buttonStyle(.borderless).accessibilityLabel("连接 " + h.title)
        .accessibilityValue(Text(detail))
        .accessibilityIdentifier("saved." + h.title)
      Menu {
        Button("编辑连接") { password = ""; editing = h }
        Button(session.book.startup == h.id ? "取消启动时连接" : "启动时连接此主机") {
          do { try session.save(h, auto: session.book.startup != h.id, start: false) }
          catch { problem = error.localizedDescription }
        }
        Button("移除主机", role: .destructive) { removing = h }
      } label: { Image(systemName: "ellipsis.circle").frame(width: 44, height: 44) }
        .menuIndicator(.hidden).buttonStyle(.borderless).fixedSize().accessibilityLabel("管理 " + h.title)
    }
  }

  private var hosts: some View {
    Form {
      if case .failure(let reason) = session.stage {
        Section { Text(reason).font(.callout).foregroundStyle(.orange) }
      }
      Section("我的主机") {
        ForEach(session.book.items) { h in
          hostRow(h)
        }
        Button { importFile = true } label: { Label("导入连接配置", systemImage: "square.and.arrow.down") }
      }
      DeviceKey(session: session)
      if let current = session.selected {
        Section("仅本次使用密码 · " + current.title) {
          SecureField("目标主机的 SSH 密码", text: $password)
          Button("用密码连接") {
            let input = password
            password = ""
            session.connect(password: input)
          }.disabled(password.isEmpty || current.host.fingerprint.isEmpty)
          Text(current.host.fingerprint.isEmpty
            ? "请先点选主机并核对指纹，再使用密码。"
            : "不保存密码。跳板机始终只使用本机密钥。")
            .font(.caption).foregroundStyle(.secondary)
        }
      }
      if session.active {
        Section {
          Button("断开当前连接", role: .destructive) {
            session.disconnect()
            dismiss()
          }
        }
      }
    }.formStyle(.grouped)
  }
}

private struct ProfileEditor: View {
  let session: Session
  @ViewState private var value: SSHProfile
  @ViewState private var startAutomatically: Bool
  @ViewState private var port: String
  @ViewState private var jumpPort: String
  @ViewState private var keepRelay = true
  @ViewState private var problem = ""
  @ViewState private var showPins: Bool
  private let original: SSHProfile
  let finish: () -> Void
  let importAction: () -> Void

  init(session: Session, value: SSHProfile, finish: @escaping () -> Void,
       importAction: @escaping () -> Void) {
    self.session = session
    original = value
    self.finish = finish
    self.importAction = importAction
    _value = ViewState(initialValue: value)
    // Show the default as a placeholder so a tap anywhere can start a new port.
    _port = ViewState(initialValue: value.host.port == 22 ? "" : String(value.host.port))
    _jumpPort = ViewState(initialValue: value.relay.port == 22 ? "" : String(value.relay.port))
    _startAutomatically = ViewState(initialValue: session.book.startup == value.id)
    _showPins = ViewState(initialValue: !session.book.items.contains { $0.id == value.id }
      && (!value.host.fingerprint.isEmpty || !value.relay.fingerprint.isEmpty))
  }

  var body: some View {
    Form {
      Section("目标主机") {
        field("名称（选填）", $value.name)
        field("主机名或 IP 地址", $value.host.address)
        field("SSH 用户名", $value.host.user)
        portField("端口", $port)
      }
      Section {
        Picker("连接方式", selection: $value.route) {
          ForEach(Route.allCases, id: \.self) { Text($0.label).tag($0) }
        }.pickerStyle(.segmented)
        Text(explanation).font(.caption).foregroundStyle(.secondary)
        Toggle("启动时连接此主机", isOn: $startAutomatically)
      }
      if value.route != .direct {
        Section("SSH 跳板") {
          field("跳板机地址", $value.relay.address)
          field("跳板机用户名", $value.relay.user)
          portField("跳板机端口", $jumpPort)
          field("从跳板访问的目标地址（选填）", $value.relayTarget)
          Text("留空使用上面的目标地址。跳板账号需允许转到目标主机，登录只用本机密钥。")
            .font(.caption).foregroundStyle(.secondary)
        }
      } else if original.hasRelay {
        Section {
          Toggle("保留跳板设置", isOn: $keepRelay)
          Text(keepRelay ? "直连时不会经过 " + value.relay.address + "。可以在终端菜单里切回跳板。"
               : "保存后将移除此主机的跳板地址、账号和指纹。")
            .font(.caption).foregroundStyle(.secondary)
        }
      }
      Section {
        if changedPinnedEndpoint {
          Text("地址或端口已改动，仍会校验原指纹。如果换了机器，请先核对并更新指纹。")
            .font(.caption).foregroundStyle(.orange)
        }
        DisclosureGroup("主机指纹", isExpanded: $showPins) {
          field("目标 SHA256 指纹", $value.host.fingerprint)
          if value.route != .direct { field("跳板 SHA256 指纹", $value.relay.fingerprint) }
          Text("可留空，首次连接时核对。已有指纹发生变化时，请先向管理员确认。")
            .font(.caption).foregroundStyle(.secondary)
        }
        DeviceKeyLine(session: session)
      }
      Section {
        if !problem.isEmpty { Text(problem).foregroundStyle(.orange) }
        Button("保存并连接") { save(start: true) }
          .frame(maxWidth: .infinity, minHeight: 44).buttonStyle(.borderedProminent)
          .foregroundStyle(Palette.bg)
        Button("仅保存") { save(start: false) }.frame(minHeight: 40)
        if session.book.items.isEmpty {
          Button { importAction() } label: { Label("导入连接配置", systemImage: "square.and.arrow.down") }
        }
      }
    }.formStyle(.grouped)
    #if os(iOS)
      .scrollDismissesKeyboard(.interactively)
      .textInputAutocapitalization(.never)
      .autocorrectionDisabled()
    #endif
  }

  private var changedPinnedEndpoint: Bool {
    func changed(_ before: DeckKit.Host, _ after: DeckKit.Host, _ port: String) -> Bool {
      !before.fingerprint.isEmpty && before.fingerprint == after.fingerprint &&
        (before.address != after.address || before.port != portNumber(port))
    }
    return changed(original.host, value.host, port) ||
      (value.route != .direct && changed(original.relay, value.relay, jumpPort))
  }

  private var explanation: String {
    switch value.route {
    case .direct: return "使用局域网地址、可达的域名或已接入的 Tailscale 地址。"
    case .relay: return "通过指定的 SSH 跳板机连接目标主机。"
    case .automatic: return "先直连，网络不通时再走跳板。认证失败不会自动换线路。"
    }
  }
  private func field(_ title: String, _ text: Binding<String>) -> some View {
    TextField(title, text: text).accessibilityLabel(title).accessibilityIdentifier(title)
  }
  private func portNumber(_ text: String) -> Int {
    let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return value.isEmpty ? 22 : (Int(value) ?? 0)
  }
  private func portField(_ title: String, _ text: Binding<String>) -> some View {
    HStack {
      Text(title)
      Spacer()
      TextField("22", text: text)
        #if os(iOS)
          .keyboardType(.numberPad)
        #endif
        .multilineTextAlignment(.trailing).frame(width: 90)
        .accessibilityLabel(title).accessibilityIdentifier(title)
        .accessibilityHint("留空使用 22")
    }
  }
  private func save(start: Bool) {
    var updated = value
    updated.host.port = portNumber(port)
    if value.route != .direct || (original.hasRelay && keepRelay) {
      updated.relay.port = portNumber(jumpPort)
    }
    else { updated.relay = DeckKit.Host(); updated.relayTarget = "" }
    do {
      try session.save(updated, auto: startAutomatically, start: start)
      if !start { finish() }
    } catch { problem = error.localizedDescription }
  }
}

private struct DeviceKey: View {
  let session: Session
  var body: some View { Section { DeviceKeyLine(session: session) } }
}

private struct DeviceKeyLine: View {
  let session: Session
  @ViewState private var open = false
  @ViewState private var copied = false
  var body: some View {
    DisclosureGroup("本机公钥", isExpanded: $open) {
      if session.publicKey.isEmpty {
        Text(session.keyError.isEmpty ? "正在准备公钥…" : session.keyError)
      } else {
        Text(session.publicKey).font(.caption.monospaced()).textSelection(.enabled)
        Text("将这行公钥交给目标主机的管理员授权。使用跳板时也需要跳板账号授权。")
          .font(.caption).foregroundStyle(.secondary)
        Button(copied ? "已复制" : "复制公钥") {
          session.copyText(session.publicKey)
          copied = true
        }.frame(minHeight: 44)
      }
    }.onChange(of: open) { _, expanded in if expanded { session.prepareKey() } }
  }
}

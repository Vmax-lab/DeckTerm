import Foundation

public struct TrustRequest: LocalizedError, Sendable {
  public let host: Host
  public let fingerprint: String
  public internal(set) var isRelay = false
  public var errorDescription: String? { "请先核对" + (isRelay ? "跳板机" : "目标主机") + "指纹。" }
}

public struct SSHProfile: Codable, Equatable, Identifiable, Sendable {
  public var id = UUID()
  public var name = ""
  public var host = Host()
  public var route = Route.direct
  public var relay = Host()
  /// Optional internal address seen by the jump host. Both routes must end at the same key.
  public var relayTarget = ""
  public init() {}
  public var title: String { name.isEmpty ? host.address : name }
  public var hasRelay: Bool { !relay.address.isEmpty }
  public var via: Host {
    var result = host
    if !relayTarget.isEmpty { result.address = relayTarget }
    return result
  }

  public func checked() throws -> Self {
    var value = self
    value.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard value.name.count <= 64, value.name.rangeOfCharacter(from: .controlCharacters) == nil
      else { throw DeckIssue("名称最多 64 个字，请不要换行。") }
    value.host.normalize()
    try value.host.validate()
    value.relay.normalize()
    value.relayTarget = Host.trimAddress(relayTarget)
    if value.route != .direct || value.hasRelay {
      do { try value.relay.validate() }
      catch { throw DeckIssue("请检查跳板机设置。"+error.localizedDescription) }
      guard value.relay.address.lowercased() != value.via.address.lowercased() ||
              value.relay.port != value.via.port else {
        throw DeckIssue("跳板机与目标不能是同一个地址和端口。")
      }
      try value.via.validate()
    } else {
      value.relay = Host()
      value.relayTarget = ""
    }
    return value
  }

  public mutating func trust(_ request: TrustRequest) throws {
    let expected = request.isRelay ? relay : host
    guard expected.fingerprint.isEmpty,
      request.host == (request.isRelay ? relay : host) ||
        (!request.isRelay && hasRelay && request.host == via)
    else { throw DeckIssue("连接信息已改变，请重新连接后核对。") }
    var updated = self
    if request.isRelay { updated.relay.fingerprint = request.fingerprint }
    else { updated.host.fingerprint = request.fingerprint }
    self = try updated.checked()
  }

  // Imported profiles are always new and opened in the editor. Neither a local
  // profile ID nor automatic launch, authentication or commands can be imported.
  public static func imported(_ data: Data) throws -> Self {
    struct ConnectionFile: Decodable {
      var name: String?
      var host: Host
      var route: Route?
      var relay: Host?
      var relayTarget: String?
    }
    guard data.count <= 16384, let file = try? JSONDecoder().decode(ConnectionFile.self, from: data)
    else { throw DeckIssue("请选择 16 KB 以内的 DeckTerm 连接配置文件。") }
    var profile = SSHProfile()
    profile.name = file.name ?? ""
    profile.host = file.host
    profile.relay = file.relay ?? Host()
    profile.route = file.route ?? .direct
    profile.relayTarget = file.relayTarget ?? ""
    return try profile.checked()
  }
}

/// Local to this app installation. Passwords and private keys have no fields here.
public struct ProfileBook: Codable, Equatable {
  public private(set) var items: [SSHProfile] = []
  public private(set) var selected: UUID?
  public private(set) var startup: UUID?
  public var current: SSHProfile? { items.first { $0.id == selected } }
  public var startupProfile: SSHProfile? { items.first { $0.id == startup } }
  public init() {}

  public mutating func put(_ raw: SSHProfile, auto: Bool) throws {
    let profile = try raw.checked()
    if let i = items.firstIndex(where: { $0.id == profile.id }) { items[i] = profile }
    else { items.append(profile) }
    if auto { startup = profile.id }
    else if startup == profile.id { startup = nil }
    if selected == nil { selected = profile.id }
  }
  public mutating func select(_ id: UUID) {
    if items.contains(where: { $0.id == id }) { selected = id }
  }
  public mutating func remove(_ id: UUID) {
    items.removeAll { $0.id == id }
    if selected == id { selected = nil }
    if startup == id { startup = nil }
  }
  private static let key = "DeckTerm.network.v1"
  public static func load(from store: UserDefaults = .standard) -> ProfileBook {
    guard let data = store.data(forKey: key),
      let decoded = try? JSONDecoder().decode(Self.self, from: data) else { return ProfileBook() }
    return decoded
  }
  public func persist(to store: UserDefaults = .standard) {
    guard let data = try? JSONEncoder().encode(self) else { return }
    store.set(data, forKey: Self.key)
  }
}

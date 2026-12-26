import Darwin
import Foundation

public struct DeckIssue: LocalizedError, Sendable {
  public let errorDescription: String?
  public init(_ detail: String) { self.errorDescription = detail }
}

public struct Host: Codable, Equatable, Sendable {
  public var address = ""
  public var user = ""
  public var port = 22
  public var fingerprint = ""
  public init() {}

  public var endpoint: String {
    let name = address.contains(":") ? "[\(address)]" : address
    return "\(user)@\(name):\(port)"
  }

  public mutating func normalize() {
    address = Self.trimAddress(address)
    user = user.trimmingCharacters(in: .whitespacesAndNewlines)
    fingerprint = fingerprint.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  static func trimAddress(_ text: String) -> String {
    var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if result.first == "[", result.last == "]", result.contains(":") {
      result = String(result.dropFirst().dropLast())
    }
    return result
  }

  static func validAddress(_ value: String) -> Bool {
    guard !value.isEmpty, value.utf8.count <= 253, !value.hasPrefix("-"),
      !value.contains(where: { $0.isWhitespace }),
      value.unicodeScalars.allSatisfy({
        CharacterSet.alphanumerics.contains($0) || ".-_:%".unicodeScalars.contains($0)
      }) else { return false }
    if value.contains(":") {
      let parts = value.split(separator: "%", omittingEmptySubsequences: false)
      guard let ip = parts.first, parts.count <= 2, !parts.contains(where: { $0.isEmpty }) else { return false }
      var parsed = in6_addr()
      return inet_pton(AF_INET6, String(ip), &parsed) == 1
    }
    if value.contains("%") { return false }
    if value.allSatisfy({ $0.isNumber || $0 == "." }) {
      var parsed = in_addr()
      return inet_pton(AF_INET, value, &parsed) == 1
    }
    return !value.hasPrefix(".") && !value.contains("..")
  }

  public func validate() throws {
    guard Self.validAddress(address) else {
      throw DeckIssue("请填写 IP 地址或主机名，端口单独填写。")
    }
    guard (1...65535).contains(port) else { throw DeckIssue("SSH 端口应在 1 到 65535 之间。") }
    guard !user.isEmpty, user.utf8.count <= 128,
          !user.contains(where: { $0.isWhitespace || $0 == "@" }),
          user.rangeOfCharacter(from: .controlCharacters) == nil else {
      throw DeckIssue("请单独填写 SSH 用户名。")
    }
    guard fingerprint.isEmpty || (fingerprint.hasPrefix("SHA256:") &&
        fingerprint.count == 50 && Data(base64Encoded: String(fingerprint.dropFirst(7)) + "=")?.count == 32)
    else { throw DeckIssue("请填入完整的 SHA256 主机指纹，或留空在首次连接时核对。") }
  }
}

public enum Route: String, CaseIterable, Codable, Sendable {
  case direct, relay, automatic
  public var label: String {
    switch self {
    case .automatic: return "自动"
    case .direct: return "直连"
    case .relay: return "SSH 跳板"
    }
  }
  public func fallback(after error: LinkError) -> Bool {
    self == .automatic && (error == .network || error == .lost)
  }
}

public enum AgentDeck {
  public static let command =
    #"export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH" LANG=en_US.UTF-8 LC_CTYPE=en_US.UTF-8 COLORTERM=truecolor; exec agent-deck"#
}

public enum LinkError: LocalizedError, Equatable {
  case network, lost, authentication, mismatchedHost
  case relayAuthentication, relayMismatch, relayNetwork, relayForward
  case exit(Int)

  public var errorDescription: String? {
    switch self {
    case .network: return "无法连接目标主机，请检查网络、地址和端口。"
    case .relayNetwork: return "无法连接跳板机，请检查网络、地址和端口。"
    case .relayForward: return "已连上跳板机，但无法接通目标。请检查目标地址和转发权限。"
    case .relayAuthentication: return "跳板机未授权这台设备。请给跳板账号添加本机公钥。"
    case .relayMismatch: return "跳板机指纹已变化，连接已停止。请联系管理员核对。"
    case .lost: return "SSH 连接已断开。"
    case .authentication: return "目标主机未接受登录。请添加本机公钥，或仅本次使用目标主机密码。"
    case .mismatchedHost: return "目标主机指纹已变化，连接已停止。请联系管理员核对。"
    case .exit(127): return "目标主机找不到 agent-deck，请检查安装路径。"
    case .exit(let n): return "Agent Deck 已退出（\(n)）。"
    }
  }
}

public struct Retry: Sendable {
  private var attempts = 0
  public init() {}
  public mutating func next(for error: LinkError) -> Int? {
    guard [.lost, .network, .relayNetwork, .relayForward].contains(error),
      attempts < 4 else { return nil }
    defer { attempts += 1 }
    return [1, 2, 4, 8][attempts]
  }
}

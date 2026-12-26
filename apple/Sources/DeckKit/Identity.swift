import CryptoKit
import Foundation
import NIOCore
import NIOSSH
import Security

public enum Login: Sendable {
  case device(Curve25519.Signing.PrivateKey)
  case password(String)

  public static func deviceKey() throws -> Login {
    let query: [CFString: Any] = [
      kSecClass: kSecClassGenericPassword,
      kSecAttrAccount: "ed25519.device.v1",
      kSecAttrService: "org.example.DeckTerm.ssh",
    ]
    var read = query
    read[kSecReturnData] = true
    var result: CFTypeRef?
    let status = SecItemCopyMatching(read as CFDictionary, &result)
    if status == errSecSuccess, let data = result as? Data {
      return .device(try .init(rawRepresentation: data))
    }
    guard status == errSecItemNotFound else { throw DeckIssue("无法访问本机钥匙串，请先解锁设备。") }
    let key = Curve25519.Signing.PrivateKey()
    var add = query
    add[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    add[kSecValueData] = key.rawRepresentation
    guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else {
      throw DeckIssue("无法保存本机 SSH 密钥。")
    }
    return .device(key)
  }
  public var publicKey: String? {
    guard case .device(let key) = self else { return nil }
    return String(openSSHPublicKey: NIOSSHPrivateKey(ed25519Key: key).publicKey) + " DeckTerm"
  }
}

// One instance per SSH connection. NIOSSH calls both delegates on the channel event loop.
final class Credentials: NIOSSHClientUserAuthenticationDelegate,
  NIOSSHClientServerAuthenticationDelegate
{
  let host: Host
  var login: Login?
  init(_ host: Host, _ login: Login) {
    self.host = host
    self.login = login
  }

  func validateHostKey(hostKey: NIOSSHPublicKey, validationCompletePromise: EventLoopPromise<Void>)
  {
    let fields = String(openSSHPublicKey: hostKey).split(separator: " ")
    guard fields.count > 1, let wire = Data(base64Encoded: String(fields[1])) else {
      validationCompletePromise.fail(LinkError.mismatchedHost)
      return
    }
    let fingerprint =
      "SHA256:"
      + Data(SHA256.hash(data: wire)).base64EncodedString().replacingOccurrences(of: "=", with: "")
    // Abort the handshake before offering any login. The UI can restart it
    // after the user has checked this exact endpoint and fingerprint.
    if host.fingerprint.isEmpty {
      validationCompletePromise.fail(TrustRequest(host: host, fingerprint: fingerprint))
      return
    }
    guard fingerprint == host.fingerprint else {
      validationCompletePromise.fail(LinkError.mismatchedHost)
      return
    }
    validationCompletePromise.succeed(())
  }

  func nextAuthenticationType(
    availableMethods: NIOSSHAvailableUserAuthenticationMethods,
    nextChallengePromise: EventLoopPromise<NIOSSHUserAuthenticationOffer?>
  ) {
    let offer: NIOSSHUserAuthenticationOffer.Offer
    switch login {
    case .device(let key) where availableMethods.contains(.publicKey):
      offer = .privateKey(.init(privateKey: .init(ed25519Key: key)))
    case .password(let password) where availableMethods.contains(.password):
      offer = .password(.init(password: password))
    default:
      nextChallengePromise.fail(LinkError.authentication)
      return
    }
    login = nil
    nextChallengePromise.succeed(
      .init(username: host.user, serviceName: "ssh-connection", offer: offer))
  }
}

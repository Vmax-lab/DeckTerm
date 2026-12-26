import Foundation
import SwiftTerm
import Testing

@testable import DeckKit

@Test func retryLimit() {
  var retry = Retry()
  for cause in [LinkError.authentication, .mismatchedHost, .exit(0), .exit(127)] {
    #expect(retry.next(for: cause) == nil)
  }
  let delays = [LinkError.lost, .network, .network, .lost, .lost].map { retry.next(for: $0) }
  #expect(delays == [1, 2, 4, 8, nil])
}
@Test(.enabled(if: ProcessInfo.processInfo.environment["MOCK_PIN"] != nil))
func sshTransport() async throws {
  let env = ProcessInfo.processInfo.environment
  var host = DeckKit.Host()
  host.address = "127.0.0.1"
  host.port = try #require(Int(env["MOCK_PORT"] ?? ""))
  host.user = "fixture"
  do {
    let unexpected = try await Connection.open(host: host, login: .device(.init()), cols: 47, rows: 24)
    unexpected.close()
    Issue.record("Unverified server was accepted")
  } catch let challenge as TrustRequest {
    #expect(!challenge.isRelay)
    #expect(challenge.fingerprint == env["MOCK_PIN"])
  }
  host.fingerprint = "SHA256:" + String(repeating: "A", count: 43)
  do {
    let unexpected = try await Connection.open(
      host: host, login: .password("fixture"), cols: 47, rows: 24)
    unexpected.close()
    Issue.record("Wrong host key was accepted")
  } catch { #expect((error as? LinkError) == .mismatchedHost) }
  host.fingerprint = try #require(env["MOCK_PIN"])
  do {
    let unexpected = try await Connection.open(
      host: host, login: .password("invalid"), cols: 47, rows: 24)
    unexpected.close()
    Issue.record("Wrong password was accepted")
  } catch { #expect((error as? LinkError) == .authentication) }
  for login in [Login.device(.init()), .password("fixture")] {
    let pipe = try await Connection.open(host: host, login: login, cols: 47, rows: 24)
    defer { pipe.close() }
    var iterator = pipe.output.makeAsyncIterator()
    let initial = try await iterator.next()
    #expect(initial == Array("47x24".utf8))
    pipe.resize(cols: 102, rows: 28)
    pipe.send(Array("中文↵".utf8))
    var echo = [UInt8]()
    while let data = try await iterator.next() { echo += data }
    #expect(String(decoding: echo, as: UTF8.self) == "102x28:中文↵")
  }
}

@Test func routeSelection() throws {
  #expect(DeckKit.Host().address.isEmpty)
  #expect(DeckKit.Host().user.isEmpty)
  #expect(Route.automatic.fallback(after: .network))
  #expect(Route.automatic.fallback(after: .lost))
  #expect(!Route.direct.fallback(after: .network))
  #expect(!Route.relay.fallback(after: .network))
  for error in [LinkError.authentication, .mismatchedHost, .relayAuthentication, .relayMismatch, .exit(1)] {
    #expect(!Route.automatic.fallback(after: error))
    var retry = Retry()
    #expect(retry.next(for: error) == nil)
  }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["MOCK_RELAY_PIN"] != nil))
func sshTransportRelay() async throws {
  let env = ProcessInfo.processInfo.environment
  var host = DeckKit.Host()
  host.address = "127.0.0.1"
  host.port = try #require(Int(env["MOCK_PORT"] ?? ""))
  host.user = "fixture"
  host.fingerprint = try #require(env["MOCK_PIN"])
  var jump = DeckKit.Host()
  jump.user = "fixture-jump"
  jump.address = "127.0.0.1"
  jump.port = try #require(Int(env["MOCK_RELAY_PORT"] ?? ""))
  jump.fingerprint = try #require(env["MOCK_RELAY_PIN"])
  let key = Login.device(.init())
  func attempt(_ route: Route, _ destination: DeckKit.Host, _ server: DeckKit.Host,
               _ login: Login, error: LinkError) async {
    do {
      let pipe = try await Connection.connect(route: route, device: key, login: login,
                         cols: 40, rows: 25, host: destination, via: server)
      pipe.close()
      Issue.record("Unexpected connection")
    } catch let cause { #expect((cause as? LinkError) == error) }
  }
  var bad = jump
  bad.fingerprint = host.fingerprint
  try Task.checkCancellation()
  await attempt(.relay,host,bad,key,error:.relayMismatch)
  bad = jump
  bad.user = "unknown"
  await attempt(.relay,host,bad,key,error:.relayAuthentication)
  bad = host
  bad.fingerprint = jump.fingerprint
  await attempt(.relay,bad,jump,key,error:.mismatchedHost)
  await attempt(.automatic,bad,jump,key,error:.mismatchedHost)
  await attempt(.relay,host,jump,.password("invalid"),error:.authentication)
  bad = host
  bad.port = jump.port
  await attempt(.relay,bad,jump,key,error:.relayForward)
  for route in [Route.relay, .automatic, .direct] {
    var target = host
    // The local fixture maps this loopback address back to its echo terminal.
    if route == .automatic { target.address = "127.0.0.2" }
    let pipe = try await Connection.connect(route: route, device: key,
        login: route == .relay ? .password("fixture") : key,
        cols: 47, rows: 24, host: target, via: jump)
    defer { pipe.close() }
    #expect(pipe.route == (route == .direct ? .direct : .relay))
    var iterator = pipe.output.makeAsyncIterator()
    let initial = try await iterator.next()
    #expect(initial == Array("47x24".utf8))
    pipe.resize(cols: 102, rows: 28)
    pipe.send(Array("中文↵".utf8))
    var echo = [UInt8]()
    while let data = try await iterator.next() { echo += data }
    #expect(String(decoding: echo, as: UTF8.self) == "102x28:中文↵")
  }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["MOCK_RELAY_PIN"] != nil))
func sshTransportFirstUse() async throws {
  let env = ProcessInfo.processInfo.environment
  var profile = SSHProfile()
  profile.host.address = "station.example"
  profile.host.port = try #require(Int(env["MOCK_PORT"] ?? ""))
  profile.host.user = "fixture"
  profile.relay.address = "127.0.0.1"
  profile.relay.port = try #require(Int(env["MOCK_RELAY_PORT"] ?? ""))
  profile.relay.user = "fixture-jump"
  profile.relayTarget = "127.0.0.1"
  profile.route = .relay
  let key = Login.device(.init())
  for jump in [true,false] {
    do {
      let unsafe = try await Connection.connect(profile:profile,device:key,login:key,cols:60,rows:20)
      unsafe.close()
      Issue.record("Connected before both hosts were verified")
      return
    } catch let request as TrustRequest {
      #expect(request.isRelay == jump)
      #expect(request.fingerprint == env[jump ? "MOCK_RELAY_PIN" : "MOCK_PIN"])
      var stale = profile
      if jump { stale.relay.port = 1 } else { stale.host.user = "different" }
      #expect(throws: DeckIssue.self) { try stale.trust(request) }
      try profile.trust(request)
      #expect(throws: DeckIssue.self) { try profile.trust(request) }
    }
  }
  let pipe = try await Connection.connect(profile:profile,device:key,login:key,cols:60,rows:20)
  defer { pipe.close() }
  var messages = pipe.output.makeAsyncIterator()
  let data = try await messages.next()
  #expect(data == Array("60x20".utf8))
  pipe.send(Array("test".utf8))
  while let _ = try await messages.next() {}
}

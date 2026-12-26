import DeckKit
import Foundation
import Testing

private func entry(_ address: String, _ username: String = "member") -> SSHProfile {
  var value = SSHProfile()
  value.host.address = address
  value.host.user = username
  return value
}

@Test func perDeviceSettings() throws {
  let suite = "DeckTermTests." + UUID().uuidString
  let local = try #require(UserDefaults(suiteName: suite))
  defer { local.removePersistentDomain(forName: suite) }
  var book = ProfileBook.load(from: local)
  #expect(book.items.isEmpty)
  #expect(book.startupProfile == nil)
  let first = entry("station.local")
  let other = entry("lab.example","bob")
  try book.put(first,auto: false)
  try book.put(other,auto: true)
  book.select(first.id)
  book.persist(to: local)
  book = ProfileBook.load(from: local)
  #expect(book.current == first)
  #expect(book.startupProfile == other)
  try book.put(first,auto: true)
  #expect(book.startupProfile == first)
  book.remove(first.id)
  #expect(book.current == nil && book.startupProfile == nil)
  #expect(book.items == [other])
  let encoded = String(decoding:try JSONEncoder().encode(book),as: UTF8.self)
  #expect(!encoded.contains("password") && !encoded.contains("privateKey"))
}

@Test func endpointChecks() throws {
  var value = entry(" [2001:db8::1] ", " ada ")
  value.host.port = 2202
  #expect(try value.checked().host.endpoint == "ada@[2001:db8::1]:2202")
  for address in ["", "a@b", "ssh://example.com", "a.com:22","host name","256.1.2.3","-oProxyCommand"] {
    #expect(throws: DeckIssue.self) { _ = try entry(address).checked() }
  }
  for port in [-1,0,65536] {
    var config = entry("lab.example")
    config.host.port = port
    #expect(throws: DeckIssue.self) { _ = try config.checked() }
  }
  var jump = entry("lab.example")
  jump.route = .automatic
  #expect(throws: DeckIssue.self) { _ = try jump.checked() }
  jump.relay = entry("bastion.example", "relay").host
  jump.relayTarget = "10.1.1.4"
  let checked = try jump.checked()
  #expect(checked.host.address == "lab.example" && checked.via.address == "10.1.1.4")
  #expect(checked.via.user == "member")
  jump.relayTarget = jump.relay.address
  #expect(throws: DeckIssue.self) { _ = try jump.checked() }
  jump.relayTarget = ""
  jump.host.fingerprint = "SHA256:bad"
  #expect(throws: DeckIssue.self) { _ = try jump.checked() }
}

@Test func importOnlyConnectionData() throws {
  let json = #"{"host":{"address":"lab.example","user":"member","port":22,"fingerprint":""},"password":"not-stored","startup":true,"command":"not-used"}"#
  let first = try SSHProfile.imported(Data(json.utf8))
  let second = try SSHProfile.imported(Data(json.utf8))
  #expect(first.id != second.id && first.route == .direct)
  let data = String(decoding:try JSONEncoder().encode(first),as: UTF8.self)
  #expect(!data.contains("not-stored") && !data.contains("not-used") && !data.contains("startup"))
  #expect(throws: DeckIssue.self) { _ = try SSHProfile.imported(Data(repeating:0,count:18000)) }
}

@Test func switchRouteRetainsJumpAndStartup() throws {
  let json = #"""
    {"name":"Lab","host":{"address":"station.example","user":"member","port":2222,"fingerprint":""},
     "route":"automatic","relay":{"address":"jump.example","user":"gateway","port":22,"fingerprint":""},
     "relayTarget":"station.local"}
    """#
  var profile = try SSHProfile.imported(Data(json.utf8))
  var book = ProfileBook()
  try book.put(profile, auto: true)
  profile.route = .direct
  profile.name = "My station"
  try book.put(profile, auto: true)
  let restored = try #require(book.startupProfile)
  #expect(book.items.count == 1 && restored.hasRelay)
  #expect(restored.route == .direct && restored.relay.address == "jump.example")
  #expect(restored.via.endpoint == "member@station.local:2222")
  profile.relay = Host()
  try book.put(profile, auto: false)
  #expect(book.startupProfile == nil && book.current?.hasRelay == false)
  #expect(book.current?.relayTarget == "")
}

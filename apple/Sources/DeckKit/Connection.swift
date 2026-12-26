import Foundation
import NIOCore
import NIOPosix
import NIOSSH

private final class Handshake: ChannelInboundHandler {
  typealias InboundIn = Any
  private var pending: EventLoopPromise<Void>?
  init(_ promise: EventLoopPromise<Void>) { pending = promise }
  func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
    if event is UserAuthSuccessEvent {
      pending?.succeed(())
      pending = nil
    }
    context.fireUserInboundEventTriggered(event)
  }
  func handlerRemoved(context: ChannelHandlerContext) {
    pending?.fail(LinkError.lost)
    pending = nil
  }
  func channelInactive(context: ChannelHandlerContext) {
    pending?.fail(LinkError.lost)
    pending = nil
    context.fireChannelInactive()
  }
  func errorCaught(context: ChannelHandlerContext, error: Error) {
    pending?.fail(error)
    pending = nil
    context.close(promise: nil)
  }
}

// Carry the entire target SSH stream in the one permitted direct-tcpip channel.
// No listening socket, shell, password or agent forwarding on the relay.
private final class TunnelBytes: ChannelDuplexHandler {
  typealias InboundIn = SSHChannelData
  typealias InboundOut = ByteBuffer
  typealias OutboundIn = ByteBuffer
  typealias OutboundOut = SSHChannelData
  func channelRead(context: ChannelHandlerContext, data: NIOAny) {
    let packet = unwrapInboundIn(data)
    guard packet.type == .channel, case .byteBuffer(let buffer) = packet.data else {
      context.close(promise: nil)
      return
    }
    context.fireChannelRead(wrapInboundOut(buffer))
  }
  func write(context: ChannelHandlerContext, data: NIOAny, promise: EventLoopPromise<Void>?) {
    let bytes = unwrapOutboundIn(data)
    context.write(wrapOutboundOut(SSHChannelData(type: .channel, data: .byteBuffer(bytes))), promise: promise)
  }
}

private typealias Frames = AsyncThrowingStream<[UInt8], Error>

/// One interactive PTY per SSH connection. No shell input or command is queued across reconnects.
private final class AgentChannel: ChannelInboundHandler {
  typealias InboundIn = SSHChannelData
  let sink: Frames.Continuation
  let cols, rows: Int
  var exitCode: Int?
  init(_ sink: Frames.Continuation, _ cols: Int, _ rows: Int) {
    self.sink = sink
    self.cols = cols
    self.rows = rows
  }
  func channelActive(context: ChannelHandlerContext) {
    let request = SSHChannelRequestEvent.PseudoTerminalRequest(
      wantReply: false, term: "xterm-256color", terminalCharacterWidth: cols,
      terminalRowHeight: rows, terminalPixelWidth: 0, terminalPixelHeight: 0,
      terminalModes: .init([:]))
    context.triggerUserOutboundEvent(request, promise: nil)
    let exec = SSHChannelRequestEvent.ExecRequest(command: AgentDeck.command, wantReply: false)
    let child = context.channel
    context.triggerUserOutboundEvent(exec).whenFailure { _ in child.close(promise: nil) }
    context.fireChannelActive()
  }
  func channelRead(context: ChannelHandlerContext, data: NIOAny) {
    guard case .byteBuffer(let bytes) = unwrapInboundIn(data).data else { return }
    // Never skip part of an ANSI control sequence on a slow renderer.
    if case .dropped = sink.yield(Array(bytes.readableBytesView)) {
      sink.finish(throwing: LinkError.lost)
      context.close(promise: nil)
    }
  }
  func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
    if let status = event as? SSHChannelRequestEvent.ExitStatus { exitCode = status.exitStatus }
    context.fireUserInboundEventTriggered(event)
  }
  func handlerRemoved(context: ChannelHandlerContext) {
    if let code = exitCode {
      if code == 0 { sink.finish() } else { sink.finish(throwing: LinkError.exit(code)) }
    } else {
      sink.finish(throwing: LinkError.lost)
    }
  }
  func errorCaught(context: ChannelHandlerContext, error: Error) {
    sink.finish(throwing: LinkError.lost)
    context.close(promise: nil)
  }
}

public final class Connection: @unchecked Sendable {
  private static let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)
  public let route: Route
  private let parent: Channel
  private let channel: Channel
  public let output: AsyncThrowingStream<[UInt8], Error>
  private init(_ parent: Channel, _ channel: Channel, _ output: Frames, _ route: Route) {
    self.route = route
    self.parent = parent
    self.channel = channel
    self.output = output
  }
  public func send(_ bytes: [UInt8]) {
    guard !bytes.isEmpty, channel.isActive else { return }
    let packet = SSHChannelData(type: .channel, data: .byteBuffer(.init(bytes: bytes)))
    channel.writeAndFlush(packet, promise: nil)
  }
  public func resize(cols: Int, rows: Int) {
    guard cols > 0, rows > 0 else { return }
    channel.triggerUserOutboundEvent(
      SSHChannelRequestEvent.WindowChangeRequest(
        terminalCharacterWidth: cols, terminalRowHeight: rows,
        terminalPixelWidth: 0, terminalPixelHeight: 0), promise: nil)
  }
  public func close() { parent.close(promise: nil) }
  deinit { close() }

  public static func connect(profile: SSHProfile, device: Login, login: Login, cols: Int, rows: Int)
    async throws -> Connection {
    let profile = try profile.checked()
    return try await connect(route: profile.route, device: device, login: login,
      cols: cols, rows: rows, host: profile.host, via: profile.relay, relayTarget: profile.relayTarget)
  }

  static func connect(route: Route, device: Login, login: Login, cols: Int, rows: Int,
                      host: Host, via relay: Host, relayTarget: String = "") async throws -> Connection {
    if route != .relay {
      do {
        return try await open(host: host, login: login, cols: cols, rows: rows,
                              quick: route == .automatic)
      } catch let error as LinkError where route.fallback(after: error) {
        try Task.checkCancellation()
      }
    }
    guard case .device = device else { throw LinkError.relayAuthentication }
    var destination = host
    if !relayTarget.isEmpty { destination.address = relayTarget }
    return try await open(host: destination, login: login, cols: cols, rows: rows, relay: (relay, device))
  }

  private static func install(_ channel: Channel, _ host: Host, _ login: Login,
                              _ ready: EventLoopPromise<Void>) throws {
    let auth = Credentials(host, login)
    let config = SSHClientConfiguration(userAuthDelegate: auth, serverAuthDelegate: auth)
    let ssh = NIOSSHHandler(role: .client(config), allocator: channel.allocator,
                            inboundChildChannelInitializer: nil)
    try channel.pipeline.syncOperations.addHandlers(ssh, Handshake(ready))
  }

  private static func through(_ parent: Channel, to host: Host, login: Login)
    async throws -> Channel {
    guard let source = parent.localAddress else { throw LinkError.relayForward }
    let opened = parent.eventLoop.makePromise(of: Channel.self)
    let ready = parent.eventLoop.makePromise(of: Void.self)
    parent.eventLoop.execute {
      do {
        let handler = try parent.pipeline.syncOperations.handler(type: NIOSSHHandler.self)
        let destination = SSHChannelType.DirectTCPIP(targetHost: host.address,
                                      targetPort: host.port, originatorAddress: source)
        handler.createChannel(opened, channelType: .directTCPIP(destination)) { child, _ in
          child.eventLoop.makeCompletedFuture {
            try child.pipeline.syncOperations.addHandler(TunnelBytes())
            try install(child, host, login, ready)
          }
        }
      } catch { opened.fail(error) }
    }
    let channel: Channel
    do { channel = try await opened.futureResult.get() }
    catch {
      ready.fail(error)
      throw LinkError.relayForward
    }
    try await ready.futureResult.get()
    return channel
  }

  static func open(host: Host, login: Login, cols: Int, rows: Int,
                   quick: Bool = false, relay: (Host, Login)? = nil) async throws -> Connection {
    try host.validate()
    try relay?.0.validate()
    try Task.checkCancellation()
    let entry = relay ?? (host, login)
    let ready = group.next().makePromise(of: Void.self)
    let bootstrap = ClientBootstrap(group: group)
      .connectTimeout(quick ? .milliseconds(1500) : .seconds(8))
      .channelOption(ChannelOptions.socketOption(.so_keepalive), value: 1)
      .channelInitializer { channel in
        channel.eventLoop.makeCompletedFuture {
          try install(channel, entry.0, entry.1, ready)
        }
      }
    let parent: Channel
    do { parent = try await bootstrap.connect(host: entry.0.address, port: entry.0.port).get() } catch {
      ready.fail(error)
      try Task.checkCancellation()
      throw relay == nil ? LinkError.network : LinkError.relayNetwork
    }
    return try await withTaskCancellationHandler(
      operation: {
        let timer = parent.eventLoop.scheduleTask(in: .seconds(quick ? 6 : 20)) { parent.close(promise: nil) }
        defer { timer.cancel() }
        var outerReady = false
        do {
          try await ready.futureResult.get()
          outerReady = true
          try Task.checkCancellation()
          let transport: Channel
          if relay != nil {
            transport = try await through(parent, to: host, login: login)
            try Task.checkCancellation()
          } else {
            transport = parent
          }
          let (output, sink) = Frames.makeStream(bufferingPolicy: .bufferingOldest(1024))
          let opened = transport.eventLoop.makePromise(of: Channel.self)
          transport.eventLoop.execute {
            do {
              let handler = try transport.pipeline.syncOperations.handler(type: NIOSSHHandler.self)
              handler.createChannel(opened) { channel, _ in
                channel.setOption(ChannelOptions.allowRemoteHalfClosure, value: true)
                  .flatMapThrowing {
                    try channel.pipeline.syncOperations.addHandler(
                      AgentChannel(sink, max(1, cols), max(1, rows)))
                  }
              }
            } catch { opened.fail(error) }
          }
          let child = try await opened.futureResult.get()
          try Task.checkCancellation()
          return Connection(parent, child, output, relay == nil ? .direct : .relay)
        } catch {
          parent.close(promise: nil)
          if Task.isCancelled { throw CancellationError() }
          if var question = error as? TrustRequest {
            question.isRelay = relay != nil && !outerReady
            throw question
          }
          let cause = error as? LinkError ?? .network
          if relay != nil {
            if !outerReady {
              if cause == .authentication { throw LinkError.relayAuthentication }
              if cause == .mismatchedHost { throw LinkError.relayMismatch }
              throw LinkError.relayNetwork
            }
            if cause != .authentication && cause != .mismatchedHost { throw LinkError.relayForward }
          }
          throw cause
        }
      }, onCancel: { parent.close(promise: nil) })
  }
}

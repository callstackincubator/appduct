// Compiled out where APPDUCT_ENABLED is not defined: never under CocoaPods (Appduct.podspec
// always defines it), but in a SwiftPM Release build by default (see Package.swift).
#if APPDUCT_ENABLED

import Foundation

#if SWIFT_PACKAGE
  // AppductTurboBridging lives in the Objective-C++ target; CocoaPods compiles both into one module.
  import Appduct
#endif

/// Bridges the phase-2 TurboModule spec (`NativeAppduct.ts`) / to Objective-C++
//(`RCTNativeAppduct`, which sees it only through `AppductTurboBridging` and looks the class up by
// its Objective-C name). Every structured value crosses as a JSON string; the / core
//(`AppductClient`) owns session lifecycle, the tool registry, and per-call timeout/cancel/ /
//progress. This file's only job is translation: JS tool calls become `onToolCall` events answered
/// by `respondToToolCall`, via a continuation-per-call (`PendingToolCallStore`).
///
/// `@unchecked Sendable`: `client` is an actor reference (`Sendable` by construction); the emitter
/// closures and `pendingToolCalls` below are written once at init/wireEventHandlers time and are
/// themselves thread-safe, so capturing `self` in the `Task {}` blocks throughout is sound.
@objc(AppductTurboBridge)
public final class AppductTurboBridge: NSObject, AppductTurboBridging, @unchecked Sendable {
  private let client = AppductClient()
  private let pendingToolCalls = PendingToolCallStore()

  /// Set once by `wireEventHandlers`, read by every per-tool handler installed afterwards.
  private var toolCallEmitter: (@Sendable (String, String, String) -> Void)?
  private var toolCancelEmitter: (@Sendable (String, String) -> Void)?

  @objc public override init() {
    super.init()
  }

  public func wireEventHandlers(
    toolCall: @escaping @Sendable (String, String, String) -> Void,
    toolCancel: @escaping @Sendable (String, String) -> Void,
    stateChange: @escaping @Sendable (String, String?) -> Void,
    sessionChange: @escaping @Sendable (String, String?, String?, String?) -> Void,
    error: @escaping @Sendable ([String: Any]) -> Void
  ) {
    toolCallEmitter = toolCall
    toolCancelEmitter = toolCancel

    Task {
      _ = await self.client.onStateChange { event in
        stateChange(event.state.rawValue, event.reason)
      }
      _ = await self.client.onSessionChange { event in
        sessionChange(event.type.rawValue, event.sessionId, event.alias, event.reason)
      }
      _ = await self.client.onError { event in
        error(AppductTurboBridge.errorPayload(event))
      }
    }
  }

  private static func errorPayload(_ event: AppductUnifiedErrorEvent) -> [String: Any] {
    var payload: [String: Any] = ["phase": event.phase, "message": event.message]
    if let code = event.code { payload["code"] = code }
    if let nativeCode = event.nativeCode { payload["nativeCode"] = nativeCode }
    if let closeReason = event.closeReason { payload["closeReason"] = closeReason }
    if let isRetryable = event.isRetryable { payload["isRetryable"] = isRetryable }
    if let hint = event.hint { payload["hint"] = hint }
    if let toolName = event.toolName { payload["toolName"] = toolName }
    if let invocationId = event.invocationId { payload["invocationId"] = invocationId }
    return payload
  }

  // MARK: registerTool / unregisterTool (sync, throwing -- no Promise in the frozen spec)

  public func registerTool(descriptorJson: String) throws {
    let value = try JSONValue.parse(descriptorJson)
    let descriptor = try parseToolDescriptor(value)

    try client.registerTool(descriptor, handler: makeBridgeHandler())
  }

  public func unregisterTool(name: String) {
    client.unregisterTool(name)
  }

  // MARK: registerEvent / unregisterEvent (sync, throwing, like the tool pair)

  private let eventRegistrationsLock = NSLock()
  /// The live registration per declared name, so `unregisterEvent(name)` can withdraw it.
  private var eventRegistrations: [String: EventRegistration] = [:]

  public func registerEvent(descriptorJson: String) throws {
    let descriptor = try parseEventDescriptor(try JSONValue.parse(descriptorJson))
    let registration = try client.registerEvent(descriptor)

    eventRegistrationsLock.lock()
    eventRegistrations[descriptor.name] = registration
    eventRegistrationsLock.unlock()
  }

  public func unregisterEvent(name: String) {
    eventRegistrationsLock.lock()
    let registration = eventRegistrations.removeValue(forKey: name)
    eventRegistrationsLock.unlock()

    registration?.remove()
  }

  /// The handler every JS-registered tool runs: emit `onToolCall`, then await the JS answer
  /// delivered through `respondToToolCall`. Cancellation (explicit `tool_cancel`, a core timeout, or
  /// session suspension) surfaces to JS as `onToolCancel` before the underlying
  /// `CancellationError` propagates back into the core's own timeout/cancel bookkeeping.
  private func makeBridgeHandler() -> ToolHandler {
    { [weak self] args, context in
      guard let self else {
        throw AppductToolHandlerError(type: "tool_execution_error", message: "Appduct bridge was deallocated.")
      }

      let argsJson = try JSONValue.object(args).serialized()
      self.toolCallEmitter?(context.callId, context.toolName, argsJson)

      do {
        return try await self.pendingToolCalls.awaitAnswer(id: context.callId)
      } catch is CancellationError {
        let reason = await context.cancelReason() ?? "client_cancelled"
        self.toolCancelEmitter?(context.callId, reason)
        throw CancellationError()
      }
    }
  }

  // MARK: respondToToolCall / reportToolProgress (sync, fire-and-forget)

  public func respondToToolCall(id callId: String, resultJson: String?, errorJson: String?) {

    if let errorJson {
      guard
        let value = try? JSONValue.parse(errorJson),
        let object = value.objectValue,
        let type = object["type"]?.stringValue,
        let message = object["message"]?.stringValue
      else {
        pendingToolCalls.reject(
          id: callId,
          error: AppductToolHandlerError(type: "tool_execution_error", message: "Malformed tool_error from JS.")
        )
        return
      }
      pendingToolCalls.reject(id: callId, error: AppductToolHandlerError(type: type, message: message, details: object["details"]))
      return
    }

    let resultValue: JSONValue
    do {
      resultValue = try (resultJson.map { try JSONValue.parse($0) }) ?? .null
    } catch {
      pendingToolCalls.reject(
        id: callId,
        error: AppductToolHandlerError(type: "tool_serialization_error", message: "Malformed tool_result JSON from JS.")
      )
      return
    }
    pendingToolCalls.resolve(id: callId, result: resultValue)
  }

  public func reportToolProgress(id callId: String, progress: NSNumber?, message: String?) {
    let progressValue = progress?.doubleValue
    Task {
      await self.client.reportToolProgress(callId: callId, progress: progressValue, message: message)
    }
  }

  // MARK: handleUrl (sync, boolean return)

  public func handleUrl(_ url: String) -> Bool {
    client.handleUrl(url)
  }

  // MARK: connect / restoreSession / disconnect / postEvent (Promise-returning)

  public func connect(
    inputJson: String,
    supersede: Bool,
    resolve: @escaping @Sendable (Any?) -> Void,
    reject: @escaping @Sendable (String, String, Error?) -> Void
  ) {
    Task {
      do {
        let value = try JSONValue.parse(inputJson)
        let input = try parseAppductConnectInput(value)
        try await self.client.connect(input, supersede: supersede)
        resolve(nil)
      } catch {
        reject("E_APPDUCT", AppductTurboBridge.describe(error), error)
      }
    }
  }

  public func restoreSession(
    resolve: @escaping @Sendable (Any?) -> Void,
    reject: @escaping @Sendable (String, String, Error?) -> Void
  ) {
    Task {
      let started = await self.client.restoreSession()
      resolve(NSNumber(value: started))
    }
  }

  public func disconnect(
    resolve: @escaping @Sendable (Any?) -> Void,
    reject: @escaping @Sendable (String, String, Error?) -> Void
  ) {
    Task {
      await self.client.disconnect()
      resolve(nil)
    }
  }

  public func postEvent(
    name: String,
    payloadJson: String?,
    resolve: @escaping @Sendable (Any?) -> Void,
    reject: @escaping @Sendable (String, String, Error?) -> Void
  ) {
    Task {
      do {
        let payload = try payloadJson.map { try JSONValue.parse($0) }
        try await self.client.postEvent(name, payload: payload)
        resolve(nil)
      } catch is AppductClient.AppductNotActiveError {
        reject(
          "E_APPDUCT_NOT_ACTIVE",
          "Appduct postEvent(\(name)) dropped: no active Appduct session.",
          AppductClient.AppductNotActiveError()
        )
      } catch {
        reject("E_APPDUCT", AppductTurboBridge.describe(error), error)
      }
    }
  }

  private static func describe(_ error: Error) -> String {
    if let handlerError = error as? AppductToolHandlerError { return handlerError.message }
    if let jsonError = error as? AppductJSONError { return jsonError.message }
    return "\(error)"
  }

  // MARK: Synchronous getters

  public func getState() -> String {
    client.currentStateSnapshot()
  }

  public func getSessionId() -> String? {
    client.currentSessionIdSnapshot()
  }

  public func getRegisteredToolsJson() -> String {
    let tools = client.currentRegisteredToolsSnapshot()
    let json = JSONValue.array(tools.map { $0.wireValue })
    return (try? json.serialized()) ?? "[]"
  }

  /// Purely a `Bundle.main` read (`currentAppductBuildConfig()`), so no actor hop is needed.
  public func getConstants() -> [String: Any] {
    let config = currentAppductBuildConfig()
    return [
      "trust": config.trust,
      "hasEmbeddedPins": config.hasEmbeddedPins,
      "allowPrivateLanOnly": config.allowPrivateLanOnly,
    ]
  }

  // MARK: TurboModule invalidation

  /// Called by React Native when the bridge is torn down (e.g. a Metro reload). Tears down the
  /// client (cancels in-flight calls, invalidates the transport) asynchronously, the same
  /// deliberately-not-blocking tradeoff `AppductConnectionManager.invalidate()` documents.
  public func invalidate() {
    Task {
      await self.client.destroy()
    }
  }
}

/// Answers each in-flight JS-backed tool call exactly once, keyed by call id. Not actor-isolated:
/// `respondToToolCall` is a synchronous, fire-and-forget TurboModule method, so completing the
/// waiting continuation must not require an actor hop. `@unchecked Sendable` is justified by the
/// single `NSLock` guarding all mutable state.
final class PendingToolCallStore: @unchecked Sendable {
  private let lock = NSLock()
  private var continuations: [String: CheckedContinuation<JSONValue, Error>] = [:]

  /// Suspends until `resolve`/`reject` is called for `id`, or the enclosing `Task` is cancelled (in
  /// which case this throws `CancellationError` -- `withCheckedContinuation`, unlike the checked
  /// *throwing* continuation alone, would otherwise never observe cancellation).
  func awaitAnswer(id: String) async throws -> JSONValue {
    try await withTaskCancellationHandler(
      operation: {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<JSONValue, Error>) in
          lock.lock()
          continuations[id] = continuation
          lock.unlock()
          // `onCancel` fires immediately when the task is *already* cancelled on entry -- i.e. before
          // this continuation existed to be resumed -- so re-check here, or a cancel that races the
          // registration would leave the call suspended forever.
          if Task.isCancelled {
            complete(id: id) { $0.resume(throwing: CancellationError()) }
          }
        }
      },
      onCancel: { [self] in
        complete(id: id) { $0.resume(throwing: CancellationError()) }
      }
    )
  }

  func resolve(id: String, result: JSONValue) {
    complete(id: id) { $0.resume(returning: result) }
  }

  func reject(id: String, error: AppductToolHandlerError) {
    complete(id: id) { $0.resume(throwing: error) }
  }

  /// A no-op for an unknown or already-finished id (per the TurboModule spec's `respondToToolCall`
  /// doc comment), and for a cancellation that lands after JS already answered.
  private func complete(id: String, _ body: (CheckedContinuation<JSONValue, Error>) -> Void) {
    lock.lock()
    let continuation = continuations.removeValue(forKey: id)
    lock.unlock()
    guard let continuation else { return }
    body(continuation)
  }
}

#endif

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// What RCTNativeAppduct.mm calls on the Swift side of the bridge (AppductTurboBridge.swift, which
/// conforms, so the Swift compiler checks every signature here). Declared in Objective-C so the
/// Objective-C++ module never imports a Swift-generated header: SwiftPM compiles Objective-C++
/// with C++ modules off, which leaves no way to reach one from a separate Swift target.
@protocol AppductTurboBridging <NSObject>

- (void)wireEventHandlersWithToolCall:(void (NS_SWIFT_SENDABLE ^)(NSString *callId, NSString *name, NSString *argsJson))toolCall
                           toolCancel:(void (NS_SWIFT_SENDABLE ^)(NSString *callId, NSString *reason))toolCancel
                          stateChange:(void (NS_SWIFT_SENDABLE ^)(NSString *state, NSString *_Nullable reason))stateChange
                        sessionChange:(void (NS_SWIFT_SENDABLE ^)(NSString *type,
                                                                  NSString *_Nullable sessionId,
                                                                  NSString *_Nullable alias,
                                                                  NSString *_Nullable reason))sessionChange
                                error:(void (NS_SWIFT_SENDABLE ^)(NSDictionary<NSString *, id> *payload))error
    NS_SWIFT_NAME(wireEventHandlers(toolCall:toolCancel:stateChange:sessionChange:error:));

- (BOOL)registerToolWithDescriptorJson:(NSString *)descriptorJson
                                 error:(NSError **)error NS_SWIFT_NAME(registerTool(descriptorJson:));
- (void)unregisterToolWithName:(NSString *)name NS_SWIFT_NAME(unregisterTool(name:));
- (BOOL)registerEventWithDescriptorJson:(NSString *)descriptorJson
                                  error:(NSError **)error NS_SWIFT_NAME(registerEvent(descriptorJson:));
- (void)unregisterEventWithName:(NSString *)name NS_SWIFT_NAME(unregisterEvent(name:));

- (void)respondToToolCallWithId:(NSString *)callId
                     resultJson:(nullable NSString *)resultJson
                      errorJson:(nullable NSString *)errorJson
    NS_SWIFT_NAME(respondToToolCall(id:resultJson:errorJson:));
- (void)reportToolProgressWithId:(NSString *)callId
                        progress:(nullable NSNumber *)progress
                         message:(nullable NSString *)message
    NS_SWIFT_NAME(reportToolProgress(id:progress:message:));

- (BOOL)handleUrl:(NSString *)url;

- (void)connectWithInputJson:(NSString *)inputJson
                   supersede:(BOOL)supersede
                     resolve:(void (NS_SWIFT_SENDABLE ^)(id _Nullable result))resolve
                      reject:(void (NS_SWIFT_SENDABLE ^)(NSString *code, NSString *message, NSError *_Nullable error))reject
    NS_SWIFT_NAME(connect(inputJson:supersede:resolve:reject:));
- (void)restoreSessionWithResolve:(void (NS_SWIFT_SENDABLE ^)(id _Nullable result))resolve
                           reject:(void (NS_SWIFT_SENDABLE ^)(NSString *code, NSString *message, NSError *_Nullable error))reject
    NS_SWIFT_NAME(restoreSession(resolve:reject:));
- (void)disconnectWithResolve:(void (NS_SWIFT_SENDABLE ^)(id _Nullable result))resolve
                       reject:(void (NS_SWIFT_SENDABLE ^)(NSString *code, NSString *message, NSError *_Nullable error))reject
    NS_SWIFT_NAME(disconnect(resolve:reject:));
- (void)postEventWithName:(NSString *)name
              payloadJson:(nullable NSString *)payloadJson
                  resolve:(void (NS_SWIFT_SENDABLE ^)(id _Nullable result))resolve
                   reject:(void (NS_SWIFT_SENDABLE ^)(NSString *code, NSString *message, NSError *_Nullable error))reject
    NS_SWIFT_NAME(postEvent(name:payloadJson:resolve:reject:));

- (NSString *)getState;
- (nullable NSString *)getSessionId;
- (NSString *)getRegisteredToolsJson;
- (NSDictionary<NSString *, id> *)getConstants;

- (void)invalidate;

@end

NS_ASSUME_NONNULL_END

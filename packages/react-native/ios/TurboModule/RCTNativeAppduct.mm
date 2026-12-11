// Under SwiftPM, compiled out unless APPDUCT_ENABLED is defined, which Package.swift leaves
// undefined in a Release build by default. CocoaPods needs no define: autolinking already decided
// whether this pod links into the build, so nothing a Podfile does to the pod's preprocessor
// definitions can drop the module from a build that links it.
#if !defined(SWIFT_PACKAGE) || APPDUCT_ENABLED

#import <AppductSpec/AppductSpec.h>
#import <React/RCTBridgeModule.h>
#import <React/RCTInvalidating.h>

#import "AppductTurboBridging.h"

using namespace facebook::react;

@interface RCTNativeAppduct : NativeAppductSpecBase <NativeAppductSpec, RCTInvalidating> {
  id<AppductTurboBridging> _swift;
}
@end

@implementation RCTNativeAppduct

RCT_EXPORT_MODULE(Appduct)

- (instancetype)init
{
  if (self = [super init]) {
    // Looked up by its Objective-C name (`@objc(AppductTurboBridge)` in AppductTurboBridge.swift)
    // rather than imported: see AppductTurboBridging.h. -ObjC, which React Native apps link with,
    // keeps the class in the binary.
    Class bridgeClass = NSClassFromString(@"AppductTurboBridge");
    if (bridgeClass == nil) {
      @throw [NSException exceptionWithName:@"AppductError"
                                     reason:@"AppductTurboBridge is missing from the app binary."
                                   userInfo:nil];
    }
    _swift = [[bridgeClass alloc] init];
    __weak __typeof__(self) weakSelf = self;
    [_swift
        wireEventHandlersWithToolCall:^(NSString *callId, NSString *name, NSString *argsJson) {
          [weakSelf emitOnToolCall:@{@"id" : callId, @"name" : name, @"argsJson" : argsJson}];
        }
        toolCancel:^(NSString *callId, NSString *reason) {
          [weakSelf emitOnToolCancel:@{@"id" : callId, @"reason" : reason}];
        }
        stateChange:^(NSString *state, NSString *reason) {
          NSMutableDictionary *payload = [NSMutableDictionary dictionaryWithObject:state forKey:@"state"];
          if (reason != nil) {
            payload[@"reason"] = reason;
          }
          [weakSelf emitOnStateChange:payload];
        }
        sessionChange:^(NSString *type, NSString *sessionId, NSString *alias, NSString *reason) {
          NSMutableDictionary *payload = [NSMutableDictionary dictionaryWithDictionary:@{
            @"type" : type,
            @"sessionId" : sessionId != nil ? sessionId : [NSNull null],
            @"alias" : alias != nil ? alias : [NSNull null],
          }];
          if (reason != nil) {
            payload[@"reason"] = reason;
          }
          [weakSelf emitOnSessionChange:payload];
        }
        error:^(NSDictionary *payload) {
          [weakSelf emitOnError:payload];
        }];
  }
  return self;
}

- (std::shared_ptr<TurboModule>)getTurboModule:(const ObjCTurboModule::InitParams &)params
{
  return std::make_shared<NativeAppductSpecJSI>(params);
}

#pragma mark - NativeAppductSpec

- (void)registerTool:(NSString *)descriptorJson
{
  NSError *error = nil;
  [_swift registerToolWithDescriptorJson:descriptorJson error:&error];
  if (error != nil) {
    @throw [NSException exceptionWithName:@"AppductError" reason:error.localizedDescription userInfo:nil];
  }
}

- (void)unregisterTool:(NSString *)name
{
  [_swift unregisterToolWithName:name];
}

- (void)registerEvent:(NSString *)descriptorJson
{
  NSError *error = nil;
  [_swift registerEventWithDescriptorJson:descriptorJson error:&error];
  if (error != nil) {
    @throw [NSException exceptionWithName:@"AppductError" reason:error.localizedDescription userInfo:nil];
  }
}

- (void)unregisterEvent:(NSString *)name
{
  [_swift unregisterEventWithName:name];
}

- (NSNumber *)handleUrl:(NSString *)url
{
  return @([_swift handleUrl:url]);
}

- (void)connect:(NSString *)inputJson
      supersede:(BOOL)supersede
        resolve:(RCTPromiseResolveBlock)resolve
         reject:(RCTPromiseRejectBlock)reject
{
  [_swift connectWithInputJson:inputJson supersede:supersede resolve:resolve reject:reject];
}

- (void)restoreSession:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  [_swift restoreSessionWithResolve:resolve reject:reject];
}

- (void)disconnect:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  [_swift disconnectWithResolve:resolve reject:reject];
}

- (void)postEvent:(NSString *)name
      payloadJson:(NSString *)payloadJson
          resolve:(RCTPromiseResolveBlock)resolve
           reject:(RCTPromiseRejectBlock)reject
{
  [_swift postEventWithName:name payloadJson:payloadJson resolve:resolve reject:reject];
}

- (void)respondToToolCall:(NSString *)callId resultJson:(NSString *)resultJson errorJson:(NSString *)errorJson
{
  [_swift respondToToolCallWithId:callId resultJson:resultJson errorJson:errorJson];
}

- (void)reportToolProgress:(NSString *)callId progress:(NSNumber *)progress message:(NSString *)message
{
  [_swift reportToolProgressWithId:callId progress:progress message:message];
}

- (NSString *)getState
{
  return [_swift getState];
}

- (NSString *)getSessionId
{
  return [_swift getSessionId];
}

- (NSString *)getRegisteredToolsJson
{
  return [_swift getRegisteredToolsJson];
}

#pragma mark - Constants

// Codegen special-cases `getConstants()` (legacy bridge constants export): the generated
// `NativeAppductSpec` protocol requires both `constantsToExport` and `getConstants`, mirroring
// e.g. RN core's `RCTAppState`. `[self getConstants]` reads the Swift/Bundle-backed build config
// each call rather than caching it, matching `getState`/`getSessionId` above.
- (facebook::react::ModuleConstants<JS::NativeAppduct::Constants::Builder>)constantsToExport
{
  return (facebook::react::ModuleConstants<JS::NativeAppduct::Constants::Builder>)[self getConstants];
}

- (facebook::react::ModuleConstants<JS::NativeAppduct::Constants::Builder>)getConstants
{
  NSDictionary<NSString *, id> *config = [_swift getConstants];
  return (facebook::react::ModuleConstants<JS::NativeAppduct::Constants::Builder>)facebook::react::typedConstants<JS::NativeAppduct::Constants>({
      .trust = (NSString *)config[@"trust"],
      .hasEmbeddedPins = [config[@"hasEmbeddedPins"] boolValue],
      .allowPrivateLanOnly = [config[@"allowPrivateLanOnly"] boolValue],
  });
}

#pragma mark - RCTInvalidating

- (void)invalidate
{
  [_swift invalidate];
}

@end

#endif

#import <React/RCTWebSocketModule.h>

#import <objc/runtime.h>
#import <stdint.h>
#import <string.h>

// React Native's iOS WebSocket keeps the server close reason, then reports
// code 1001 and "Stream end encountered" once the TCP stream is already
// closed. The parsed reason is still on the socket. Put it back so a bad
// token is reported as an auth failure.

static const NSInteger kStreamEndCloseCode = 1001;
static NSString *const kStreamEndCloseReason = @"Stream end encountered";

static NSString *ParsedCloseReason(id socket) {
    Ivar ivar = class_getInstanceVariable(object_getClass(socket), "_closeReason");
    if (ivar == NULL) {
        return nil;
    }
    const char *encoding = ivar_getTypeEncoding(ivar);
    if (encoding == NULL || encoding[0] != '@') {
        return nil;
    }
    id value = object_getIvar(socket, ivar);
    if (![value isKindOfClass:[NSString class]]) {
        return nil;
    }
    return value;
}

static int ParsedCloseCode(id socket) {
    Ivar ivar = class_getInstanceVariable(object_getClass(socket), "_closeCode");
    if (ivar == NULL) {
        return 0;
    }
    const char *encoding = ivar_getTypeEncoding(ivar);
    if (encoding == NULL || strcmp(encoding, @encode(int)) != 0) {
        return 0;
    }
    ptrdiff_t offset = ivar_getOffset(ivar);
    return *(int *)((uintptr_t)(__bridge void *)socket + offset);
}

@interface RCTWebSocketModule (CloseReason)
- (void)fj_webSocket:(id)webSocket didCloseWithCode:(NSInteger)code reason:(NSString *)reason wasClean:(BOOL)wasClean;
@end

@implementation RCTWebSocketModule (CloseReason)

- (void)fj_webSocket:(id)webSocket didCloseWithCode:(NSInteger)code reason:(NSString *)reason wasClean:(BOOL)wasClean {
    if (code == kStreamEndCloseCode && [reason isEqualToString:kStreamEndCloseReason]) {
        NSString *parsedReason = ParsedCloseReason(webSocket);
        int parsedCode = ParsedCloseCode(webSocket);
        if (parsedReason.length > 0) {
            reason = parsedReason;
            if (parsedCode > 0) {
                code = parsedCode;
            }
        }
    }
    [self fj_webSocket:webSocket didCloseWithCode:code reason:reason wasClean:wasClean];
}

@end

void FJInstallWebSocketCloseReason(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class cls = [RCTWebSocketModule class];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wundeclared-selector"
        SEL original = @selector(webSocket:didCloseWithCode:reason:wasClean:);
#pragma clang diagnostic pop
        SEL replacement = @selector(fj_webSocket:didCloseWithCode:reason:wasClean:);
        Method originalMethod = class_getInstanceMethod(cls, original);
        Method replacementMethod = class_getInstanceMethod(cls, replacement);
        if (originalMethod == NULL || replacementMethod == NULL) {
            return;
        }
        method_exchangeImplementations(originalMethod, replacementMethod);
    });
}

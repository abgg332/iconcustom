#import "ICC.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <CoreFoundation/CoreFoundation.h>
#import <string.h>

static __weak id ICCRegisteredManager;
static BOOL ICCRegistered;
static const char *ICCUnqualified(const char *type) {
    while (*type && strchr("rnNoORV", *type)) type++;
    return type;
}
static BOOL ICCMethodMatches(id object, SEL selector, char result, unsigned count) {
    if (!object) return NO;
    Method method = class_getInstanceMethod(object_getClass(object), selector);
    if (!method || method_getNumberOfArguments(method) != count + 2) return NO;
    char buffer[128] = {0};
    method_getReturnType(method, buffer, sizeof(buffer));
    if (*ICCUnqualified(buffer) != result) return NO;
    for (unsigned i = 2; i < count + 2; i++) {
        method_getArgumentType(method, i, buffer, sizeof(buffer));
        if (*ICCUnqualified(buffer) != '@') return NO;
    }
    return YES;
}
static id ICCObject(id object, NSString *name) {
    SEL selector = NSSelectorFromString(name);
    if (!ICCMethodMatches(object, selector, '@', 0)) return nil;
    @try { return ((id (*)(id, SEL))objc_msgSend)(object, selector); }
    @catch (__unused NSException *exception) { return nil; }
}
static BOOL ICCRegister(void) {
    if (!NSThread.isMainThread) return NO;
    Class managerClass = NSClassFromString(@"WCPluginsMgr");
    id manager = ICCObject(managerClass, @"sharedInstance");
    SEL registration = NSSelectorFromString(@"registerControllerWithTitle:version:controller:");
    if (!ICCMethodMatches(manager, registration, 'v', 3)) return NO;
    if (manager == ICCRegisteredManager) return YES;
    id models = ICCObject(manager, @"plugins");
    NSString *controllerName = NSStringFromClass(ICCSettingsController.class);
    if ([models isKindOfClass:NSArray.class]) {
        for (id model in [models copy]) {
            id controller = ICCObject(model, @"controller");
            if ([controller isKindOfClass:NSString.class] && [controller isEqualToString:controllerName]) {
                ICCRegisteredManager = manager; ICCRegistered = YES; return YES;
            }
        }
    }
    @try {
        ((void (*)(id, SEL, id, id, id))objc_msgSend)(manager, registration,
            @"DD的图标自定义", @"1.1.0", controllerName);
        ICCRegisteredManager = manager;
        ICCRegistered = YES;
        return YES;
    } @catch (__unused NSException *exception) { return NO; }
}
BOOL ICCIsRegistered(void) { return ICCRegistered && ICCRegisteredManager != nil; }
static void ICCDarwinChanged(__unused CFNotificationCenterRef center, __unused void *observer,
    __unused CFStringRef name, __unused const void *object, __unused CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{
        ICCReloadPreferences();
        [NSNotificationCenter.defaultCenter postNotificationName:ICCPreferencesChangedNotification object:nil];
    });
}
void ICCStartRegistration(void) {
    NSCAssert(NSThread.isMainThread, @"Start registration on main queue");
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        ICCReloadPreferences();
        for (NSNumber *delay in @[@0, @1, @3, @10]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                dispatch_get_main_queue(), ^{ ICCRegister(); ICCStartRuntime(); });
        }
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
                ICCRegister(); ICCStartRuntime(); ICCReloadPreferences(); ICCRefreshVisibleTargets();
            }];
        [NSNotificationCenter.defaultCenter addObserverForName:ICCPreferencesChangedNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
                ICCRefreshVisibleTargets();
            }];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
            ICCDarwinChanged, (__bridge CFStringRef)ICCPreferencesChangedNotification, NULL,
            CFNotificationSuspensionBehaviorCoalesce);
    });
}
static BOOL ICCAllowedBundle(NSString *identifier) {
    // Main WeChat plus multi-account / clone variants. The filter plist and this
    // gate must stay in sync; a clone must pass both to inject and register.
    static NSSet<NSString *> *allowed;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        allowed = [NSSet setWithArray:@[@"com.tencent.xin", @"com.tencent.wx",
            @"com.tencent.qy.xin", @"com.tencent.mm.xin"]];
    });
    return identifier && [allowed containsObject:identifier];
}
__attribute__((constructor)) static void ICCLoad(void) {
    @autoreleasepool {
        if (!ICCAllowedBundle(NSBundle.mainBundle.bundleIdentifier)) return;
        dispatch_async(dispatch_get_main_queue(), ^{ ICCStartRegistration(); });
    }
}

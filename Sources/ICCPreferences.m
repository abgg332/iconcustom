#import "ICC.h"
#import <CoreFoundation/CoreFoundation.h>
#import <dlfcn.h>
#import <math.h>

NSString *const ICCDomain = @"com.zuotian.iconcustom";
NSString *const ICCPreferencesChangedNotification = @"com.zuotian.iconcustom/ReloadPrefs";
// Predecessor packages. Read once for value import; never written back.
static NSString *const ICCLegacyCore = @"com.zuotian.customiconsize";
static NSString *const ICCLegacyExtra = @"com.zuotian.iconsizeex";
static NSString *const ICCSeededKey = @"seeded";
static NSDictionary<NSString *, id> *ICCValues;

// Seven independent switches. 100% = WeChat default.
// Avatars are capped at 125% (row height is fixed); every other icon at 150%.
static NSDictionary<NSString *, id> *ICCDefaults(void) {
    return @{ @"enabled": @NO,
              @"friendScale": @100, @"publicScale": @100,
              @"toolbarScale": @100, @"attachmentScale": @100,
              @"bottomScale": @100, @"menuScale": @100, @"globalScale": @100 };
}
static double ICCMaximum(NSString *key) {
    return ([key isEqualToString:@"friendScale"] || [key isEqualToString:@"publicScale"]) ? 125.0 : 150.0;
}
static NSNumber *ICCSanitize(NSString *key, id value) {
    if (![value isKindOfClass:NSNumber.class]) return nil;
    double number = [value doubleValue];
    if (!isfinite(number)) return nil;
    if ([key isEqualToString:@"enabled"]) return @(number != 0);
    if (!ICCDefaults()[key]) return nil;
    return @((long)round(fmax(50.0, fmin(ICCMaximum(key), number))));
}
static id ICCStored(NSString *domain, NSString *key) {
    CFPropertyListRef result = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                        (__bridge CFStringRef)domain);
    return result ? CFBridgingRelease(result) : nil;
}
static void ICCStore(NSString *domain, NSString *key, id value) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value,
                             (__bridge CFStringRef)domain);
}
// Import a value the user already tuned in a predecessor package. Invalid legacy
// values are ignored instead of failing the whole import.
static void ICCSeed(NSString *domain, NSString *from, NSString *to) {
    id raw = ICCStored(domain, from);
    if (!raw) return;
    NSNumber *sanitized = ICCSanitize(to, raw);
    if (!sanitized) return;
    ICCStore(ICCDomain, to, sanitized);
}
// Runs at most once per install. The marker survives reset, so a reset never
// re-imports predecessor values.
static void ICCSeedOnce(void) {
    if ([ICCStored(ICCDomain, ICCSeededKey) boolValue]) return;
    ICCSeed(ICCLegacyCore, @"enabled", @"enabled");
    ICCSeed(ICCLegacyCore, @"friendScale", @"friendScale");
    ICCSeed(ICCLegacyCore, @"publicScale", @"publicScale");
    ICCSeed(ICCLegacyCore, @"toolbarScale", @"toolbarScale");
    ICCSeed(ICCLegacyCore, @"attachmentScale", @"attachmentScale");
    ICCSeed(ICCLegacyExtra, @"bottomPercent", @"bottomScale");
    ICCSeed(ICCLegacyExtra, @"menuPercent", @"menuScale");
    ICCSeed(ICCLegacyExtra, @"globalPercent", @"globalScale");
    ICCStore(ICCDomain, ICCSeededKey, @YES);
    CFPreferencesAppSynchronize((__bridge CFStringRef)ICCDomain);
}
void ICCReloadPreferences(void) {
    ICCSeedOnce();
    NSMutableDictionary *values = [ICCDefaults() mutableCopy];
    CFPreferencesAppSynchronize((__bridge CFStringRef)ICCDomain);
    for (NSString *key in ICCDefaults()) {
        id object = ICCStored(ICCDomain, key);
        if (!object) continue;
        NSNumber *sanitized = ICCSanitize(key, object);
        if (sanitized) values[key] = sanitized;
    }
    @synchronized (ICCSettingsController.class) { ICCValues = [values copy]; }
}
NSDictionary<NSString *, id> *ICCPreferenceValues(void) {
    @synchronized (ICCSettingsController.class) {
        if (ICCValues) return ICCValues;
    }
    ICCReloadPreferences();
    @synchronized (ICCSettingsController.class) { return ICCValues; }
}
ICCConfig ICCCurrentConfig(void) {
    NSDictionary *values = ICCPreferenceValues();
    ICCConfig config = { [values[@"enabled"] boolValue],
        [values[@"friendScale"] doubleValue] / 100.0,
        [values[@"publicScale"] doubleValue] / 100.0,
        [values[@"toolbarScale"] doubleValue] / 100.0,
        [values[@"attachmentScale"] doubleValue] / 100.0,
        [values[@"bottomScale"] doubleValue] / 100.0,
        [values[@"menuScale"] doubleValue] / 100.0,
        [values[@"globalScale"] doubleValue] / 100.0 };
    return config;
}
static void ICCAnnounce(void) {
    void (^update)(void) = ^{
        [NSNotificationCenter.defaultCenter postNotificationName:ICCPreferencesChangedNotification object:nil];
    };
    if (NSThread.isMainThread) update(); else dispatch_async(dispatch_get_main_queue(), update);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)ICCPreferencesChangedNotification, NULL, NULL, true);
}
BOOL ICCSavePreference(NSString *key, id value) {
    NSNumber *sanitized = ICCSanitize(key, value);
    if (!sanitized) return NO;
    ICCStore(ICCDomain, key, sanitized);
    ICCStore(ICCDomain, ICCSeededKey, @YES);
    BOOL saved = CFPreferencesAppSynchronize((__bridge CFStringRef)ICCDomain);
    if (!saved) { ICCReloadPreferences(); return NO; }
    ICCReloadPreferences();
    ICCAnnounce();
    return YES;
}
BOOL ICCResetPreferences(void) {
    for (NSString *key in ICCDefaults()) CFPreferencesSetAppValue((__bridge CFStringRef)key, NULL,
        (__bridge CFStringRef)ICCDomain);
    CFPreferencesSetAppValue((__bridge CFStringRef)ICCSeededKey, (__bridge CFPropertyListRef)@YES,
                             (__bridge CFStringRef)ICCDomain);
    BOOL saved = CFPreferencesAppSynchronize((__bridge CFStringRef)ICCDomain);
    ICCReloadPreferences();
    ICCAnnounce();
    return saved;
}
NSBundle *ICCResourceBundle(void) {
    static NSBundle *bundle;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Dl_info info = {0};
        if (dladdr((const void *)&ICCResourceBundle, &info) == 0 || !info.dli_fname) return;
        NSString *library = [NSString stringWithUTF8String:info.dli_fname];
        for (NSUInteger i = 0; i < 3; i++) library = library.stringByDeletingLastPathComponent;
        NSString *path = [library stringByAppendingPathComponent:@"Application Support/IconCustom.bundle"];
        bundle = [NSBundle bundleWithPath:path];
    });
    return bundle;
}

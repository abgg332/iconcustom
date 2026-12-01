#import "ICC.h"
#import <CoreFoundation/CoreFoundation.h>
#import <dlfcn.h>
#import <math.h>

NSString *const ICCDomain = @"com.zuotian.iconcustom";
NSString *const ICCPreferencesChangedNotification = @"com.zuotian.iconcustom/ReloadPrefs";
NSString *const ICCNameRulesKey = @"nameRules";
NSString *const ICCDyeEnabledKey = @"dyeEnabled";
NSString *const ICCDyeModeKey = @"dyeMode";
NSString *const ICCDyeRandomColorsKey = @"dyeRandomColors";
NSString *const ICCDyeSpecificColorsKey = @"dyeSpecificColors";
NSString *const ICCDyeMapKey = @"dyeMap";
NSString *const ICCDyeWhitelistKey = @"dyeWhitelist";
NSUInteger const ICCDyeSlotCountValue = 8;
// Predecessor packages. Read once for value import; never written back.
static NSString *const ICCLegacyCore = @"com.zuotian.customiconsize";
static NSString *const ICCLegacyExtra = @"com.zuotian.iconsizeex";
static NSString *const ICCSeededKey = @"seeded";
static NSDictionary<NSString *, id> *ICCValues;

// Seven independent switches. 100% = WeChat default.
// Avatars are capped at 125% (row height is fixed); every other icon at 150%.
// Slugs for the nine general corner modules. Kept here (rather than only in the
// settings UI) so preference reload knows these keys are legitimate; without a
// default entry ICCReloadPreferences drops any saved value and switches flip back.
static NSArray<NSString *> *ICCCornerSlugs(void) {
    return @[@"avatar", @"album", @"search", @"slidemenu", @"moments",
             @"emoticon", @"inputtool", @"chatnavbar", @"inputbox"];
}
static NSDictionary<NSString *, id> *ICCDefaults(void) {
    NSMutableDictionary *defaults = [@{ @"enabled": @NO,
              @"friendScale": @100, @"publicScale": @100,
              @"toolbarScale": @100, @"attachmentScale": @100,
              @"bottomScale": @100, @"menuScale": @100, @"globalScale": @100,
              ICCNameRulesKey: @{},
              ICCDyeEnabledKey: @NO, ICCDyeModeKey: @0,
              ICCDyeRandomColorsKey: @[@"", @"", @"", @"", @"", @"", @"", @""],
              ICCDyeSpecificColorsKey: @[@"", @"", @"", @"", @"", @"", @"", @""],
              ICCDyeMapKey: @{}, ICCDyeWhitelistKey: @[],
              ICCBubbleEnabledKey: @NO, ICCBubbleRadiusKey: @14,
              ICCBubbleSenderLightKey: @"#95EC69FF", ICCBubbleSenderDarkKey: @"#4CAF50FF",
              ICCBubbleReceiverLightKey: @"#FFFFFFFF", ICCBubbleReceiverDarkKey: @"#2C2C2CFF",
              ICCBubbleKindsKey: @"",
              ICCListEnabledKey: @NO, ICCListRadiusKey: @18, ICCListMarginKey: @9,
              ICCListTopSpacingKey: @15, ICCListNormalSpacingKey: @15,
              ICCListBgLightKey: @"#FFFFFFFF", ICCListBgDarkKey: @"#191919FF",
              ICCListBorderEnabledKey: @NO, ICCListBorderWidthKey: @1,
              ICCListBorderLightKey: @"#E5E5E5FF", ICCListBorderDarkKey: @"#333333FF" } mutableCopy];
    for (NSString *slug in ICCCornerSlugs()) {
        defaults[[ICCCornerEnabledPrefix stringByAppendingString:slug]] = @NO;
        defaults[[ICCCornerRadiusPrefix stringByAppendingString:slug]] = @0;
        defaults[[ICCCornerBorderPrefix stringByAppendingString:slug]] = @NO;
        defaults[[ICCCornerBorderWidthPrefix stringByAppendingString:slug]] = @1;
        defaults[[ICCCornerColorPrefix stringByAppendingString:slug]] = @"";
    }
    return [defaults copy];
}
static double ICCMaximum(NSString *key) {
    return ([key isEqualToString:@"friendScale"] || [key isEqualToString:@"publicScale"]) ? 125.0 : 150.0;
}
// Icon resource names are matched case-insensitively after stripping directory,
// extension and @2x/@3x suffixes. No other transformation; never logged.
NSString *ICCNormalizeIconName(NSString *raw) {
    if (![raw isKindOfClass:NSString.class]) return nil;
    NSString *name = [raw lastPathComponent];
    name = [name stringByDeletingPathExtension];
    if ([name hasSuffix:@"@2x"] || [name hasSuffix:@"@3x"])
        name = [name substringToIndex:name.length - 3];
    name = [name lowercaseString];
    if (!name.length || name.length > 120) return nil;
    NSMutableCharacterSet *allowed = [NSMutableCharacterSet alphanumericCharacterSet];
    [allowed addCharactersInString:@"_-"];
    NSCharacterSet *alnum = [NSCharacterSet alphanumericCharacterSet];
    BOOL hasAlnum = NO;
    for (NSUInteger i = 0; i < name.length; ++i) {
        unichar ch = [name characterAtIndex:i];
        if (![allowed characterIsMember:ch]) return nil;
        if ([alnum characterIsMember:ch]) hasAlnum = YES;
    }
    return hasAlnum ? name : nil;
}
NSUInteger ICCDyeSlotCount(void) { return ICCDyeSlotCountValue; }

// Accept #RGB / #RRGGBB / #RRGGBBAA, normalize to #RRGGBBAA. Nil on anything else.
NSString *ICCDyeNormalizeHex(NSString *raw) {
    if (![raw isKindOfClass:NSString.class]) return nil;
    NSString *text = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (text.length && [text characterAtIndex:0] == '#') text = [text substringFromIndex:1];
    NSUInteger length = text.length;
    if (length != 3 && length != 6 && length != 8) return nil;
    NSCharacterSet *hex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"];
    for (NSUInteger i = 0; i < length; ++i)
        if (![hex characterIsMember:[text characterAtIndex:i]]) return nil;
    NSString *expanded;
    if (length == 3) {
        unichar r = [text characterAtIndex:0], g = [text characterAtIndex:1], b = [text characterAtIndex:2];
        expanded = [NSString stringWithFormat:@"%c%c%c%c%c%c", r, r, g, g, b, b];
    } else expanded = text;
    if (expanded.length == 6) expanded = [expanded stringByAppendingString:@"FF"];
    return [@"#" stringByAppendingString:[expanded lowercaseString]];
}
BOOL ICCDyeIsValidHex(NSString *raw) { return ICCDyeNormalizeHex(raw) != nil; }

static NSArray *ICCSanitizeColorSlots(id value) {
    if (![value isKindOfClass:NSArray.class]) return nil;
    NSMutableArray *result = [NSMutableArray arrayWithCapacity:ICCDyeSlotCountValue];
    NSArray *input = (NSArray *)value;
    for (NSUInteger i = 0; i < ICCDyeSlotCountValue; ++i) {
        NSString *hex = i < input.count ? ICCDyeNormalizeHex(input[i]) : nil;
        [result addObject:hex ?: @""];
    }
    return [result copy];
}
static NSArray *ICCSanitizeNameArray(id value) {
    if (![value isKindOfClass:NSArray.class]) return nil;
    NSMutableArray *result = [NSMutableArray array];
    for (id raw in (NSArray *)value) {
        NSString *name = ICCNormalizeIconName(raw);
        if (!name || [result containsObject:name]) continue;
        [result addObject:name];
        if (result.count >= 200) break;
    }
    return [result copy];
}

static id ICCSanitize(NSString *key, id value) {
    if ([key hasPrefix:ICCCornerEnabledPrefix] || [key hasPrefix:ICCCornerBorderPrefix] ||
        [key isEqualToString:ICCBubbleEnabledKey] || [key isEqualToString:ICCListEnabledKey] ||
        [key isEqualToString:ICCListBorderEnabledKey]) {
        if (![value isKindOfClass:NSNumber.class]) return nil;
        return @([value boolValue]);
    }
    if ([key isEqualToString:ICCBubbleRadiusKey] || [key isEqualToString:ICCListRadiusKey] ||
        [key isEqualToString:ICCListMarginKey] || [key isEqualToString:ICCListTopSpacingKey] ||
        [key isEqualToString:ICCListNormalSpacingKey] || [key isEqualToString:ICCListBorderWidthKey] ||
        [key hasPrefix:ICCCornerRadiusPrefix] || [key hasPrefix:ICCCornerBorderWidthPrefix]) {
        if (![value isKindOfClass:NSNumber.class]) return nil;
        double number = [value doubleValue];
        if (number < 0 || number > 200) return nil;
        return @(number);
    }
    if ([key hasPrefix:ICCCornerColorPrefix] || [key isEqualToString:ICCBubbleSenderLightKey] ||
        [key isEqualToString:ICCBubbleSenderDarkKey] || [key isEqualToString:ICCBubbleReceiverLightKey] ||
        [key isEqualToString:ICCBubbleReceiverDarkKey] || [key isEqualToString:ICCListBgLightKey] ||
        [key isEqualToString:ICCListBgDarkKey] || [key isEqualToString:ICCListBorderLightKey] ||
        [key isEqualToString:ICCListBorderDarkKey]) {
        // An empty color means "no explicit color"; keep it so the "clear color"
        // action can persist. Non-empty values must be valid hex.
        if ([value isKindOfClass:NSString.class] && [((NSString *)value) isEqualToString:@""]) return @"";
        return ICCDyeNormalizeHex(value) ?: nil;
    }
    if ([key isEqualToString:ICCBubbleKindsKey]) {
        if (![value isKindOfClass:NSString.class]) return nil;
        NSString *text = [(NSString *)value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        return text.length > 200 ? nil : text;
    }
    if ([key isEqualToString:ICCDyeEnabledKey] || [key isEqualToString:ICCDyeModeKey]) {
        if (![value isKindOfClass:NSNumber.class]) return nil;
        long number = [value longValue];
        if ([key isEqualToString:ICCDyeEnabledKey]) return @(number != 0);
        return @(number == 1 ? 1 : 0);
    }
    if ([key isEqualToString:ICCDyeRandomColorsKey] || [key isEqualToString:ICCDyeSpecificColorsKey])
        return ICCSanitizeColorSlots(value);
    if ([key isEqualToString:ICCDyeWhitelistKey]) return ICCSanitizeNameArray(value);
    if ([key isEqualToString:ICCDyeMapKey]) {
        if (![value isKindOfClass:NSDictionary.class]) return nil;
        NSMutableDictionary *clean = [NSMutableDictionary dictionary];
        for (NSString *raw in (NSDictionary *)value) {
            NSString *name = ICCNormalizeIconName(raw);
            NSString *hex = ICCDyeNormalizeHex(((NSDictionary *)value)[raw]);
            if (!name || !hex) continue;
            clean[name] = hex;
            if (clean.count >= 200) break;
        }
        return [clean copy];
    }
    if ([key isEqualToString:ICCNameRulesKey]) {
        if (![value isKindOfClass:NSDictionary.class]) return nil;
        NSMutableDictionary *clean = [NSMutableDictionary dictionary];
        for (NSString *raw in (NSDictionary *)value) {
            NSString *name = ICCNormalizeIconName(raw);
            id number = ((NSDictionary *)value)[raw];
            if (!name || ![number isKindOfClass:NSNumber.class]) continue;
            double percent = [number doubleValue];
            if (!isfinite(percent)) continue;
            // The per-name whitelist is deliberately independent from the global
            // sliders: each icon can be scaled on its own across a wide range.
            clean[name] = @((long)round(fmax(10.0, fmin(500.0, percent))));
            if (clean.count >= 500) break;
        }
        return [clean copy];
    }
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
    id sanitized = ICCSanitize(to, raw);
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
        id sanitized = ICCSanitize(key, object);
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
NSInteger ICCNameRulePercent(NSString *normalizedName) {
    NSString *key = ICCNormalizeIconName(normalizedName);
    if (!key) return 0;
    NSDictionary *rules = ICCPreferenceValues()[ICCNameRulesKey];
    if (![rules isKindOfClass:NSDictionary.class]) return 0;
    id value = rules[key];
    return [value isKindOfClass:NSNumber.class] ? [value integerValue] : 0;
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
    id sanitized = ICCSanitize(key, value);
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
        NSString *path = [library stringByAppendingPathComponent:@"Application Support/DD的图标自定义.bundle"];
        bundle = [NSBundle bundleWithPath:path];
    });
    return bundle;
}

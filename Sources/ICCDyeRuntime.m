// IconCustom SVG dye runtime: ported "dye bin" feature.
// Hooks MMThemeManager SVG image factories and substitutes the requested color
// with a user-configured one. Fail-closed: a method is hooked only after its
// Objective-C signature is verified; otherwise it is left untouched.
// No logging, no view/text/contact sampling, no class-name enumeration exported.
#import "ICC.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <UIKit/UIKit.h>
#import <substrate.h>
#import <string.h>
#import <stdint.h>

typedef NS_ENUM(NSUInteger, ICCDyeMode) { ICCDyeModeRandom = 0, ICCDyeModeSpecific = 1 };

typedef struct {
    uint64_t entered, hooked, nameMissing, whitelisted, mapped, slotPicked,
             colorBuilt, colorFailed, origCalled, disabled;
} ICCDyeDiag;
static ICCDyeDiag ICCDyeStats;
static void ICCDyeCount(uint64_t *value) {
    @synchronized (ICCSettingsController.class) {
        if (*value != UINT64_MAX) ++*value;
    }
}

// Original IMP slots. Each is filled only after signature verification.
static IMP ICCDyeOrigNamedColor;              // svgImageNamed:color:
static IMP ICCDyeOrigNamedColorIgnore;        // svgImageNamed:color:ignoreNotFound:
static IMP ICCDyeOrigSizeColor;               // svgImageNamed:size:color:
static IMP ICCDyeOrigFull;                    // svgImageNamed:size:color:alpha:angle:ignoreNotFound:
static IMP ICCDyeOrigSVGNamedColor;           // WCSVGImage imageNamed:color:
static IMP ICCDyeOrigSVGNamedColorAlpha;      // WCSVGImage imageNamed:color:alpha:
static IMP ICCDyeOrigSVGSizeAlphaRotate;      // WCSVGImage imageNamed:size:color:alpha:rotate: (int rotate)
static IMP ICCDyeOrigSVGSizeAlphaRotateD;     // same selector, double rotate encoding
static BOOL ICCDyeInstalled;

static const char *ICCUnqualifiedType(const char *type) {
    while (*type && strchr("rnNoORV", *type)) type++;
    return type;
}

// Stable, deterministic FNV-1a over the normalized icon name. Same name always
// maps to the same bucket; no randomness that could shift between launches.
static NSUInteger ICCStableBucket(NSString *name) {
    NSUInteger hash = 1469598103934665603ULL;
    const char *bytes = name.UTF8String;
    for (size_t i = 0; bytes && bytes[i]; ++i) {
        hash ^= (unsigned char)bytes[i];
        hash *= 1099511628211ULL;
    }
    return hash;
}

// Resolve the replacement color (normalized #RRGGBBAA) for an icon name, or nil
// to keep the original color. Whitelist always wins (keeps original).
static NSString *ICCDyeColorForName(NSString *rawName) {
    ICCDyeCount(&ICCDyeStats.entered);
    NSDictionary *values = ICCPreferenceValues();
    if (![values[ICCDyeEnabledKey] boolValue]) { ICCDyeCount(&ICCDyeStats.disabled); return nil; }
    NSString *name = ICCNormalizeIconName(rawName);
    if (!name) { ICCDyeCount(&ICCDyeStats.nameMissing); return nil; }

    NSArray *whitelist = values[ICCDyeWhitelistKey];
    if ([whitelist isKindOfClass:NSArray.class] && [whitelist containsObject:name]) {
        ICCDyeCount(&ICCDyeStats.whitelisted);
        return nil;
    }

    NSInteger mode = [values[ICCDyeModeKey] integerValue];
    if (mode == ICCDyeModeSpecific) {
        NSDictionary *map = values[ICCDyeMapKey];
        NSString *hex = [map isKindOfClass:NSDictionary.class] ? map[name] : nil;
        hex = ICCDyeNormalizeHex(hex);
        if (hex) { ICCDyeCount(&ICCDyeStats.mapped); return hex; }
        return nil;
    }

    // Random mode: pick among the enabled random slots by stable bucket.
    NSArray *slots = values[ICCDyeRandomColorsKey];
    if (![slots isKindOfClass:NSArray.class]) return nil;
    NSMutableArray *valid = [NSMutableArray array];
    for (id raw in slots) {
        NSString *hex = ICCDyeNormalizeHex(raw);
        if (hex) [valid addObject:hex];
    }
    if (!valid.count) return nil;
    NSUInteger index = ICCStableBucket(name) % valid.count;
    ICCDyeCount(&ICCDyeStats.slotPicked);
    return valid[index];
}

// Color object cache keyed by normalized hex string. UIColor creation is cheap
// but caching also guarantees a stable object identity for the same color.
static NSMutableDictionary<NSString *, UIColor *> *ICCDyeColorCache;
static UIColor *ICCDyeUIColor(NSString *hex) {
    UIColor *color = ICCDyeColorCache[hex];
    if (color) return color;
    unsigned long long value = 0;
    NSScanner *scanner = [NSScanner scannerWithString:[hex stringByReplacingOccurrencesOfString:@"#" withString:@""]];
    if (![scanner scanHexLongLong:&value]) { ICCDyeCount(&ICCDyeStats.colorFailed); return nil; }
    unsigned a = (unsigned)((value >> 24) & 0xFF);
    unsigned r = (unsigned)((value >> 16) & 0xFF);
    unsigned g = (unsigned)((value >> 8) & 0xFF);
    unsigned b = (unsigned)(value & 0xFF);
    color = [UIColor colorWithRed:r / 255.0 green:g / 255.0 blue:b / 255.0 alpha:a / 255.0];
    if (!color) { ICCDyeCount(&ICCDyeStats.colorFailed); return nil; }
    if (!ICCDyeColorCache) ICCDyeColorCache = [NSMutableDictionary dictionary];
    ICCDyeColorCache[hex] = color;
    ICCDyeCount(&ICCDyeStats.colorBuilt);
    return color;
}

// Replace the color argument with a configured UIColor when applicable.
static id ICCDyeResolveColor(id name, id originalColor) {
    NSString *hex = ICCDyeColorForName([name isKindOfClass:NSString.class] ? (NSString *)name : nil);
    if (!hex) return originalColor;
    UIColor *replacement = ICCDyeUIColor(hex);
    return replacement ?: originalColor;
}

// ---- Hook functions. Signatures match the verified MMThemeManager methods. ----
static UIImage *ICCDyeHookNamedColor(id self, SEL cmd, NSString *name, id color) {
    id resolved = ICCDyeResolveColor(name, color);
    ICCDyeCount(&ICCDyeStats.origCalled);
    return ((UIImage *(*)(id, SEL, NSString *, id))ICCDyeOrigNamedColor)(self, cmd, name, resolved);
}
static UIImage *ICCDyeHookNamedColorIgnore(id self, SEL cmd, NSString *name, id color, BOOL ignore) {
    id resolved = ICCDyeResolveColor(name, color);
    ICCDyeCount(&ICCDyeStats.origCalled);
    return ((UIImage *(*)(id, SEL, NSString *, id, BOOL))ICCDyeOrigNamedColorIgnore)(self, cmd, name, resolved, ignore);
}
static UIImage *ICCDyeHookSizeColor(id self, SEL cmd, NSString *name, CGSize size, id color) {
    id resolved = ICCDyeResolveColor(name, color);
    ICCDyeCount(&ICCDyeStats.origCalled);
    return ((UIImage *(*)(id, SEL, NSString *, CGSize, id))ICCDyeOrigSizeColor)(self, cmd, name, size, resolved);
}
static UIImage *ICCDyeHookFull(id self, SEL cmd, NSString *name, CGSize size, id color,
                               double alpha, int angle, BOOL ignore) {
    id resolved = ICCDyeResolveColor(name, color);
    ICCDyeCount(&ICCDyeStats.origCalled);
    return ((UIImage *(*)(id, SEL, NSString *, CGSize, id, double, int, BOOL))ICCDyeOrigFull)(
        self, cmd, name, size, resolved, alpha, angle, ignore);
}
// WCSVGImage direct calls (bypassing MMThemeManager) — e.g. bottom tab icons.
static UIImage *ICCDyeHookSVGNamedColor(id self, SEL cmd, NSString *name, id color) {
    id resolved = ICCDyeResolveColor(name, color);
    ICCDyeCount(&ICCDyeStats.origCalled);
    UIImage *image = ((UIImage *(*)(id, SEL, NSString *, id))ICCDyeOrigSVGNamedColor)(self, cmd, name, resolved);
    ICCAssociateIconName(image, name);
    return image;
}
static UIImage *ICCDyeHookSVGNamedColorAlpha(id self, SEL cmd, NSString *name, id color, double alpha) {
    id resolved = ICCDyeResolveColor(name, color);
    ICCDyeCount(&ICCDyeStats.origCalled);
    UIImage *image = ((UIImage *(*)(id, SEL, NSString *, id, double))ICCDyeOrigSVGNamedColorAlpha)(self, cmd, name, resolved, alpha);
    ICCAssociateIconName(image, name);
    return image;
}
// Bottom-tab and other sized theme icons: WCSVGImage imageNamed:size:color:alpha:rotate:.
// Two ABI variants are supported (int or double rotate); each hooks only after its
// exact encoding is verified.
static UIImage *ICCDyeHookSVGSizeAlphaRotate(id self, SEL cmd, NSString *name, CGSize size, id color, double alpha, int rotate) {
    id resolved = ICCDyeResolveColor(name, color);
    ICCDyeCount(&ICCDyeStats.origCalled);
    UIImage *image = ((UIImage *(*)(id, SEL, NSString *, CGSize, id, double, int))ICCDyeOrigSVGSizeAlphaRotate)(self, cmd, name, size, resolved, alpha, rotate);
    ICCAssociateIconName(image, name);
    return image;
}
static UIImage *ICCDyeHookSVGSizeAlphaRotateD(id self, SEL cmd, NSString *name, CGSize size, id color, double alpha, double rotate) {
    id resolved = ICCDyeResolveColor(name, color);
    ICCDyeCount(&ICCDyeStats.origCalled);
    UIImage *image = ((UIImage *(*)(id, SEL, NSString *, CGSize, id, double, double))ICCDyeOrigSVGSizeAlphaRotateD)(self, cmd, name, size, resolved, alpha, rotate);
    ICCAssociateIconName(image, name);
    return image;
}

// Verify a method's argument type codes against an expected pattern.
// Pattern chars: '@' object, '{' struct, 'd' double, 'i' int, 'B' bool, 'v' void.
static BOOL ICCDyeMethodMatches(Class cls, SEL sel, const char *returnCode,
                                const char *argCodes, unsigned argCount) {
    Method method = class_getInstanceMethod(cls, sel);
    if (!method || method_getNumberOfArguments(method) != argCount + 2) return NO;
    char buffer[128] = {0};
    method_getReturnType(method, buffer, sizeof(buffer));
    if (*ICCUnqualifiedType(buffer) != returnCode[0]) return NO;
    for (unsigned i = 0; i < argCount; ++i) {
        memset(buffer, 0, sizeof(buffer));
        method_getArgumentType(method, i + 2, buffer, sizeof(buffer));
        char actual = *ICCUnqualifiedType(buffer);
        char expected = argCodes[i];
        if (actual == expected) continue;
        // BOOL encodes as 'B' (bool) or 'c' (signed char) depending on SDK.
        if ((expected == 'B' || expected == 'c') && (actual == 'B' || actual == 'c')) continue;
        return NO;
    }
    return YES;
}

// Class methods live on the metaclass: resolve the object that actually owns
// the implementation before hooking, otherwise the hook silently misses.
static Class ICCDyeHookTarget(Class cls, SEL sel) {
    if (cls && class_getInstanceMethod(cls, sel)) return cls;
    Class meta = cls ? object_getClass(cls) : Nil;
    if (meta && class_getInstanceMethod(meta, sel)) return meta;
    return Nil;
}

void ICCStartDyeRuntime(void) {
    if (ICCDyeInstalled) return;
    Class manager = objc_getClass("MMThemeManager");

    SEL full = sel_registerName("svgImageNamed:size:color:alpha:angle:ignoreNotFound:");
    Class fullTarget = ICCDyeHookTarget(manager, full);
    // @ : @ {CGSize=dd} @ d i B  -> object, object, object, struct, object, double, int, bool
    if (fullTarget && !ICCDyeOrigFull && ICCDyeMethodMatches(fullTarget, full, "@", "@{@diB", 6)) {
        MSHookMessageEx(fullTarget, full, (IMP)ICCDyeHookFull, &ICCDyeOrigFull);
        if (ICCDyeOrigFull) ICCDyeCount(&ICCDyeStats.hooked);
    }

    SEL sizeColor = sel_registerName("svgImageNamed:size:color:");
    Class sizeColorTarget = ICCDyeHookTarget(manager, sizeColor);
    if (sizeColorTarget && !ICCDyeOrigSizeColor && ICCDyeMethodMatches(sizeColorTarget, sizeColor, "@", "@{@", 3)) {
        MSHookMessageEx(sizeColorTarget, sizeColor, (IMP)ICCDyeHookSizeColor, &ICCDyeOrigSizeColor);
        if (ICCDyeOrigSizeColor) ICCDyeCount(&ICCDyeStats.hooked);
    }

    SEL namedColorIgnore = sel_registerName("svgImageNamed:color:ignoreNotFound:");
    Class namedColorIgnoreTarget = ICCDyeHookTarget(manager, namedColorIgnore);
    if (namedColorIgnoreTarget && !ICCDyeOrigNamedColorIgnore &&
        ICCDyeMethodMatches(namedColorIgnoreTarget, namedColorIgnore, "@", "@@B", 3)) {
        MSHookMessageEx(namedColorIgnoreTarget, namedColorIgnore, (IMP)ICCDyeHookNamedColorIgnore, &ICCDyeOrigNamedColorIgnore);
        if (ICCDyeOrigNamedColorIgnore) ICCDyeCount(&ICCDyeStats.hooked);
    }

    SEL namedColor = sel_registerName("svgImageNamed:color:");
    Class namedColorTarget = ICCDyeHookTarget(manager, namedColor);
    if (namedColorTarget && !ICCDyeOrigNamedColor && ICCDyeMethodMatches(namedColorTarget, namedColor, "@", "@@", 2)) {
        MSHookMessageEx(namedColorTarget, namedColor, (IMP)ICCDyeHookNamedColor, &ICCDyeOrigNamedColor);
        if (ICCDyeOrigNamedColor) ICCDyeCount(&ICCDyeStats.hooked);
    }

    // Direct WCSVGImage factories: some surfaces (bottom tab icons among them)
    // build SVG images without going through MMThemeManager.
    Class svg = objc_getClass("WCSVGImage");
    SEL svgNamedColor = sel_registerName("imageNamed:color:");
    Class svgNamedColorTarget = ICCDyeHookTarget(svg, svgNamedColor);
    if (svgNamedColorTarget && !ICCDyeOrigSVGNamedColor &&
        ICCDyeMethodMatches(svgNamedColorTarget, svgNamedColor, "@", "@@", 2)) {
        MSHookMessageEx(svgNamedColorTarget, svgNamedColor, (IMP)ICCDyeHookSVGNamedColor, &ICCDyeOrigSVGNamedColor);
        if (ICCDyeOrigSVGNamedColor) ICCDyeCount(&ICCDyeStats.hooked);
    }
    SEL svgNamedColorAlpha = sel_registerName("imageNamed:color:alpha:");
    Class svgNamedColorAlphaTarget = ICCDyeHookTarget(svg, svgNamedColorAlpha);
    if (svgNamedColorAlphaTarget && !ICCDyeOrigSVGNamedColorAlpha &&
        ICCDyeMethodMatches(svgNamedColorAlphaTarget, svgNamedColorAlpha, "@", "@@d", 3)) {
        MSHookMessageEx(svgNamedColorAlphaTarget, svgNamedColorAlpha, (IMP)ICCDyeHookSVGNamedColorAlpha, &ICCDyeOrigSVGNamedColorAlpha);
        if (ICCDyeOrigSVGNamedColorAlpha) ICCDyeCount(&ICCDyeStats.hooked);
    }
    // Sized theme icons (bottom tab among them). The dye warehouse hooks this
    // WCSVGImage class method; both rotate encodings are tried fail-closed.
    SEL sizeAlphaRotate = sel_registerName("imageNamed:size:color:alpha:rotate:");
    Class sizeAlphaRotateTarget = ICCDyeHookTarget(svg, sizeAlphaRotate);
    if (sizeAlphaRotateTarget && !ICCDyeOrigSVGSizeAlphaRotate &&
        ICCDyeMethodMatches(sizeAlphaRotateTarget, sizeAlphaRotate, "@", "@{@di", 5)) {
        MSHookMessageEx(sizeAlphaRotateTarget, sizeAlphaRotate, (IMP)ICCDyeHookSVGSizeAlphaRotate, &ICCDyeOrigSVGSizeAlphaRotate);
        if (ICCDyeOrigSVGSizeAlphaRotate) ICCDyeCount(&ICCDyeStats.hooked);
    } else if (sizeAlphaRotateTarget && !ICCDyeOrigSVGSizeAlphaRotateD &&
        ICCDyeMethodMatches(sizeAlphaRotateTarget, sizeAlphaRotate, "@", "@{@dd", 5)) {
        MSHookMessageEx(sizeAlphaRotateTarget, sizeAlphaRotate, (IMP)ICCDyeHookSVGSizeAlphaRotateD, &ICCDyeOrigSVGSizeAlphaRotateD);
        if (ICCDyeOrigSVGSizeAlphaRotateD) ICCDyeCount(&ICCDyeStats.hooked);
    }

    ICCDyeInstalled = YES;
}

NSDictionary<NSString *, id> *ICCDyeRuntimeStatus(void) {
    NSDictionary *values = ICCPreferenceValues();
    NSArray *random = values[ICCDyeRandomColorsKey];
    NSArray *specific = values[ICCDyeSpecificColorsKey];
    NSDictionary *map = values[ICCDyeMapKey];
    NSArray *whitelist = values[ICCDyeWhitelistKey];
    NSUInteger randomActive = 0, specificActive = 0;
    for (NSString *hex in (NSArray *)random ?: @[]) if (ICCDyeIsValidHex(hex)) randomActive++;
    for (NSString *hex in (NSArray *)specific ?: @[]) if (ICCDyeIsValidHex(hex)) specificActive++;
    return @{
        @"enabled": @([values[ICCDyeEnabledKey] boolValue]),
        @"mode": @([values[ICCDyeModeKey] integerValue]),
        @"installed": @(ICCDyeInstalled),
        @"hooks": @{
            @"svgImageNamed:color:": @(ICCDyeOrigNamedColor != NULL),
            @"svgImageNamed:color:ignoreNotFound:": @(ICCDyeOrigNamedColorIgnore != NULL),
            @"svgImageNamed:size:color:": @(ICCDyeOrigSizeColor != NULL),
            @"svgImageNamed:size:color:alpha:angle:ignoreNotFound:": @(ICCDyeOrigFull != NULL),
            @"WCSVGImage.imageNamed:color:": @(ICCDyeOrigSVGNamedColor != NULL),
            @"WCSVGImage.imageNamed:color:alpha:": @(ICCDyeOrigSVGNamedColorAlpha != NULL),
            @"WCSVGImage.imageNamed:size:color:alpha:rotate": @(ICCDyeOrigSVGSizeAlphaRotate != NULL || ICCDyeOrigSVGSizeAlphaRotateD != NULL)
        },
        @"randomSlotsActive": @(randomActive),
        @"specificSlotsActive": @(specificActive),
        @"mapEntries": @([map isKindOfClass:NSDictionary.class] ? ((NSDictionary *)map).count : 0),
        @"whitelistEntries": @([whitelist isKindOfClass:NSArray.class] ? ((NSArray *)whitelist).count : 0),
        @"cacheSize": @(ICCDyeColorCache ? ICCDyeColorCache.count : 0),
        @"counters": @{
            @"entered": @(ICCDyeStats.entered), @"hooked": @(ICCDyeStats.hooked),
            @"whitelisted": @(ICCDyeStats.whitelisted), @"mapped": @(ICCDyeStats.mapped),
            @"slotPicked": @(ICCDyeStats.slotPicked), @"colorBuilt": @(ICCDyeStats.colorBuilt),
            @"colorFailed": @(ICCDyeStats.colorFailed), @"origCalled": @(ICCDyeStats.origCalled),
            @"disabled": @(ICCDyeStats.disabled), @"nameMissing": @(ICCDyeStats.nameMissing)
        }
    };
}

void ICCDyeResetColorCache(void) {
    @synchronized (ICCSettingsController.class) {
        ICCDyeColorCache = nil;
    }
}

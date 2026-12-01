// Visual feature runtime: bubble corners, list corners, and the general corner
// settings ported from WcMax. Every hook is fail-closed: it is installed only
// when the target class exists and the method signature matches expectations.
#import "ICC.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <QuartzCore/QuartzCore.h>
#import <substrate.h>
#include <string.h>

// ---------------- preference keys ----------------
NSString *const ICCBubbleEnabledKey = @"bubbleCornerEnabled";
NSString *const ICCBubbleRadiusKey = @"bubbleCornerRadius";
NSString *const ICCBubbleSenderLightKey = @"bubbleSenderLight";
NSString *const ICCBubbleSenderDarkKey = @"bubbleSenderDark";
NSString *const ICCBubbleReceiverLightKey = @"bubbleReceiverLight";
NSString *const ICCBubbleReceiverDarkKey = @"bubbleReceiverDark";
NSString *const ICCBubbleKindsKey = @"bubbleKinds"; // comma separated enabled kinds

NSString *const ICCListEnabledKey = @"listCornerEnabled";
NSString *const ICCListRadiusKey = @"listCornerRadius";
NSString *const ICCListMarginKey = @"listCornerMargin";
NSString *const ICCListTopSpacingKey = @"listTopSpacing";
NSString *const ICCListNormalSpacingKey = @"listNormalSpacing";
NSString *const ICCListBgLightKey = @"listBgLight";
NSString *const ICCListBgDarkKey = @"listBgDark";
NSString *const ICCListBorderEnabledKey = @"listBorderEnabled";
NSString *const ICCListBorderWidthKey = @"listBorderWidth";
NSString *const ICCListBorderLightKey = @"listBorderLight";
NSString *const ICCListBorderDarkKey = @"listBorderDark";

NSString *const ICCCornerEnabledPrefix = @"cornerEnabled_";
NSString *const ICCCornerRadiusPrefix = @"cornerRadius_";
NSString *const ICCCornerBorderPrefix = @"cornerBorder_";
NSString *const ICCCornerBorderWidthPrefix = @"cornerBorderWidth_";
NSString *const ICCCornerColorPrefix = @"cornerColor_";

static char ICCVisualAppliedKey;   // holds the last-applied signature string
static char ICCVisualSlugKey;      // holds the module slug
static char ICCVisualOriginalKey;  // holds original layer state for restore
static NSHashTable<UIView *> *ICCVisualViews;
static NSMutableDictionary<NSString *, NSNumber *> *ICCHookStats;

// Default radii, mirrors the per-module values used by the layout hooks.
static CGFloat ICCDefaultRadius(NSString *slug) {
    if ([slug isEqualToString:@"avatar"]) return 0;
    if ([slug isEqualToString:@"album"]) return 16;
    if ([slug isEqualToString:@"search"]) return 12;
    if ([slug isEqualToString:@"slidemenu"]) return 14;
    if ([slug isEqualToString:@"moments"]) return 12;
    if ([slug isEqualToString:@"emoticon"]) return 10;
    if ([slug isEqualToString:@"inputtool"]) return 12;
    if ([slug isEqualToString:@"chatnavbar"]) return 12;
    if ([slug isEqualToString:@"inputbox"]) return 10;
    return 0;
}

static void ICCBump(NSString *name, BOOL ok) {
    if (!ICCHookStats) ICCHookStats = [NSMutableDictionary dictionary];
    ICCHookStats[name] = @(ok ? ((ICCHookStats[name] ?: @0).unsignedIntegerValue + 1)
                              : (ICCHookStats[name] ?: @0).unsignedIntegerValue);
}

static BOOL ICCIsDark(void) {
    if (@available(iOS 13.0, *)) {
        UITraitCollection *traits = UIScreen.mainScreen.traitCollection;
        return traits.userInterfaceStyle == UIUserInterfaceStyleDark;
    }
    return NO;
}

static UIColor *ICCHexColor(id value, UIColor *fallback) {
    if (![value isKindOfClass:NSString.class]) return fallback;
    NSString *hex = ICCDyeNormalizeHex((NSString *)value);
    if (!hex || hex.length != 9) return fallback;
    unsigned int rgb = 0, alpha = 0;
    [[NSScanner scannerWithString:[hex substringWithRange:NSMakeRange(1, 6)]] scanHexInt:&rgb];
    [[NSScanner scannerWithString:[hex substringWithRange:NSMakeRange(7, 2)]] scanHexInt:&alpha];
    return [UIColor colorWithRed:((rgb >> 16) & 0xff) / 255.0
                           green:((rgb >> 8) & 0xff) / 255.0
                            blue:(rgb & 0xff) / 255.0
                           alpha:alpha / 255.0];
}

// Restore the layer state captured before we first touched this view.
static void ICCRestoreCorner(UIView *view) {
    NSDictionary *original = objc_getAssociatedObject(view, &ICCVisualOriginalKey);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if ([original isKindOfClass:NSDictionary.class]) {
        view.layer.cornerRadius = [original[@"radius"] floatValue];
        view.layer.masksToBounds = [original[@"masks"] boolValue];
        view.layer.borderWidth = [original[@"borderWidth"] floatValue];
        id bc = original[@"borderColor"];
        view.layer.borderColor = [bc isKindOfClass:UIColor.class] ? ((UIColor *)bc).CGColor : NULL;
        if (@available(iOS 13.0, *)) view.layer.cornerCurve = (CACornerCurve)[original[@"curve"] integerValue];
    } else {
        view.layer.cornerRadius = 0;
        view.layer.masksToBounds = NO;
        view.layer.borderWidth = 0;
        view.layer.borderColor = NULL;
    }
    [CATransaction commit];
}

// Apply corner/border to a view. Tracks the last applied configuration so a
// setting change (radius/border/color/enable) takes effect immediately on the
// next layout pass, and disabling restores the original layer values.
static void ICCApplyCorner(UIView *view, NSString *slug, CGFloat defaultRadius) {
    if (!view || !view.layer) return;
    // Capture slug + original layer state once, so we can restore on disable.
    if (!objc_getAssociatedObject(view, &ICCVisualSlugKey)) {
        objc_setAssociatedObject(view, &ICCVisualSlugKey, slug, OBJC_ASSOCIATION_COPY_NONATOMIC);
        NSDictionary *original = @{ @"radius": @(view.layer.cornerRadius),
            @"masks": @(view.layer.masksToBounds),
            @"borderWidth": @(view.layer.borderWidth),
            @"borderColor": view.layer.borderColor ? (id)[UIColor colorWithCGColor:view.layer.borderColor] : (id)[NSNull null],
            @"curve": @(view.layer.cornerCurve) };
        objc_setAssociatedObject(view, &ICCVisualOriginalKey, original, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!ICCVisualViews) ICCVisualViews = [NSHashTable weakObjectsHashTable];
        [ICCVisualViews addObject:view];
    }
    NSDictionary *v = ICCPreferenceValues();
    NSString *enableKey = [ICCCornerEnabledPrefix stringByAppendingString:slug];
    NSString *signature = [NSString stringWithFormat:@"%@|%@|%@|%@|%@",
        v[enableKey] ?: @"0", v[[ICCCornerRadiusPrefix stringByAppendingString:slug]] ?: @"",
        v[[ICCCornerBorderPrefix stringByAppendingString:slug]] ?: @"0",
        v[[ICCCornerBorderWidthPrefix stringByAppendingString:slug]] ?: @"",
        v[[ICCCornerColorPrefix stringByAppendingString:slug]] ?: @""];
    if ([signature isEqualToString:objc_getAssociatedObject(view, &ICCVisualAppliedKey)]) return;
    objc_setAssociatedObject(view, &ICCVisualAppliedKey, signature, OBJC_ASSOCIATION_COPY_NONATOMIC);

    if (![v[enableKey] boolValue]) {
        ICCRestoreCorner(view);
        return;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGFloat radius = [v[[ICCCornerRadiusPrefix stringByAppendingString:slug]] floatValue];
    if (radius <= 0) radius = defaultRadius;
    if (radius <= 0) radius = MIN(view.bounds.size.width, view.bounds.size.height) / 2.0;
    BOOL border = [v[[ICCCornerBorderPrefix stringByAppendingString:slug]] boolValue];
    CGFloat width = [v[[ICCCornerBorderWidthPrefix stringByAppendingString:slug]] floatValue];
    UIColor *color = ICCHexColor(v[[ICCCornerColorPrefix stringByAppendingString:slug]], nil);
    view.layer.cornerRadius = radius;
    view.layer.cornerCurve = kCACornerCurveContinuous;
    view.layer.masksToBounds = YES;
    view.layer.borderWidth = border ? MAX(0, width) : 0;
    view.layer.borderColor = (border && color) ? color.CGColor : NULL;
    [CATransaction commit];
}

// ---------------- fail-closed hook installer ----------------
static BOOL ICCHook(id cls, BOOL meta, SEL sel, IMP hook, IMP *old, NSUInteger args, char returnCode, const char *argCodes) {
    // Already installed on an earlier pass: idempotent, but report NO so the
    // caller does not double-count the diagnostic bump.
    if (*old) return NO;
    Class target = meta ? object_getClass(cls) : cls;
    if (!target) return NO;
    Method m = class_getInstanceMethod(target, sel);
    if (!m || method_getNumberOfArguments(m) != args + 2) return NO;
    char type[128] = {0};
    method_getReturnType(m, type, sizeof(type));
    const char *cursor = type;
    while (*cursor == 'r' || *cursor == 'n' || *cursor == 'N' || *cursor == 'o' || *cursor == 'O' || *cursor == 'R' || *cursor == 'V') ++cursor;
    if (*cursor != returnCode) return NO;
    for (NSUInteger i = 0; i < args; ++i) {
        memset(type, 0, sizeof(type));
        method_getArgumentType(m, (unsigned)i + 2, type, sizeof(type));
        cursor = type;
        while (*cursor == 'r' || *cursor == 'n' || *cursor == 'N' || *cursor == 'o' || *cursor == 'O' || *cursor == 'R' || *cursor == 'V') ++cursor;
        if (*cursor == argCodes[i]) continue;
        BOOL bothInt = strchr("qilQIL", *cursor) && strchr("qilQIL", argCodes[i]);
        BOOL bothBool = (*cursor == 'B' || *cursor == 'c') && (argCodes[i] == 'B' || argCodes[i] == 'c');
        if (!bothInt && !bothBool) return NO;
    }
    MSHookMessageEx(target, sel, hook, old);
    return *old != NULL;
}

// ---------------- bubble corners ----------------
static IMP ICCBubbleInitOrig, ICCBubbleSetFrameOrig;
static IMP ICCBubbleGetImage1Orig, ICCBubbleGetImage2Orig, ICCBubbleGetImage3Orig;
static NSMutableDictionary<NSString *, UIImage *> *ICCBubbleImageCache;

static BOOL ICCBubbleKindAllowed(id name) {
    NSDictionary *v = ICCPreferenceValues();
    if (![v[ICCBubbleEnabledKey] boolValue]) return NO;
    id raw = v[ICCBubbleKindsKey];
    NSString *kinds = [raw isKindOfClass:NSString.class] ? (NSString *)raw : @"";
    if (!kinds.length) return YES;
    NSString *lower = [[name description] lowercaseString];
    for (NSString *part in [kinds componentsSeparatedByString:@","]) {
        NSString *key = [[part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] lowercaseString];
        if (key.length && [lower containsString:key]) return YES;
    }
    return NO;
}

static UIColor *ICCBubbleColor(void) {
    NSDictionary *v = ICCPreferenceValues();
    NSString *key = ICCIsDark() ? ICCBubbleReceiverDarkKey : ICCBubbleReceiverLightKey;
    return ICCHexColor(v[key], nil);
}

static id ICCBubbleInitHook(id self, SEL cmd, CGRect frame, id bg, NSInteger type, id separator) {
    id result = ((id (*)(id, SEL, CGRect, id, NSInteger, id))ICCBubbleInitOrig)(self, cmd, frame, bg, type, separator);
    NSDictionary *v = ICCPreferenceValues();
    if ([v[ICCBubbleEnabledKey] boolValue] && [result respondsToSelector:@selector(layer)]) {
        UIView *view = (UIView *)result;
        CGFloat radius = [v[ICCBubbleRadiusKey] floatValue];
        if (radius <= 0) radius = 14;
        UIColor *color = ICCBubbleColor();
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        view.layer.cornerRadius = radius;
        view.layer.cornerCurve = kCACornerCurveContinuous;
        view.layer.masksToBounds = YES;
        if (color) view.backgroundColor = color;
        [CATransaction commit];
    }
    return result;
}
static void ICCBubbleSetFrameHook(id self, SEL cmd, CGRect frame) {
    ((void (*)(id, SEL, CGRect))ICCBubbleSetFrameOrig)(self, cmd, frame);
    NSDictionary *v = ICCPreferenceValues();
    if (![v[ICCBubbleEnabledKey] boolValue]) return;
    UIView *view = (UIView *)self;
    CGFloat radius = [v[ICCBubbleRadiusKey] floatValue];
    if (radius <= 0) radius = 14;
    view.layer.cornerRadius = radius;
    view.layer.masksToBounds = YES;
}

static UIImage *ICCBubbleRender(UIImage *image, id name) {
    if (!image || !ICCBubbleKindAllowed(name)) return image;
    NSString *cacheKey = [NSString stringWithFormat:@"%@-%@", [name description] ?: @"", ICCIsDark() ? @"d" : @"l"];
    if (!ICCBubbleImageCache) ICCBubbleImageCache = [NSMutableDictionary dictionary];
    UIImage *cached = ICCBubbleImageCache[cacheKey];
    if (cached) return cached;
    CGFloat radius = [ICCPreferenceValues()[ICCBubbleRadiusKey] floatValue];
    if (radius <= 0) radius = 14;
    UIColor *tint = ICCBubbleColor();
    CGSize size = image.size;
    if (size.width <= 0 || size.height <= 0) return image;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    UIImage *out = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGRect rect = CGRectMake(0, 0, size.width, size.height);
        UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:MIN(radius, MIN(size.width, size.height) / 2)];
        [path addClip];
        [image drawInRect:rect];
        if (tint) {
            [tint setFill];
            CGContextSetBlendMode(ctx.CGContext, kCGBlendModeSourceAtop);
            UIRectFill(rect);
        }
    }];
    ICCBubbleImageCache[cacheKey] = out;
    return out;
}
static UIImage *ICCBubbleImage1Hook(id self, SEL cmd, id name) {
    UIImage *image = ((UIImage *(*)(id, SEL, id))ICCBubbleGetImage1Orig)(self, cmd, name);
    return ICCBubbleRender(image, name);
}
static UIImage *ICCBubbleImage2Hook(id self, SEL cmd, id name, BOOL dark) {
    UIImage *image = ((UIImage *(*)(id, SEL, id, BOOL))ICCBubbleGetImage2Orig)(self, cmd, name, dark);
    return ICCBubbleRender(image, name);
}
static UIImage *ICCBubbleImage3Hook(id self, SEL cmd, id name, BOOL dark, BOOL cache) {
    UIImage *image = ((UIImage *(*)(id, SEL, id, BOOL, BOOL))ICCBubbleGetImage3Orig)(self, cmd, name, dark, cache);
    return ICCBubbleRender(image, name);
}

// ---------------- list corners ----------------
static IMP ICCListCellOrig, ICCListHeightOrig;
static char ICCListCellAppliedKey;

static UIColor *ICCListBackground(void) {
    NSDictionary *v = ICCPreferenceValues();
    UIColor *fallback = ICCIsDark() ? [UIColor colorWithWhite:25.0 / 255.0 alpha:1] : UIColor.whiteColor;
    return ICCHexColor(ICCIsDark() ? v[ICCListBgDarkKey] : v[ICCListBgLightKey], fallback);
}
static void ICCApplyListCorner(UITableViewCell *cell) {
    NSDictionary *v = ICCPreferenceValues();
    if (![v[ICCListEnabledKey] boolValue]) return;
    if ([objc_getAssociatedObject(cell, &ICCListCellAppliedKey) boolValue]) return;
    objc_setAssociatedObject(cell, &ICCListCellAppliedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGFloat radius = [v[ICCListRadiusKey] floatValue];
    if (radius <= 0) radius = 18;
    CGFloat margin = [v[ICCListMarginKey] floatValue];
    if (margin < 0) margin = 9;
    UIView *content = cell.contentView ?: cell;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if ([cell.layer animationForKey:@"bounds"]) [cell.layer removeAnimationForKey:@"bounds"];
    content.layer.cornerRadius = radius;
    content.layer.cornerCurve = kCACornerCurveContinuous;
    content.layer.masksToBounds = YES;
    content.backgroundColor = ICCListBackground();
    if ([v[ICCListBorderEnabledKey] boolValue]) {
        UIColor *border = ICCHexColor(ICCIsDark() ? v[ICCListBorderDarkKey] : v[ICCListBorderLightKey], nil);
        content.layer.borderWidth = MAX(0, [v[ICCListBorderWidthKey] floatValue]);
        content.layer.borderColor = border.CGColor;
    } else {
        content.layer.borderWidth = 0;
    }
    // Horizontal inset, applied to bounds width so the cell stays centered and
    // position animations from the table view are not disturbed.
    CGFloat width = cell.bounds.size.width;
    CGFloat target = width - margin * 2;
    if (width > 0 && target > 0 && fabs(width - target) > 0.5) {
        CGRect b = cell.bounds;
        b.size.width = target;
        cell.bounds = b;
        content.frame = b;
    }
    [CATransaction commit];
}
static id ICCListCellHook(id self, SEL cmd, UITableView *table, NSIndexPath *path) {
    UITableViewCell *cell = ((id (*)(id, SEL, id, id))ICCListCellOrig)(self, cmd, table, path);
    if ([cell isKindOfClass:UITableViewCell.class]) ICCApplyListCorner(cell);
    return cell;
}
static CGFloat ICCListHeightHook(id self, SEL cmd, UITableView *table, NSInteger section) {
    CGFloat h = ((CGFloat (*)(id, SEL, id, NSInteger))ICCListHeightOrig)(self, cmd, table, section);
    NSDictionary *v = ICCPreferenceValues();
    if (![v[ICCListEnabledKey] boolValue]) return h;
    CGFloat top = [v[ICCListTopSpacingKey] floatValue];
    CGFloat normal = [v[ICCListNormalSpacingKey] floatValue];
    if (![v objectForKey:ICCListTopSpacingKey]) top = 15;
    if (![v objectForKey:ICCListNormalSpacingKey]) normal = 15;
    if (section == 1) return h + top;
    if (section >= 2) return h + normal;
    return h;
}

// ---------------- generic corner hooks ----------------
#define ICCVISUAL_LAYOUT_HOOK(name, clsName, slug, radius) \
static IMP name##_orig; \
static void name(id self, SEL cmd) { \
    ((void (*)(id, SEL))name##_orig)(self, cmd); \
    ICCApplyCorner((UIView *)self, slug, radius); \
}

ICCVISUAL_LAYOUT_HOOK(ICCHeadLayout, @"MMHeadImageView", @"avatar", 0)
ICCVISUAL_LAYOUT_HOOK(ICCSearchLayout, @"WCSearchBar", @"search", 12)
ICCVISUAL_LAYOUT_HOOK(ICCInputToolLayout, @"MMInputToolView", @"inputtool", 12)
ICCVISUAL_LAYOUT_HOOK(ICCInputBarLayout, @"InputToolViewBar", @"inputtool", 12)
ICCVISUAL_LAYOUT_HOOK(ICCInputContainerLayout, @"InputToolContainerView", @"inputtool", 12)
ICCVISUAL_LAYOUT_HOOK(ICCInputBoxLayout, @"MMGrowTextView", @"inputbox", 10)
ICCVISUAL_LAYOUT_HOOK(ICCEmoticonLayout, @"MMEmoticonView", @"emoticon", 10)
ICCVISUAL_LAYOUT_HOOK(ICCAlbumLayout, @"WCImageFullScreenViewContainer", @"album", 16)
ICCVISUAL_LAYOUT_HOOK(ICCSlideMenuLayout, @"MainFrameLeftBarView", @"slidemenu", 14)
ICCVISUAL_LAYOUT_HOOK(ICCNavBarLayout, @"MMMsgContentNavBar", @"chatnavbar", 12)
ICCVISUAL_LAYOUT_HOOK(ICCNavBar2Layout, @"MMNewMsgContentNavBar", @"chatnavbar", 12)

// ---------------- install ----------------
static BOOL ICCVisualInstalled;
void ICCStartVisualRuntime(void) {
    // Do NOT gate on ICCVisualInstalled. WeChat lazily registers many of these
    // classes only when a given screen is first opened; the very first call
    // (right after injection) sees none of them. Every later pass retries only
    // the hooks whose IMP slot is still empty, so a class loaded on demand gets
    // hooked as soon as it exists. ICCHook is idempotent once *old is set.
    ICCVisualInstalled = YES;

    Class cellSource = objc_getClass("CellSourceView");
    if (cellSource) {
        SEL init = sel_registerName("initWithFrame:fixedBackgroundColor:bubbleType:separatorColor:");
        if (ICCHook(cellSource, NO, init, (IMP)ICCBubbleInitHook, &ICCBubbleInitOrig, 4, '@', "{CGRect=dddd}@q@")) ICCBump(@"bubble.init", YES);
        SEL frame = sel_registerName("setFrame:");
        if (ICCHook(cellSource, NO, frame, (IMP)ICCBubbleSetFrameHook, &ICCBubbleSetFrameOrig, 1, 'v', "{CGRect=dddd}")) ICCBump(@"bubble.frame", YES);
    }
    Class bubble = objc_getClass("BubbleInfo");
    if (bubble) {
        SEL s1 = sel_registerName("getBubbleImage:");
        if (ICCHook(bubble, NO, s1, (IMP)ICCBubbleImage1Hook, &ICCBubbleGetImage1Orig, 1, '@', "@")) ICCBump(@"bubble.image1", YES);
        SEL s2 = sel_registerName("getBubbleImage:isDarkMode:");
        if (ICCHook(bubble, NO, s2, (IMP)ICCBubbleImage2Hook, &ICCBubbleGetImage2Orig, 2, '@', "@B")) ICCBump(@"bubble.image2", YES);
        SEL s3 = sel_registerName("getBubbleImage:isDarkMode:useCache:");
        if (ICCHook(bubble, NO, s3, (IMP)ICCBubbleImage3Hook, &ICCBubbleGetImage3Orig, 3, '@', "@BB")) ICCBump(@"bubble.image3", YES);
    }
    Class main = objc_getClass("NewMainFrameViewController");
    if (main) {
        SEL cell = sel_registerName("tableView:cellForRowAtIndexPath:");
        if (ICCHook(main, NO, cell, (IMP)ICCListCellHook, &ICCListCellOrig, 2, '@', "@@")) ICCBump(@"list.cell", YES);
        SEL height = sel_registerName("tableView:heightForHeaderInSection:");
        if (ICCHook(main, NO, height, (IMP)ICCListHeightHook, &ICCListHeightOrig, 2, 'd', "@q")) ICCBump(@"list.height", YES);
    }
#define ICCINSTALL_LAYOUT(var, clsstr, selstr) { \
    Class c = objc_getClass(clsstr); \
    if (c) { SEL s = sel_registerName(selstr); if (ICCHook(c, NO, s, (IMP)var, &var##_orig, 0, 'v', "")) ICCBump(@#var, YES); } \
}
    ICCINSTALL_LAYOUT(ICCHeadLayout, "MMHeadImageView", "layoutSubviews")
    ICCINSTALL_LAYOUT(ICCSearchLayout, "WCSearchBar", "layoutSubviews")
    ICCINSTALL_LAYOUT(ICCInputToolLayout, "MMInputToolView", "layoutSubviews")
    ICCINSTALL_LAYOUT(ICCInputBarLayout, "InputToolViewBar", "layoutSubviews")
    ICCINSTALL_LAYOUT(ICCInputContainerLayout, "InputToolContainerView", "layoutSubviews")
    ICCINSTALL_LAYOUT(ICCInputBoxLayout, "MMGrowTextView", "layoutSubviews")
    ICCINSTALL_LAYOUT(ICCEmoticonLayout, "MMEmoticonView", "layoutSubviews")
    ICCINSTALL_LAYOUT(ICCAlbumLayout, "WCImageFullScreenViewContainer", "layoutSubviews")
    ICCINSTALL_LAYOUT(ICCSlideMenuLayout, "MainFrameLeftBarView", "layoutSubviews")
    ICCINSTALL_LAYOUT(ICCNavBarLayout, "MMMsgContentNavBar", "layoutSubviews")
    ICCINSTALL_LAYOUT(ICCNavBar2Layout, "MMNewMsgContentNavBar", "layoutSubviews")
#undef ICCINSTALL_LAYOUT
}

// Re-apply corners to all views we have touched, after preferences change.
void ICCRefreshVisualTargets(void) {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ ICCRefreshVisualTargets(); }); return; }
    for (UIView *view in ICCVisualViews.allObjects) {
        NSString *slug = objc_getAssociatedObject(view, &ICCVisualSlugKey);
        if (!slug) continue;
        // Drop the signature so ICCApplyCorner recomputes from current prefs.
        objc_setAssociatedObject(view, &ICCVisualAppliedKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        ICCApplyCorner(view, slug, ICCDefaultRadius(slug));
    }
}

NSDictionary<NSString *, id> *ICCVisualRuntimeStatus(void) {
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    result[@"installed"] = @(ICCVisualInstalled);
    for (NSString *key in ICCHookStats) result[key] = ICCHookStats[key];
    return [result copy];
}

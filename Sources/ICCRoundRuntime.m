// 界面圆角运行时：按 WCRefine「界面圆角」功能清单重建。
// 每个元素 hook 一个微信真实 view 类，在 layout/didMove 时按偏好应用圆角与边框。
// 设计要点（避免历史上“开关存不住 / hook 装不上 / 关了不还原”的问题）：
//  1) 所有偏好键注册进 ICCDefaults，保存后不会被 reload 丢弃；
//  2) hook 可重试：类晚加载时先记录 classPresent=NO，后续刷新再幂等补装；
//  3) 用 associated object 记录原始 layer 状态与签名，关闭或改值即时还原/重施；
//  4) fail-closed：校验方法存在且 ABI 匹配才 hook，绝不盲目替换。
#import "ICC.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>
#import <stdio.h>

NSString *const ICCRoundMasterKey = @"rc_master";
NSString *const ICCRoundGlobalEnabledKey = @"rc_globalCornerEnabled";
NSString *const ICCRoundGlobalRadiusKey = @"rc_globalCornerRadius";

NSString *ICCRoundKey(NSString *prefix, NSString *suffix) {
    return [NSString stringWithFormat:@"rc_%@_%@", prefix, suffix];
}

// 元素表：key / 中文名 / 微信类 / 是否有边框 / 默认半径。
// 微信类名来自 WCRefine.dylib 中明文 objc_getClass 字符串，均为其圆角模块真实 hook 目标。
static const ICCRoundSpec kSpecs[] = {
    { "toolbarCorner",     "聊天工具栏",   "MMInputToolView",              YES, 10 },
    { "topbarCorner",      "顶部导航栏",   "MMMsgContentNavBar",           YES, 10 },
    { "menuCorner",        "长按菜单",     "MMMenuContentView",            YES, 12 },
    { "searchCorner",      "搜索框",       "WCSearchBar",                  YES, 10 },
    { "inputCorner",       "聊天输入框",   "MMGrowTextView",               YES, 8  },
    { "chatBubbleCorner",  "聊天气泡",     "CommonMessageCellView",        YES, 12 },
    { "chatImageCorner",   "聊天图片",     "ImageMessageCellView",         YES, 10 },
    { "chatTimeCorner",    "时间气泡",     "ChatTimeCellView",             YES, 8  },
    { "emojiCorner",       "表情面板",     "EmoticonBoardView",            YES, 12 },
    { "finderCorner",      "视频号",       "MMFinderPivotLiveViewController", YES, 12 },
    { "msgReferCorner",    "引用消息条",   "MMInputMsgReferView",          YES, 8  },
    { "systemNoticeCorner","系统通知条",   "MMMsgCommonTipsView",          YES, 8  },
    { "momentCorner",      "朋友圈卡片",   "WCTimeLineCellView",           YES, 12 },
    { "avatarCorner",      "头像",         "MMHeadImageView",              YES, 0  },
    { "plusMenuCorner",    "加号面板",     "MMPageSheetProviderView",      NO,  14 },
    { "swipeMenuCorner",   "会话侧滑菜单", "MMMultiMenuTableViewCell",     NO,  12 },
};
static const NSUInteger kSpecCount = sizeof(kSpecs) / sizeof(kSpecs[0]);
const ICCRoundSpec *ICCRoundSpecs(NSUInteger *count) {
    if (count) *count = kSpecCount;
    return kSpecs;
}

// ---- layer 原始状态 / 签名追踪 ----
static char kICCRoundOriginal;
static char kICCRoundSignature;

static NSString *UIColorToHexSafe(UIColor *color) {
    if (!color) return nil;
    CGFloat r=0,g=0,b=0,a=0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) {
        CGFloat w=0;
        if ([color getWhite:&w alpha:&a]) r=g=b=w; else return nil;
    }
    return [NSString stringWithFormat:@"#%02X%02X%02X%02X",
            (int)round(r*255),(int)round(g*255),(int)round(b*255),(int)round(a*255)];
}

static UIColor *ICCResolvedColor(id hex, UIColor *fallback) {
    if (![hex isKindOfClass:NSString.class]) return fallback;
    NSString *norm = ICCDyeNormalizeHex(hex);
    if (!norm) return fallback;
    unsigned int r=0,g=0,b=0,a=255;
    if (norm.length == 9) (void)sscanf(norm.UTF8String, "#%02x%02x%02x%02x", &r, &g, &b, &a);
    return [UIColor colorWithRed:r/255.0 green:g/255.0 blue:b/255.0 alpha:a/255.0];
}

// 收集一个 view 上真正需要加圆角的 layer：自身 + contentView + 大面积有色子视图。
static void ICCCollectLayers(UIView *owner, NSMutableArray<CALayer *> *out) {
    if (!owner) return;
    if (owner.layer) [out addObject:owner.layer];
    SEL content = NSSelectorFromString(@"contentView");
    if ([owner respondsToSelector:content]) {
        id cv = ((id (*)(id, SEL))objc_msgSend)(owner, content);
        if ([cv isKindOfClass:UIView.class] && ((UIView *)cv).layer && cv != owner)
            [out addObject:((UIView *)cv).layer];
    }
    NSUInteger added = 0;
    for (UIView *sub in owner.subviews) {
        if (added >= 8) break;
        if ([sub isKindOfClass:[UILabel class]] || [sub isKindOfClass:[UISwitch class]] ||
            [sub isKindOfClass:[UISlider class]] || [sub isKindOfClass:[UIActivityIndicatorView class]]) continue;
        CGSize s = sub.bounds.size;
        UIColor *bg = sub.backgroundColor;
        CGFloat alpha = 0;
        if ([bg respondsToSelector:@selector(alphaComponent)]) alpha = [bg alphaComponent];
        if (s.width * s.height < 900 || alpha <= 0.01) continue;
        if (sub.layer) { [out addObject:sub.layer]; ++added; }
    }
}

static NSDictionary *ICCLayerOriginal(CALayer *layer) {
    return @{ @"radius": @(layer.cornerRadius),
              @"masks": @(layer.masksToBounds),
              @"borderWidth": @(layer.borderWidth),
              @"borderColor": layer.borderColor ? (id)[UIColor colorWithCGColor:layer.borderColor] : (id)[NSNull null] };
}

static void ICCRestoreLayer(CALayer *layer) {
    NSDictionary *original = objc_getAssociatedObject(layer, &kICCRoundOriginal);
    if (!original) return;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    id bc = original[@"borderColor"];
    layer.cornerRadius = [original[@"radius"] doubleValue];
    layer.masksToBounds = [original[@"masks"] boolValue];
    layer.borderWidth = [original[@"borderWidth"] doubleValue];
    layer.borderColor = [bc isKindOfClass:UIColor.class] ? ((UIColor *)bc).CGColor : NULL;
    [CATransaction commit];
    objc_setAssociatedObject(layer, &kICCRoundSignature, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(layer, &kICCRoundOriginal, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void ICCApplyToLayer(CALayer *layer, NSString *slug, CGFloat radius,
                            BOOL borderOn, CGFloat borderWidth, UIColor *borderColor) {
    NSString *signature = [NSString stringWithFormat:@"%@|%.2f|%d|%.2f|%@",
        slug, radius, borderOn, borderWidth, UIColorToHexSafe(borderColor) ?: @"-"];
    NSString *prior = objc_getAssociatedObject(layer, &kICCRoundSignature);
    if ([prior isEqualToString:signature]) return;
    if (objc_getAssociatedObject(layer, &kICCRoundOriginal)) ICCRestoreLayer(layer);
    objc_setAssociatedObject(layer, &kICCRoundOriginal, ICCLayerOriginal(layer), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    layer.cornerRadius = MAX(0, radius);
    if (@available(iOS 13.0, *)) layer.cornerCurve = kCACornerCurveContinuous;
    layer.masksToBounds = YES;
    if (borderOn && borderWidth > 0 && borderColor) {
        layer.borderWidth = borderWidth;
        layer.borderColor = borderColor.CGColor;
    } else {
        layer.borderWidth = 0;
        layer.borderColor = NULL;
    }
    [CATransaction commit];
    objc_setAssociatedObject(layer, &kICCRoundSignature, signature, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

static void ICCApplyRound(UIView *owner, const ICCRoundSpec *spec) {
    if (!owner || !spec) return;
    NSMutableArray *layers = [NSMutableArray array];
    ICCCollectLayers(owner, layers);
    NSDictionary *prefs = ICCPreferenceValues();
    if (![prefs[ICCRoundMasterKey] boolValue]) {
        for (CALayer *l in layers) ICCRestoreLayer(l);
        return;
    }
    NSString *prefix = [NSString stringWithUTF8String:spec->key];
    BOOL elemOn = [prefs[ICCRoundKey(prefix, @"Enabled")] boolValue];
    BOOL globalOn = [prefs[ICCRoundGlobalEnabledKey] boolValue];
    if (!elemOn && !globalOn) {
        for (CALayer *l in layers) ICCRestoreLayer(l);
        return;
    }
    CGFloat radius = elemOn ? [prefs[ICCRoundKey(prefix, @"Radius")] doubleValue] : 0;
    if (radius <= 0) radius = globalOn ? [prefs[ICCRoundGlobalRadiusKey] doubleValue] : 0;
    if (radius <= 0) radius = spec->defaultRadius;
    if (radius <= 0) radius = MIN(owner.bounds.size.width, owner.bounds.size.height) / 2.0;
    if (!isfinite(radius) || radius <= 0) return;

    BOOL borderOn = spec->hasBorder && [prefs[ICCRoundKey(prefix, @"BorderEnabled")] boolValue];
    CGFloat bw = [prefs[ICCRoundKey(prefix, @"BorderSize")] doubleValue];
    if (!isfinite(bw) || bw < 0) bw = 0;
    UIColor *border = ICCResolvedColor(prefs[ICCRoundKey(prefix, @"ColorLight")], nil);
    if (!border) border = ICCResolvedColor(prefs[ICCRoundKey(prefix, @"ColorDark")], nil);

    for (CALayer *l in layers) ICCApplyToLayer(l, prefix, radius, borderOn, bw, border);
}

// ---- hook 槽：每个微信类一组独立 IMP 槽 ----
static NSMutableDictionary *ICCRoundHooks;
static NSHashTable<UIView *> *ICCRoundOwners;

static void ICCTrackOwner(UIView *owner) {
    if (!owner) return;
    if (!ICCRoundOwners) ICCRoundOwners = [NSHashTable weakObjectsHashTable];
    [ICCRoundOwners addObject:owner];
}

static BOOL ICCHookClass(Class cls, SEL sel, IMP replacement, IMP *old) {
    if (*old) return YES;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m || method_getNumberOfArguments(m) != 2) return NO;
    class_addMethod(cls, sel, method_getImplementation(m), method_getTypeEncoding(m));
    MSHookMessageEx(cls, sel, replacement, old);
    return *old != NULL;
}

enum {
    ICC_IDX_toolbarCorner = 0, ICC_IDX_topbarCorner, ICC_IDX_menuCorner, ICC_IDX_searchCorner,
    ICC_IDX_inputCorner, ICC_IDX_chatBubbleCorner, ICC_IDX_chatImageCorner, ICC_IDX_chatTimeCorner,
    ICC_IDX_emojiCorner, ICC_IDX_finderCorner, ICC_IDX_msgReferCorner, ICC_IDX_systemNoticeCorner,
    ICC_IDX_momentCorner, ICC_IDX_avatarCorner, ICC_IDX_plusMenuCorner, ICC_IDX_swipeMenuCorner
};

#define ICC_ROUND_SLOT(NAME) \
static IMP NAME##LayoutOld, NAME##MoveOld; \
static void NAME##Layout(id s, SEL c) { if (NAME##LayoutOld) ((void (*)(id, SEL))NAME##LayoutOld)(s, c); if ([s isKindOfClass:UIView.class]) { ICCTrackOwner((UIView *)s); ICCApplyRound((UIView *)s, &kSpecs[ICC_IDX_##NAME]); } } \
static void NAME##Move(id s, SEL c) { if (NAME##MoveOld) ((void (*)(id, SEL))NAME##MoveOld)(s, c); if ([s isKindOfClass:UIView.class]) { ICCTrackOwner((UIView *)s); ICCApplyRound((UIView *)s, &kSpecs[ICC_IDX_##NAME]); } }

ICC_ROUND_SLOT(toolbarCorner)
ICC_ROUND_SLOT(topbarCorner)
ICC_ROUND_SLOT(menuCorner)
ICC_ROUND_SLOT(searchCorner)
ICC_ROUND_SLOT(inputCorner)
ICC_ROUND_SLOT(chatBubbleCorner)
ICC_ROUND_SLOT(chatImageCorner)
ICC_ROUND_SLOT(chatTimeCorner)
ICC_ROUND_SLOT(emojiCorner)
ICC_ROUND_SLOT(finderCorner)
ICC_ROUND_SLOT(msgReferCorner)
ICC_ROUND_SLOT(systemNoticeCorner)
ICC_ROUND_SLOT(momentCorner)
ICC_ROUND_SLOT(avatarCorner)
ICC_ROUND_SLOT(plusMenuCorner)
ICC_ROUND_SLOT(swipeMenuCorner)

typedef struct { NSUInteger idx; void (*layout)(id, SEL); void (*move)(id, SEL); IMP *layoutOld; IMP *moveOld; } ICCRoundInstall;
static const ICCRoundInstall kInstalls[] = {
    { ICC_IDX_toolbarCorner,      toolbarCornerLayout,      toolbarCornerMove,      &toolbarCornerLayoutOld,      &toolbarCornerMoveOld },
    { ICC_IDX_topbarCorner,       topbarCornerLayout,       topbarCornerMove,       &topbarCornerLayoutOld,       &topbarCornerMoveOld },
    { ICC_IDX_menuCorner,         menuCornerLayout,         menuCornerMove,         &menuCornerLayoutOld,         &menuCornerMoveOld },
    { ICC_IDX_searchCorner,       searchCornerLayout,       searchCornerMove,       &searchCornerLayoutOld,       &searchCornerMoveOld },
    { ICC_IDX_inputCorner,        inputCornerLayout,        inputCornerMove,        &inputCornerLayoutOld,        &inputCornerMoveOld },
    { ICC_IDX_chatBubbleCorner,   chatBubbleCornerLayout,   chatBubbleCornerMove,   &chatBubbleCornerLayoutOld,   &chatBubbleCornerMoveOld },
    { ICC_IDX_chatImageCorner,    chatImageCornerLayout,    chatImageCornerMove,    &chatImageCornerLayoutOld,    &chatImageCornerMoveOld },
    { ICC_IDX_chatTimeCorner,     chatTimeCornerLayout,     chatTimeCornerMove,     &chatTimeCornerLayoutOld,     &chatTimeCornerMoveOld },
    { ICC_IDX_emojiCorner,        emojiCornerLayout,        emojiCornerMove,        &emojiCornerLayoutOld,        &emojiCornerMoveOld },
    { ICC_IDX_finderCorner,       finderCornerLayout,       finderCornerMove,       &finderCornerLayoutOld,       &finderCornerMoveOld },
    { ICC_IDX_msgReferCorner,     msgReferCornerLayout,     msgReferCornerMove,     &msgReferCornerLayoutOld,     &msgReferCornerMoveOld },
    { ICC_IDX_systemNoticeCorner, systemNoticeCornerLayout, systemNoticeCornerMove, &systemNoticeCornerLayoutOld, &systemNoticeCornerMoveOld },
    { ICC_IDX_momentCorner,       momentCornerLayout,       momentCornerMove,       &momentCornerLayoutOld,       &momentCornerMoveOld },
    { ICC_IDX_avatarCorner,       avatarCornerLayout,       avatarCornerMove,       &avatarCornerLayoutOld,       &avatarCornerMoveOld },
    { ICC_IDX_plusMenuCorner,     plusMenuCornerLayout,     plusMenuCornerMove,     &plusMenuCornerLayoutOld,     &plusMenuCornerMoveOld },
    { ICC_IDX_swipeMenuCorner,    swipeMenuCornerLayout,    swipeMenuCornerMove,    &swipeMenuCornerLayoutOld,    &swipeMenuCornerMoveOld },
};

void ICCStartRoundRuntime(void) {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ ICCStartRoundRuntime(); }); return; }
    if (!ICCRoundHooks) ICCRoundHooks = [NSMutableDictionary dictionary];
    if (!ICCRoundOwners) ICCRoundOwners = [NSHashTable weakObjectsHashTable];
    for (NSUInteger i = 0; i < sizeof(kInstalls)/sizeof(kInstalls[0]); ++i) {
        const ICCRoundInstall *ins = &kInstalls[i];
        const ICCRoundSpec *spec = &kSpecs[ins->idx];
        Class cls = objc_getClass(spec->cls);
        NSString *className = [NSString stringWithUTF8String:spec->cls];
        if (cls && [cls isSubclassOfClass:UIView.class]) {
            BOOL l = ICCHookClass(cls, sel_registerName("layoutSubviews"), (IMP)ins->layout, ins->layoutOld);
            BOOL w = ICCHookClass(cls, sel_registerName("didMoveToWindow"), (IMP)ins->move, ins->moveOld);
            ICCRoundHooks[className] = @{ @"classPresent": @YES, @"layout": @(l), @"window": @(w) };
        } else {
            ICCRoundHooks[className] = @{ @"classPresent": @NO, @"layout": @NO, @"window": @NO };
        }
    }
}

void ICCRefreshRoundTargets(void) {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ ICCRefreshRoundTargets(); }); return; }
    ICCStartRoundRuntime(); // 幂等补装晚加载的类
    for (UIView *owner in ICCRoundOwners.allObjects) {
        for (NSUInteger i = 0; i < kSpecCount; ++i) {
            Class cls = objc_getClass(kSpecs[i].cls);
            if (cls && [owner isKindOfClass:cls]) { ICCApplyRound(owner, &kSpecs[i]); break; }
        }
    }
}

NSDictionary<NSString *, id> *ICCRoundRuntimeStatus(void) {
    if (![NSThread isMainThread]) {
        __block NSDictionary *s; dispatch_sync(dispatch_get_main_queue(), ^{ s = ICCRoundRuntimeStatus(); }); return s;
    }
    return @{ @"pluginVersion": @"1.5.0",
              @"elementCount": @(kSpecCount),
              @"master": @([ICCPreferenceValues()[ICCRoundMasterKey] boolValue]),
              @"hooks": [ICCRoundHooks copy] ?: @{},
              @"knownOwnersNow": @(ICCRoundOwners.allObjects.count),
              @"effectProof": @"layer-submission-only-not-rendered-pixels" };
}

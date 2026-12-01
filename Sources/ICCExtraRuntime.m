// IconCustom extra adapters: tab bar, long-press menu and list icon surfaces.
// Derived from on-device view-structure evidence captured on WeChat 8.0.78.
// Fixed-size, process-lifetime aggregates only; no text, pixels, contacts,
// identifiers, class-name samples, window enumeration or per-view exports.
#import "ICC.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <QuartzCore/QuartzCore.h>
#import <substrate.h>
#import <math.h>
#import <string.h>
#import <stdint.h>

typedef NS_ENUM(NSUInteger, ICCTarget) {
    ICCBottomTarget, ICCMenuTarget, ICCGlobalTarget, ICCTargetCount
};
typedef NS_ENUM(NSUInteger, ICCReason) {
    ICCNeverEntered, ICCDisabled, ICCNoWindow, ICCOffMain, ICCReentrant,
    ICCContainerRejected, ICCLeafInvalid, ICCLeafDetached, ICCAmbiguousLeaf,
    ICCUnitScale, ICCAnimationAddedPresent, ICCAnimationAddedMissing, ICCReuseCleared,
    ICCReasonCount
};
static const char *ICCTargetNames[ICCTargetCount] = {
    "MMTabBarItemView", "MMMenuItemView", "MMTableViewCell"
};
static const char *ICCEvidenceNames[ICCTargetCount] = {
    "bottom-tab-MMWebImageView-27", "longpress-menu-UIImageView-19", "list-cell-UIImageView-22"
};
static const char *ICCReasonNames[ICCReasonCount] = {
    "never-entered", "switch-off", "owner-no-window", "off-main-thread", "reentrant-skipped",
    "container-rejected", "leaf-type-or-image-or-bounds-rejected", "leaf-detached",
    "multiple-or-zero-candidate-leaves-skipped", "effective-scale-100-percent",
    "animation-added-and-key-present", "animation-added-but-key-missing", "reuse-cleared"
};
typedef struct {
    uint64_t entered, enabledEntered, layout, window, refresh, reuse;
    uint64_t leafFound, effectSubmissions, addedPresent, addedMissing, clearRemoved;
    uint64_t listApplied, listSuppressed;
    uint64_t reasons[ICCReasonCount];
    ICCReason lastReason;
} ICCDiagnostic;
static ICCDiagnostic ICCDiagnostics[ICCTargetCount];
static void ICCIncrement(uint64_t *value) { if (*value != UINT64_MAX) ++*value; }
static void ICCCount(ICCTarget target, uint64_t *value) {
    if (target >= ICCTargetCount) return;
    @synchronized (ICCSettingsController.class) { ICCIncrement(value); }
}
static void ICCRecord(ICCTarget target, ICCReason reason) {
    if (target >= ICCTargetCount || reason >= ICCReasonCount) return;
    @synchronized (ICCSettingsController.class) {
        ICCIncrement(&ICCDiagnostics[target].reasons[reason]);
        ICCDiagnostics[target].lastReason = reason;
    }
}

static NSString *const ICCAnimationKey = @"com.zuotian.iconcustom.extra.visual-scale";
static NSHashTable<UIView *> *ICCOwners;
static NSMutableDictionary *ICCHooks;
static char ICCLeavesKey;
static char ICCImageNameKey;
static IMP ICCImageNamedOrig, ICCImageFileOrig;
static IMP ICCImageNamedBundleTraitOld, ICCImageNamedBundleOld;
static IMP ICCThemeNamedOld, ICCThemeNamedWarnOld, ICCSVGNamedOld;
static IMP ICCNamedSizeColorAlphaRotateOld;
static BOOL ICCBusy;
static NSString *ICCString(const char *text) {
    return text ? [NSString stringWithUTF8String:text] : @"";
}
static const char *ICCUnqual(const char *type) {
    while (type && strchr("rnNoORV", *type)) ++type;
    return type ? type : "";
}
static BOOL ICCABI(Method m, char ret, unsigned argc) {
    if (!m || method_getNumberOfArguments(m) != argc) return NO;
    char t[128] = {0}; method_getReturnType(m, t, sizeof(t));
    if (*ICCUnqual(t) != ret) return NO;
    method_getArgumentType(m, 0, t, sizeof(t));
    if (*ICCUnqual(t) != '@') return NO;
    method_getArgumentType(m, 1, t, sizeof(t));
    if (strcmp(ICCUnqual(t), ":") != 0) return NO;
    for (unsigned i = 2; i < argc; ++i) {
        method_getArgumentType(m, i, t, sizeof(t));
        if (*ICCUnqual(t) != '@') return NO;
    }
    return YES;
}
static BOOL ICCIs(id o, const char *name) {
    Class c = objc_getClass(name); return c && [o isKindOfClass:c];
}
static ICCTarget ICCTargetForOwner(id owner) {
    for (NSUInteger i = 0; i < ICCTargetCount; ++i)
        if (ICCIs(owner, ICCTargetNames[i])) return (ICCTarget)i;
    return ICCTargetCount;
}
static CGFloat ICCBound(CGFloat s) {
    if (!isfinite(s)) return 1.0;
    return (CGFloat)fmax(0.5, fmin(1.5, s));
}

static void ICCClear(UIView *owner) {
    ICCTarget target = ICCTargetForOwner(owner);
    NSHashTable<UIView *> *leaves = objc_getAssociatedObject(owner, &ICCLeavesKey);
    for (UIView *leaf in leaves.allObjects) {
        if (target < ICCTargetCount && [leaf.layer animationForKey:ICCAnimationKey])
            ICCCount(target, &ICCDiagnostics[target].clearRemoved);
        [leaf.layer removeAnimationForKey:ICCAnimationKey];
    }
    objc_setAssociatedObject(owner, &ICCLeavesKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Visibility must be proven along the chain from the leaf up to the owner.
static BOOL ICCVisibleInOwner(UIView *view, UIView *owner) {
    if (!view || !owner || !owner.window || view.window != owner.window ||
        ![view isDescendantOfView:owner]) return NO;
    UIView *node = view;
    for (NSUInteger i = 0; i < 12 && node; ++i, node = node.superview) {
        if (node.hidden || !isfinite(node.alpha) || node.alpha <= 0.01 ||
            node.layer.hidden || !isfinite(node.layer.opacity) || node.layer.opacity <= 0.01) return NO;
        if (node == owner) return YES;
    }
    return NO;
}

// Select exactly one bounded, visible, square image leaf among a container's direct children.
// Ambiguity, missing image, wrong class or out-of-range geometry all fail closed (nil).
static UIView *ICCUniqueLeaf(UIView *container, UIView *owner, const char *requiredClass,
                             const char *excludedClass, CGFloat minSide, CGFloat maxSide,
                             CGFloat squareTol, ICCTarget target) {
    if (!container) { ICCRecord(target, ICCContainerRejected); return nil; }
    NSArray<UIView *> *children = container.subviews;
    if (children.count == 0 || children.count > 10) { ICCRecord(target, ICCContainerRejected); return nil; }
    UIView *selected = nil;
    NSUInteger count = 0;
    for (UIView *view in children) {
        if (![view isKindOfClass:UIImageView.class]) continue;
        if (requiredClass && !ICCIs(view, requiredClass)) continue;
        if (excludedClass && ICCIs(view, excludedClass)) continue;
        UIImageView *imageView = (UIImageView *)view;
        if (!imageView.image) continue;
        CGSize size = view.bounds.size;
        if (!isfinite(size.width) || !isfinite(size.height) ||
            size.width < minSide || size.width > maxSide ||
            size.height < minSide || size.height > maxSide ||
            fabs(size.width - size.height) > squareTol) continue;
        if (!ICCVisibleInOwner(view, owner)) continue;
        selected = view;
        if (++count > 1) { ICCRecord(target, ICCAmbiguousLeaf); return nil; }
    }
    if (count == 1) return selected;
    if (count == 0) ICCRecord(target, ICCLeafInvalid);
    return nil;
}

static UIView *ICCFindBottom(UIView *owner) {
    // MMTabBarItemView -> MMWebImageView (27pt icon); MMBadgeView is excluded by class.
    return ICCUniqueLeaf(owner, owner, "MMWebImageView", "MMBadgeView", 20.0, 40.0, 6.0, ICCBottomTarget);
}
static UIView *ICCFindMenu(UIView *owner) {
    // MMMenuItemView (UIButton) -> plain UIImageView (19pt icon). Animated (PAGView) items have no image.
    return ICCUniqueLeaf(owner, owner, NULL, "MMBadgeView", 12.0, 30.0, 5.0, ICCMenuTarget);
}
static UIView *ICCFindGlobal(UIView *owner) {
    // MMTableViewCell -> contentView -> leading square UIImageView (22pt); trailing 12x24 chevron
    // and 8pt MMBadgeView are excluded by geometry/class.
    UIView *content = nil;
    if ([owner isKindOfClass:UITableViewCell.class]) content = ((UITableViewCell *)owner).contentView;
    if (!content) {
        for (UIView *child in owner.subviews) {
            if (ICCIs(child, "UITableViewCellContentView")) { content = child; break; }
        }
    }
    return ICCUniqueLeaf(content, owner, NULL, "MMBadgeView", 18.0, 30.0, 6.0, ICCGlobalTarget);
}

// Capture the resource name at image-load time so the name list can match icons.
// Only a normalized name string is associated with the image; nothing is exported
// or logged, and the original image object is returned unchanged.
void ICCAssociateIconName(UIImage *image, NSString *raw) {
    if (!image || ![raw isKindOfClass:NSString.class]) return;
    NSString *clean = ICCNormalizeIconName(raw);
    if (clean) objc_setAssociatedObject(image, &ICCImageNameKey, clean, OBJC_ASSOCIATION_COPY_NONATOMIC);
}
static UIImage *ICCImageNamedHook(id self, SEL cmd, NSString *name) {
    UIImage *image = ((UIImage *(*)(id, SEL, NSString *))ICCImageNamedOrig)(self, cmd, name);
    ICCAssociateIconName(image, name);
    return image;
}
static UIImage *ICCImageFileHook(id self, SEL cmd, NSString *path) {
    UIImage *image = ((UIImage *(*)(id, SEL, NSString *))ICCImageFileOrig)(self, cmd, path);
    ICCAssociateIconName(image, path);
    return image;
}
// WeChat loads most theme icons through its own loaders instead of
// +[UIImage imageNamed:], so each of these loaders is captured too.
static UIImage *ICCImageNamedBundleTraitHook(id self, SEL cmd, NSString *name, NSBundle *bundle, id trait) {
    UIImage *image = ((UIImage *(*)(id, SEL, NSString *, NSBundle *, id))ICCImageNamedBundleTraitOld)(self, cmd, name, bundle, trait);
    ICCAssociateIconName(image, name);
    return image;
}
static UIImage *ICCImageNamedBundleHook(id self, SEL cmd, NSString *name, NSBundle *bundle) {
    UIImage *image = ((UIImage *(*)(id, SEL, NSString *, NSBundle *))ICCImageNamedBundleOld)(self, cmd, name, bundle);
    ICCAssociateIconName(image, name);
    return image;
}
static UIImage *ICCThemeNamedHook(id self, SEL cmd, NSString *name) {
    UIImage *image = ((UIImage *(*)(id, SEL, NSString *))ICCThemeNamedOld)(self, cmd, name);
    ICCAssociateIconName(image, name);
    return image;
}
static UIImage *ICCThemeNamedWarnHook(id self, SEL cmd, NSString *name, BOOL warn) {
    UIImage *image = ((UIImage *(*)(id, SEL, NSString *, BOOL))ICCThemeNamedWarnOld)(self, cmd, name, warn);
    ICCAssociateIconName(image, name);
    return image;
}
static UIImage *ICCSVGNamedHook(id self, SEL cmd, NSString *name) {
    UIImage *image = ((UIImage *(*)(id, SEL, NSString *))ICCSVGNamedOld)(self, cmd, name);
    ICCAssociateIconName(image, name);
    return image;
}
static UIImage *ICCNamedSizeColorAlphaRotateHook(id self, SEL cmd, NSString *name, CGSize size, id color, double alpha, int rotate) {
    UIImage *image = ((UIImage *(*)(id, SEL, NSString *, CGSize, id, double, int))ICCNamedSizeColorAlphaRotateOld)(self, cmd, name, size, color, alpha, rotate);
    ICCAssociateIconName(image, name);
    return image;
}

// Install one name-capture hook on the first argument being the resource name.
// Probes the instance method first, then the class method (metaclass); the hook
// is installed only after the Objective-C signature is verified (fail-closed).
static BOOL ICCNameHook(Class cls, const char *selector, IMP hook, IMP *old) {
    if (*old) return YES;
    SEL sel = sel_registerName(selector);
    char type[128] = {0};
    for (int pass = 0; pass < 2 && cls; ++pass) {
        Class target = pass == 0 ? cls : object_getClass(cls);
        if (!target) continue;
        Method method = class_getInstanceMethod(target, sel);
        if (!method || method_getNumberOfArguments(method) < 3) continue;
        method_getReturnType(method, type, sizeof(type));
        if (*ICCUnqual(type) != '@') continue;
        method_getArgumentType(method, 2, type, sizeof(type));
        if (*ICCUnqual(type) != '@') continue;
        MSHookMessageEx(target, sel, hook, old);
        return *old != NULL;
    }
    return NO;
}
static void ICCInstallNameCapture(void) {
    Class imageClass = objc_getClass("UIImage");
    if (imageClass) {
        ICCNameHook(imageClass, "imageNamed:", (IMP)ICCImageNamedHook, &ICCImageNamedOrig);
        ICCNameHook(imageClass, "imageWithContentsOfFile:", (IMP)ICCImageFileHook, &ICCImageFileOrig);
        ICCNameHook(imageClass, "imageNamed:inBundle:", (IMP)ICCImageNamedBundleHook, &ICCImageNamedBundleOld);
        ICCNameHook(imageClass, "imageNamed:inBundle:compatibleWithTraitCollection:",
                    (IMP)ICCImageNamedBundleTraitHook, &ICCImageNamedBundleTraitOld);
    }
    Class theme = objc_getClass("MMThemeManager");
    if (theme) {
        ICCNameHook(theme, "imageNamed:", (IMP)ICCThemeNamedHook, &ICCThemeNamedOld);
        ICCNameHook(theme, "imageNamed:warnIfNotFound:", (IMP)ICCThemeNamedWarnHook, &ICCThemeNamedWarnOld);
    }
    Class svg = objc_getClass("WCSVGImage");
    if (svg) {
        ICCNameHook(svg, "imageNamed:", (IMP)ICCSVGNamedHook, &ICCSVGNamedOld);
        ICCNameHook(svg, "imageNamed:size:color:alpha:rotate:",
                    (IMP)ICCNamedSizeColorAlphaRotateHook, &ICCNamedSizeColorAlphaRotateOld);
    }
}

// Shared resolver used by both runtime modules. Whitelist empty -> fallback;
// named hit -> its own percent/100 (independent of global sliders, NOT clamped
// by ICCBound); named miss -> 1.0 (leave icon untouched). Fail-closed on name.
CGFloat ICCWhitelistedScaleForImage(UIImage *image, CGFloat fallback) {
    NSDictionary *rules = ICCPreferenceValues()[ICCNameRulesKey];
    if (![rules isKindOfClass:NSDictionary.class] || rules.count == 0) return fallback;
    NSString *name = image ? objc_getAssociatedObject(image, &ICCImageNameKey) : nil;
    NSInteger listed = name ? ICCNameRulePercent(name) : 0;
    if (listed > 0) {
        CGFloat scale = listed / 100.0;
        if (!isfinite(scale) || scale <= 0) return fallback;
        return scale;
    }
    return 1.0;
}

// Icon-name list overrides the per-target slider using the loaded asset name.
static CGFloat ICCWhitelistScaleForLeaf(UIView *leaf, CGFloat fallback, ICCTarget target, BOOL *usedList) {
    if (usedList) *usedList = NO;
    NSDictionary *rules = ICCPreferenceValues()[ICCNameRulesKey];
    if (![rules isKindOfClass:NSDictionary.class] || rules.count == 0) return fallback;
    UIImage *image = [leaf isKindOfClass:UIImageView.class] ? ((UIImageView *)leaf).image : nil;
    NSString *name = image ? objc_getAssociatedObject(image, &ICCImageNameKey) : nil;
    NSInteger listed = name ? ICCNameRulePercent(name) : 0;
    if (listed > 0) {
        if (usedList) *usedList = YES;
        ICCCount(target, &ICCDiagnostics[target].listApplied);
        return ICCWhitelistedScaleForImage(image, fallback);
    }
    ICCCount(target, &ICCDiagnostics[target].listSuppressed);
    return 1.0;
}

static void ICCVisual(UIView *owner, UIView *leaf, CGFloat scale, ICCTarget target) {
    if (!leaf) { ICCRecord(target, ICCLeafInvalid); return; }
    if (![leaf isKindOfClass:UIImageView.class]) { ICCRecord(target, ICCLeafInvalid); return; }
    if (!((UIImageView *)leaf).image) { ICCRecord(target, ICCLeafInvalid); return; }
    if (![leaf isDescendantOfView:owner] || !leaf.window) { ICCRecord(target, ICCLeafDetached); return; }
    CGSize size = leaf.bounds.size;
    if (!isfinite(size.width) || !isfinite(size.height) || size.width <= 0 || size.height <= 0) {
        ICCRecord(target, ICCLeafInvalid); return;
    }
    if (fabs(scale - 1) < 0.000001) { ICCRecord(target, ICCUnitScale); return; }
    NSHashTable *leaves = objc_getAssociatedObject(owner, &ICCLeavesKey);
    if (!leaves) {
        leaves = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(owner, &ICCLeavesKey, leaves, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [leaves addObject:leaf];
    // Presentation-only additive transform. Model geometry, hit regions and other
    // animation keys are never modified.
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"transform"];
    NSValue *value = [NSValue valueWithCATransform3D:CATransform3DMakeScale(scale, scale, 1)];
    animation.fromValue = value; animation.toValue = value;
    animation.additive = YES; animation.cumulative = NO;
    animation.duration = 0; animation.fillMode = kCAFillModeBoth; animation.removedOnCompletion = NO;
    [leaf.layer addAnimation:animation forKey:ICCAnimationKey];
    ICCCount(target, &ICCDiagnostics[target].effectSubmissions);
    BOOL attached = [leaf.layer animationForKey:ICCAnimationKey] != nil;
    ICCCount(target, attached ? &ICCDiagnostics[target].addedPresent : &ICCDiagnostics[target].addedMissing);
    ICCRecord(target, attached ? ICCAnimationAddedPresent : ICCAnimationAddedMissing);
}

static void ICCApply(UIView *owner, NSUInteger source) {
    ICCTarget target = ICCTargetForOwner(owner);
    if (target >= ICCTargetCount) return;
    ICCDiagnostic *diagnostic = &ICCDiagnostics[target];
    ICCCount(target, &diagnostic->entered);
    ICCCount(target, source == 0 ? &diagnostic->layout : (source == 1 ? &diagnostic->window : &diagnostic->refresh));
    if (![NSThread isMainThread]) { ICCRecord(target, ICCOffMain); return; }
    ICCConfig config = ICCCurrentConfig();
    if (config.enabled) ICCCount(target, &diagnostic->enabledEntered);
    if (ICCBusy) { ICCRecord(target, ICCReentrant); return; }
    ICCBusy = YES;
    @try {
        [ICCOwners addObject:owner];
        ICCClear(owner);
        if (!config.enabled) { ICCRecord(target, ICCDisabled); return; }
        if (!owner.window) { ICCRecord(target, ICCNoWindow); return; }
        UIView *leaf = nil;
        CGFloat scale = 1.0;
        if (target == ICCBottomTarget) {
            leaf = ICCFindBottom(owner); scale = ICCBound(config.bottomScale);
        } else if (target == ICCMenuTarget) {
            leaf = ICCFindMenu(owner); scale = ICCBound(config.menuScale);
        } else if (target == ICCGlobalTarget) {
            leaf = ICCFindGlobal(owner); scale = ICCBound(config.globalScale);
        }
        if (leaf) {
            ICCCount(target, &diagnostic->leafFound);
            scale = ICCWhitelistScaleForLeaf(leaf, scale, target, NULL);
            ICCVisual(owner, leaf, scale, target);
        }
    } @finally { ICCBusy = NO; }
}

// Each target has its own original IMP slot; no broad UIView/UIImageView hook.
#define ICC_SLOT(NAME) \
static IMP NAME##LayoutOld, NAME##MoveOld, NAME##ReuseOld; \
static void NAME##Layout(id s, SEL c) { ((void (*)(id, SEL))NAME##LayoutOld)(s,c); ICCApply(s, 0); } \
static void NAME##Move(id s, SEL c) { ((void (*)(id, SEL))NAME##MoveOld)(s,c); ICCApply(s, 1); } \
static void NAME##Reuse(id s, SEL c) { ICCClear(s); ((void (*)(id, SEL))NAME##ReuseOld)(s,c); ICCClear(s); ICCTarget t = ICCTargetForOwner(s); if (t < ICCTargetCount) { ICCCount(t, &ICCDiagnostics[t].reuse); ICCRecord(t, ICCReuseCleared); } }
ICC_SLOT(ICCBottom)
ICC_SLOT(ICCMenu)
ICC_SLOT(ICCGlobal)
static BOOL ICCHook(Class cls, const char *name, IMP replacement, IMP *old) {
    if (*old) return YES;
    SEL selector = sel_registerName(name);
    Method method = class_getInstanceMethod(cls, selector);
    if (!ICCABI(method, 'v', 2)) return NO;
    class_addMethod(cls, selector, method_getImplementation(method), method_getTypeEncoding(method));
    MSHookMessageEx(cls, selector, replacement, old);
    return *old != NULL;
}
#define ICC_INSTALL(CLASS, NAME) do { \
Class cls = objc_getClass(CLASS); \
if (cls && [cls isSubclassOfClass:UIView.class]) { \
 BOOL l = ICCHook(cls, "layoutSubviews", (IMP)NAME##Layout, &NAME##LayoutOld); \
 BOOL w = ICCHook(cls, "didMoveToWindow", (IMP)NAME##Move, &NAME##MoveOld); \
 BOOL r = ICCHook(cls, "prepareForReuse", (IMP)NAME##Reuse, &NAME##ReuseOld); \
 ICCHooks[@CLASS] = @{ @"classPresent":@YES, @"layout":@(l), @"window":@(w), @"reuse":@(r) }; \
} else { ICCHooks[@CLASS] = @{ @"classPresent":@NO, @"layout":@NO, @"window":@NO, @"reuse":@NO }; } } while(0)
void ICCStartExtraRuntime(void) {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ ICCStartExtraRuntime(); }); return; }
    if (!ICCOwners) ICCOwners = [NSHashTable weakObjectsHashTable];
    if (!ICCHooks) ICCHooks = [NSMutableDictionary dictionary];
    ICCInstallNameCapture();
    ICC_INSTALL("MMTabBarItemView", ICCBottom);
    ICC_INSTALL("MMMenuItemView", ICCMenu);
    ICC_INSTALL("MMTableViewCell", ICCGlobal);
}
void ICCRefreshExtraVisibleTargets(void) {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ ICCRefreshExtraVisibleTargets(); }); return; }
    for (UIView *owner in ICCOwners.allObjects) ICCApply(owner, 2);
}

// Snapshot only known owners and their weak tracked leaves; never enumerate windows.
static NSDictionary *ICCDiagnosticStatus(void) {
    NSUInteger owners[ICCTargetCount] = {0}, leaves[ICCTargetCount] = {0}, present[ICCTargetCount] = {0};
    for (UIView *owner in ICCOwners.allObjects) {
        ICCTarget target = ICCTargetForOwner(owner);
        if (target >= ICCTargetCount) continue;
        ++owners[target];
        NSHashTable<UIView *> *tracked = objc_getAssociatedObject(owner, &ICCLeavesKey);
        for (UIView *leaf in tracked.allObjects) {
            ++leaves[target];
            if ([leaf.layer animationForKey:ICCAnimationKey]) ++present[target];
        }
    }
    NSMutableDictionary *targets = [NSMutableDictionary dictionaryWithCapacity:ICCTargetCount];
    @synchronized (ICCSettingsController.class) {
        for (NSUInteger i = 0; i < ICCTargetCount; ++i) {
            ICCDiagnostic d = ICCDiagnostics[i];
            NSMutableDictionary *reasons = [NSMutableDictionary dictionaryWithCapacity:ICCReasonCount];
            for (NSUInteger r = 0; r < ICCReasonCount; ++r)
                reasons[ICCString(ICCReasonNames[r])] = @(d.reasons[r]);
            targets[ICCString(ICCTargetNames[i])] = @{
                @"entered":@(d.entered), @"enabledEntered":@(d.enabledEntered),
                @"layoutEntered":@(d.layout), @"windowEntered":@(d.window), @"refreshEntered":@(d.refresh),
                @"leafFound":@(d.leafFound), @"effectSubmissions":@(d.effectSubmissions),
                @"animationPresentImmediatelyAfterAdd":@(d.addedPresent),
                @"animationMissingImmediatelyAfterAdd":@(d.addedMissing),
                @"ownAnimationRemovals":@(d.clearRemoved),
                @"listApplied":@(d.listApplied), @"listSuppressed":@(d.listSuppressed),
                @"knownOwnersNow":@(owners[i]), @"trackedLeavesNow":@(leaves[i]),
                @"ownAnimationStillPresentNow":@(present[i]),
                @"lastReason":ICCString(ICCReasonNames[d.lastReason]), @"reasonCounts":reasons
            };
        }
    }
    return targets;
}
NSDictionary<NSString *, id> *ICCExtraRuntimeStatus(void) {
    if (![NSThread isMainThread]) {
        __block NSDictionary *status; dispatch_sync(dispatch_get_main_queue(), ^{ status = ICCExtraRuntimeStatus(); }); return status;
    }
    return @{@"pluginVersion":@"1.4.0",
             @"targets":ICCDiagnosticStatus(),
             @"evidenceVersion":@"8.0.78",
             @"evidenceTargets":@{ICCString(ICCTargetNames[0]):ICCString(ICCEvidenceNames[0]),
                                  ICCString(ICCTargetNames[1]):ICCString(ICCEvidenceNames[1]),
                                  ICCString(ICCTargetNames[2]):ICCString(ICCEvidenceNames[2])},
             @"counterScope":@"process-lifetime-saturating-events-not-unique-views",
             @"effectProof":@"submission-and-key-presence-only-not-rendered-pixels-or-visual-success",
             @"visualTechnique":@"additive-presentation-transform-device-validation-pending",
             @"nameCapture":@{@"imageNamed":@(ICCImageNamedOrig != NULL),
                              @"imageWithContentsOfFile":@(ICCImageFileOrig != NULL),
                              @"imageNamed:inBundle":@(ICCImageNamedBundleOld != NULL),
                              @"imageNamed:inBundle:compatibleWithTraitCollection":@(ICCImageNamedBundleTraitOld != NULL),
                              @"MMThemeManager.imageNamed":@(ICCThemeNamedOld != NULL),
                              @"MMThemeManager.imageNamed:warnIfNotFound":@(ICCThemeNamedWarnOld != NULL),
                              @"WCSVGImage.imageNamed":@(ICCSVGNamedOld != NULL),
                              @"WCSVGImage.imageNamed:size:color:alpha:rotate":@(ICCNamedSizeColorAlphaRotateOld != NULL)},
             @"hooks":[ICCHooks copy] ?: @{}};
}

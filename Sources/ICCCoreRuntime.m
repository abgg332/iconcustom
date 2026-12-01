// IconCustom core adapters: four conversation / composer surfaces.
#import "ICC.h"
#import "ICCPolicy.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <QuartzCore/QuartzCore.h>
#import <substrate.h>
#import <math.h>
#import <string.h>
#import <stdint.h>

// Fixed-size, process-lifetime aggregates only. No model, key, class-name samples,
// image content or per-contact diagnostics are retained or exported.
typedef NS_ENUM(NSUInteger, ICCTarget) {
    ICCContactsTarget, ICCMessageTarget, ICCToolbarTarget,
    ICCAttachmentTarget, ICCConversationTarget, ICCTargetCount
};
typedef NS_ENUM(NSUInteger, ICCReason) {
    ICCNeverEntered, ICCDisabled, ICCNoWindow, ICCOffMain, ICCReentrant,
    ICCGetterUnavailable, ICCModelMissing, ICCModelWrongType, ICCIvarUnavailable,
    ICCIdentityKeyInvalid, ICCIdentityMismatch, ICCClassifierUnavailable,
    ICCUnknownIdentity, ICCHeadOutsideOwner, ICCAvatarImageInvalid,
    ICCAvatarTreeRejected, ICCButtonInvalid, ICCButtonArrayInvalid,
    ICCImageMissing, ICCImageBoundsInvalid, ICCImageDetached, ICCUnitScale,
    ICCAnimationAddedPresent, ICCAnimationAddedMissing, ICCReuseCleared,
    ICCReasonCount
};
static const char *ICCTargetNames[ICCTargetCount] = {
    "ContactsItemView", "CommonMessageCellView", "MMInputToolView",
    "SelectAttachmentView", "NewMainFrameCell"
};
static const char *ICCReasonNames[ICCReasonCount] = {
    "never-entered", "switch-off", "owner-no-window", "off-main-thread", "reentrant-skipped",
    "getter-missing-or-abi-rejected", "model-or-head-nil", "model-or-head-type-rejected", "ivar-missing-or-abi-rejected",
    "identity-key-nil-empty-or-type-rejected", "identity-key-mismatch", "classification-getter-missing-or-abi-rejected",
    "unknown-contact-kind-skipped", "head-outside-owner", "avatar-image-type-or-parent-rejected",
    "avatar-tree-rejected", "button-type-or-parent-rejected", "button-array-nil-type-or-limit-rejected",
    "image-leaf-nil-or-no-image", "image-leaf-empty-or-nonfinite-bounds", "image-leaf-detached",
    "effective-scale-100-percent", "animation-added-and-key-present", "animation-added-but-key-missing", "reuse-cleared"
};
typedef struct {
    uint64_t entered, enabledEntered, layout, window, refresh, reuse;
    uint64_t modelMatched, imageFound, effectSubmissions, addedPresent, addedMissing, clearRemoved;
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

static NSString *const ICCAnimationKey = @"com.zuotian.iconcustom.core.visual-scale";
static NSHashTable<UIView *> *ICCOwners;
static NSMutableDictionary *ICCHooks;
static char ICCLeavesKey;
static BOOL ICCBusy;
static const char *ICCUnqual(const char *t) {
    return ICCSkipQualifiers(t);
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
static id ICCGet(id o, const char *sel, ICCTarget target) {
    SEL s = sel_registerName(sel);
    if (!o) { ICCRecord(target, ICCModelMissing); return nil; }
    if (!ICCABI(class_getInstanceMethod(object_getClass(o), s), '@', 2)) {
        ICCRecord(target, ICCGetterUnavailable); return nil;
    }
    @try {
        id value = ((id (*)(id, SEL))objc_msgSend)(o, s);
        if (!value) ICCRecord(target, ICCModelMissing);
        return value;
    } @catch (__unused NSException *e) { ICCRecord(target, ICCGetterUnavailable); return nil; }
}
static id ICCIvar(id o, const char *name, ICCTarget target) {
    if (!o) { ICCRecord(target, ICCModelMissing); return nil; }
    Ivar i = class_getInstanceVariable(object_getClass(o), name);
    if (!i || *ICCUnqual(ivar_getTypeEncoding(i)) != '@') {
        ICCRecord(target, ICCIvarUnavailable); return nil;
    }
    id value = object_getIvar(o, i);
    if (!value) ICCRecord(target, ICCModelMissing);
    return value;
}
static BOOL ICCContactMatchesHead(id contact, id head, ICCTarget target) {
    if (!contact || !head) { ICCRecord(target, ICCModelMissing); return NO; }
    if (!ICCIs(contact, "CContact") || !ICCIs(head, "MMHeadImageView")) {
        ICCRecord(target, ICCModelWrongType); return NO;
    }
    // Equality is only a linkage/reuse guard. Neither key is retained or exported.
    id contactKey = ICCGet(contact, "m_nsUsrName", target);
    id headKey = ICCGet(head, "nsUsrName", target);
    if (![contactKey isKindOfClass:NSString.class] || ![headKey isKindOfClass:NSString.class]
        || [contactKey length] == 0 || [headKey length] == 0) {
        ICCRecord(target, ICCIdentityKeyInvalid); return NO;
    }
    if (![headKey isEqualToString:contactKey]) { ICCRecord(target, ICCIdentityMismatch); return NO; }
    ICCCount(target, &ICCDiagnostics[target].modelMatched);
    return YES;
}
static NSInteger ICCContactKind(id contact, ICCTarget target, NSInteger *legacyKind) {
    // Keep legacy diagnostic meaning separate from the effective production kind.
    if (legacyKind) *legacyKind = 0;
    if (!ICCIs(contact, "CContact")) { ICCRecord(target, ICCModelWrongType); return 0; }
    SEL brand = sel_registerName("isBrandContact");
    SEL normal = sel_registerName("isNormalContact");
    Method b = class_getInstanceMethod(object_getClass(contact), brand);
    Method n = class_getInstanceMethod(object_getClass(contact), normal);
    if (!ICCABI(b, 'B', 2) || !ICCABI(n, 'B', 2)) {
        ICCRecord(target, ICCClassifierUnavailable); return 0;
    }
    @try {
        BOOL isBrand = ((BOOL (*)(id, SEL))objc_msgSend)(contact, brand);
        BOOL isNormal = isBrand ? NO : ((BOOL (*)(id, SEL))objc_msgSend)(contact, normal);
        NSInteger kind = ICCClassify(true, true, isBrand, isNormal);
        if (legacyKind) *legacyKind = kind;
        if (kind) return kind; // Brand > normal; never read other categories.
        // Only the exact, linked conversation-list path may use these fallbacks.
        if (target == ICCConversationTarget) {
            SEL chatroom = sel_registerName("isChatroom");
            Method m = class_getInstanceMethod(object_getClass(contact), chatroom);
            if (!ICCABI(m, 'B', 2)) {
                ICCRecord(target, ICCClassifierUnavailable); return 0;
            }
            if (((BOOL (*)(id, SEL))objc_msgSend)(contact, chatroom)) return 1;
            SEL openIM = sel_registerName("isOpenImContact");
            Method oi = class_getInstanceMethod(object_getClass(contact), openIM);
            if (!ICCABI(oi, 'B', 2)) {
                ICCRecord(target, ICCClassifierUnavailable); return 0;
            }
            if (((BOOL (*)(id, SEL))objc_msgSend)(contact, openIM)) return 3;
        }
        ICCRecord(target, ICCUnknownIdentity);
        return 0;
    } @catch (__unused NSException *e) { ICCRecord(target, ICCClassifierUnavailable); return 0; }
}
static CGFloat ICCBound(CGFloat s, CGFloat max) {
    return (CGFloat)ICCClampedScale(s, max);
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
static UIView *ICCAvatar(id head, ICCTarget target) {
    if (!ICCIs(head, "MMHeadImageView") || ![head isKindOfClass:UIView.class]) {
        ICCRecord(target, ICCModelWrongType); return nil;
    }
    id image = ICCGet(head, "headImageView", target);
    if (![image isKindOfClass:UIImageView.class] || [image superview] != head) {
        ICCRecord(target, ICCAvatarImageInvalid); return nil;
    }
    ICCCount(target, &ICCDiagnostics[target].imageFound);
    if (!((UIImageView *)image).image) { ICCRecord(target, ICCImageMissing); return nil; }
    NSArray<UIView *> *children = [(UIView *)head subviews];
    if (children.count == 0 || children.count > 4) { ICCRecord(target, ICCAvatarTreeRejected); return nil; }
    // 8.0.54 declares MMUILongPressImageView, but omits its superclass.
    // That is NOT evidence to admit arbitrary UIView wrappers on 8.0.70.
    // Keep the image-only bounded subtree until device/type evidence exists.
    NSMutableArray<UIView *> *pending = [children mutableCopy];
    NSUInteger visited = 0;
    while (pending.count) {
        UIView *child = pending.lastObject;
        [pending removeLastObject];
        if (++visited > 16 || ![child isKindOfClass:UIImageView.class] || child.subviews.count > 4) {
            ICCRecord(target, ICCAvatarTreeRejected); return nil;
        }
        [pending addObjectsFromArray:child.subviews];
        if (pending.count > 16) { ICCRecord(target, ICCAvatarTreeRejected); return nil; }
    }
    return head;
}
static void ICCVisual(UIView *owner, UIView *leaf, CGFloat scale, ICCTarget target) {
    if (!leaf) { ICCRecord(target, ICCImageMissing); return; }
    // Non-UIImageView leaves can only be the exact previously validated avatar shell.
    if (![leaf isKindOfClass:UIImageView.class] && !ICCIs(leaf, "MMHeadImageView")) {
        ICCRecord(target, ICCAvatarImageInvalid); return;
    }
    if ([leaf isKindOfClass:UIImageView.class]) {
        ICCCount(target, &ICCDiagnostics[target].imageFound);
        if (!((UIImageView *)leaf).image) { ICCRecord(target, ICCImageMissing); return; }
        // Per-icon whitelist takes precedence over this surface's slider. Only
        // applies when at least one name rule exists; with an empty list the
        // resolver returns the incoming scale unchanged.
        scale = ICCWhitelistedScaleForImage(((UIImageView *)leaf).image, scale);
    }
    if (![leaf isDescendantOfView:owner] || !leaf.window) { ICCRecord(target, ICCImageDetached); return; }
    CGSize size = leaf.bounds.size;
    if (!isfinite(size.width) || !isfinite(size.height) || size.width <= 0 || size.height <= 0) {
        ICCRecord(target, ICCImageBoundsInvalid); return;
    }
    if (fabs(scale - 1) < 0.000001) { ICCRecord(target, ICCUnitScale); return; }
    NSHashTable *leaves = objc_getAssociatedObject(owner, &ICCLeavesKey);
    if (!leaves) {
        leaves = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(owner, &ICCLeavesKey, leaves, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [leaves addObject:leaf];
    // Presentation-only. Apple's additive docs permit transform concatenation;
    // duration=0 is resolved by CALayer's transaction duration, not proof of failure.
    // Do not change model geometry, hit regions, or any other animation key.
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform"];
    NSValue *v = [NSValue valueWithCATransform3D:CATransform3DMakeScale(scale, scale, 1)];
    a.fromValue = v; a.toValue = v; a.additive = YES; a.cumulative = NO;
    a.duration = 0; a.fillMode = kCAFillModeBoth; a.removedOnCompletion = NO;
    [leaf.layer addAnimation:a forKey:ICCAnimationKey];
    ICCCount(target, &ICCDiagnostics[target].effectSubmissions);
    BOOL attached = [leaf.layer animationForKey:ICCAnimationKey] != nil;
    ICCCount(target, attached ? &ICCDiagnostics[target].addedPresent : &ICCDiagnostics[target].addedMissing);
    ICCRecord(target, attached ? ICCAnimationAddedPresent : ICCAnimationAddedMissing);
}
static BOOL ICCPanelVisible(UIView *view, UIView *owner) {
    if (!view || !owner || !owner.window || view.window != owner.window ||
        ![view isDescendantOfView:owner]) return NO;
    UIView *node = view;
    for (NSUInteger i = 0; i < 16 && node; ++i, node = node.superview) {
        if (node.hidden || !isfinite(node.alpha) || node.alpha <= 0.01 ||
            node.layer.hidden || !isfinite(node.layer.opacity) || node.layer.opacity <= 0.01)
            return NO;
        if (node == owner) return YES;
    }
    return NO;
}
static UIView *ICCAttachmentCarrier(UIView *owner, UIButton *button, ICCTarget target) {
    (void)target;
    if (!button || ![button isDescendantOfView:owner] || !button.window) return nil;
    UIImageView *standard = button.imageView;
    if (standard.image) return ICCPanelVisible(standard, button) ? standard : nil;
    CGRect bounds = button.bounds;
    if (!isfinite(bounds.size.width) || !isfinite(bounds.size.height) ||
        bounds.size.width <= 0 || bounds.size.height <= 0) return nil;
    UIView *nodes[16] = {button};
    NSUInteger depths[16] = {0}, tail = 1;
    UIView *views[16] = {nil};
    ICCCarrierCandidate candidates[16] = {0};
    BOOL incomplete = NO;
    NSUInteger count = 0;
    for (NSUInteger n = 0; n < tail; ++n) {
        UIView *view = nodes[n];
        if ([view isKindOfClass:UIImageView.class] && view != standard &&
            ((UIImageView *)view).image && ICCPanelVisible(view, button)) {
            if (count >= 16) { incomplete = YES; break; }
            CGRect r = [view convertRect:view.bounds toView:button];
            if (!isfinite(r.origin.x) || !isfinite(r.origin.y) ||
                !isfinite(r.size.width) || !isfinite(r.size.height) ||
                r.size.width <= 0 || r.size.height <= 0) return nil;
            UIImage *nodeImage = ((UIImageView *)view).image;
            UIImage *backgroundImage = button.currentBackgroundImage;
            candidates[count] = (ICCCarrierCandidate){
                r.origin.x, r.origin.y, r.size.width, r.size.height, YES,
                YES, backgroundImage && nodeImage == backgroundImage};
            views[count++] = view;
        }
        NSArray<UIView *> *children = view.subviews;
        if (depths[n] >= 3) { if (children.count) incomplete = YES; continue; }
        if (children.count > 8) incomplete = YES;
        for (NSUInteger c = 0; c < MIN(children.count, (NSUInteger)8); ++c) {
            if (tail >= 16) { incomplete = YES; break; }
            nodes[tail] = children[c]; depths[tail] = depths[n] + 1; ++tail;
        }
    }
    if (incomplete) return nil;
    int selected = ICCSelectPanelCarrier(candidates, count, bounds.origin.x, bounds.origin.y,
        bounds.size.width, bounds.size.height);
    return selected >= 0 ? views[selected] : nil;
}
static void ICCApply(UIView *owner, NSUInteger source) {
    ICCTarget target = ICCTargetForOwner(owner);
    if (target >= ICCTargetCount) return;
    ICCDiagnostic *d = &ICCDiagnostics[target];
    ICCCount(target, &d->entered);
    ICCCount(target, source == 0 ? &d->layout : (source == 1 ? &d->window : &d->refresh));
    if (![NSThread isMainThread]) { ICCRecord(target, ICCOffMain); return; }
    ICCConfig c = ICCCurrentConfig();
    if (c.enabled) ICCCount(target, &d->enabledEntered);
    if (ICCBusy) { ICCRecord(target, ICCReentrant); return; }
    ICCBusy = YES;
    @try {
        [ICCOwners addObject:owner]; ICCClear(owner);
        if (!c.enabled) { ICCRecord(target, ICCDisabled); return; }
        if (!owner.window) { ICCRecord(target, ICCNoWindow); return; }
        if (target == ICCToolbarTarget) {
            const char *names[] = {"inputModeChangeButton", "expressionButton", "attachmentButton"};
            for (unsigned i = 0; i < 3; ++i) {
                id b = ICCGet(owner, names[i], target);
                if (!b) continue;
                if (![b isKindOfClass:UIButton.class] || ![b isDescendantOfView:owner]) {
                    ICCRecord(target, ICCButtonInvalid); continue;
                }
                ICCVisual(owner, ((UIButton *)b).imageView, ICCBound(c.toolbarScale, 1.5), target);
            }
        } else if (target == ICCAttachmentTarget) {
            id buttons = ICCIvar(owner, "m_arrAttachmentButton", target);
            if (!buttons) return;
            if (![buttons isKindOfClass:NSArray.class] || [buttons count] == 0 || [buttons count] > 64) {
                ICCRecord(target, ICCButtonArrayInvalid); return;
            }
            for (id b in [buttons copy]) {
                if (!ICCIs(b, "AttachmentButton") || ![b isKindOfClass:UIButton.class] || ![b isDescendantOfView:owner]) {
                    ICCRecord(target, ICCButtonInvalid); continue;
                }
                UIView *carrier = ICCAttachmentCarrier(owner, (UIButton *)b, target);
                if (carrier) ICCVisual(owner, carrier, ICCBound(c.attachmentScale, 1.5), target);
                else ICCRecord(target, ICCImageMissing);
            }
        } else {
            id head = nil, contact = nil;
            if (target == ICCContactsTarget) {
                head = ICCGet(owner, "m_headImage", target);
                if (!head) return;
                contact = ICCGet(owner, "m_contact", target);
            } else if (target == ICCConversationTarget) {
                id item = ICCIvar(owner, "m_itemView", target);
                if (!item) return;
                if (!ICCIs(item, "MainFrameItemView") || ![item isKindOfClass:UIView.class] || ![item isDescendantOfView:owner]) {
                    ICCRecord(target, ICCModelWrongType); return;
                }
                head = ICCGet(item, "m_frameHeadView", target);
                if (!head) return;
                id data = ICCGet(item, "m_cellData", target);
                if (!data) return;
                if (!ICCIs(data, "MainFrameCellData")) { ICCRecord(target, ICCModelWrongType); return; }
                id session = ICCGet(data, "m_sessionInfo", target);
                if (!session) return;
                if (!ICCIs(session, "MMSessionInfo")) { ICCRecord(target, ICCModelWrongType); return; }
                contact = ICCGet(session, "m_contact", target);
            } else if (target == ICCMessageTarget) {
                head = ICCGet(owner, "getHeadImageView", target);
                if (!head) return;
                id model = ICCGet(owner, "viewModel", target);
                if (!model) return;
                if (!ICCIs(model, "BaseMessageViewModel")) { ICCRecord(target, ICCModelWrongType); return; }
                contact = ICCGet(model, "contact", target);
            }
            if (!contact) return;
            BOOL linked = ICCContactMatchesHead(contact, head, target);
            NSInteger legacyKind = 0;
            NSInteger kind = linked ? ICCContactKind(contact, target, &legacyKind) : 0;
            if (!kind) return;
            if (![head isKindOfClass:UIView.class] || ![head isDescendantOfView:owner]) {
                ICCRecord(target, ICCHeadOutsideOwner); return;
            }
            UIView *shell = ICCAvatar(head, target);
            if (shell) ICCVisual(owner, shell, ICCBound(kind == 2 ? c.publicScale : c.friendScale, 1.25), target);
        }
    } @finally { ICCBusy = NO; }
}

// Each target has its own original IMP slot; no UIView/UIImageView hook.
#define ICC_SLOT(NAME) \
static IMP NAME##LayoutOld, NAME##MoveOld, NAME##ReuseOld; \
static void NAME##Layout(id s, SEL c) { ((void (*)(id, SEL))NAME##LayoutOld)(s,c); ICCApply(s, 0); } \
static void NAME##Move(id s, SEL c) { ((void (*)(id, SEL))NAME##MoveOld)(s,c); ICCApply(s, 1); } \
static void NAME##Reuse(id s, SEL c) { ICCClear(s); ((void (*)(id, SEL))NAME##ReuseOld)(s,c); ICCClear(s); ICCTarget t = ICCTargetForOwner(s); if (t < ICCTargetCount) { ICCCount(t, &ICCDiagnostics[t].reuse); ICCRecord(t, ICCReuseCleared); } }
ICC_SLOT(ICCContacts)
ICC_SLOT(ICCMessage)
ICC_SLOT(ICCToolbar)
ICC_SLOT(ICCAttachment)
ICC_SLOT(ICCConversation)
static BOOL ICCHook(Class cls, const char *name, IMP replacement, IMP *old) {
    if (*old) return YES;
    SEL s = sel_registerName(name);
    Method m = class_getInstanceMethod(cls, s);
    if (!ICCABI(m, 'v', 2)) return NO;
    // Materialize inherited UIKit method on concrete host class first.
    class_addMethod(cls, s, method_getImplementation(m), method_getTypeEncoding(m));
    MSHookMessageEx(cls, s, replacement, old);
    return *old != NULL;
}
#define ICC_INSTALL(CLASS, NAME) do { \
Class c = objc_getClass(CLASS); \
if (c && [c isSubclassOfClass:UIView.class]) { \
 BOOL l = ICCHook(c,"layoutSubviews",(IMP)NAME##Layout,&NAME##LayoutOld); \
 BOOL w = ICCHook(c,"didMoveToWindow",(IMP)NAME##Move,&NAME##MoveOld); \
 BOOL r = ICCHook(c,"prepareForReuse",(IMP)NAME##Reuse,&NAME##ReuseOld); \
 ICCHooks[@CLASS] = @{@"classPresent":@YES, @"layout":@(l), @"window":@(w), @"reuse":@(r)}; \
} else { ICCHooks[@CLASS] = @{@"classPresent":@NO, @"layout":@NO, @"window":@NO, @"reuse":@NO}; } } while(0)
void ICCStartCoreRuntime(void) {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ ICCStartCoreRuntime(); }); return; }
    if (!ICCOwners) ICCOwners = [NSHashTable weakObjectsHashTable];
    if (!ICCHooks) ICCHooks = [NSMutableDictionary dictionary];
    ICC_INSTALL("ContactsItemView", ICCContacts);
    ICC_INSTALL("CommonMessageCellView", ICCMessage);
    ICC_INSTALL("MMInputToolView", ICCToolbar);
    ICC_INSTALL("SelectAttachmentView", ICCAttachment);
    ICC_INSTALL("NewMainFrameCell", ICCConversation);
}
void ICCRefreshCoreVisibleTargets(void) {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ ICCRefreshCoreVisibleTargets(); }); return; }
    for (UIView *owner in ICCOwners.allObjects) ICCApply(owner, 2);
}
// Snapshot only known owners/their weak tracked leaves. Never enumerate windows.
static NSDictionary *ICCDiagnosticStatus(void) {
    NSUInteger owners[ICCTargetCount] = {0}, leaves[ICCTargetCount] = {0};
    NSUInteger present[ICCTargetCount] = {0};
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
                reasons[@(ICCReasonNames[r])] = @(d.reasons[r]);
            targets[@(ICCTargetNames[i])] = @{
                @"entered":@(d.entered), @"enabledEntered":@(d.enabledEntered),
                @"layoutEntered":@(d.layout), @"windowEntered":@(d.window),
                @"refreshEntered":@(d.refresh), @"reuseEntered":@(d.reuse),
                @"modelMatchApplicable":@(i != ICCToolbarTarget && i != ICCAttachmentTarget),
                @"modelMatched":@(d.modelMatched), @"imageFound":@(d.imageFound),
                @"effectSubmissions":@(d.effectSubmissions),
                @"animationPresentImmediatelyAfterAdd":@(d.addedPresent),
                @"animationMissingImmediatelyAfterAdd":@(d.addedMissing),
                @"ownAnimationRemovals":@(d.clearRemoved),
                @"knownOwnersNow":@(owners[i]), @"trackedLeavesNow":@(leaves[i]),
                @"ownAnimationStillPresentNow":@(present[i]),
                @"ownAnimationMissingNow":@(leaves[i] - present[i]),
                @"lastReason":@(ICCReasonNames[d.lastReason]), @"reasonCounts":reasons
            };
        }
    }
    return targets;
}
NSDictionary<NSString *, id> *ICCCoreRuntimeStatus(void) {
    if (![NSThread isMainThread]) {
        __block NSDictionary *s; dispatch_sync(dispatch_get_main_queue(), ^{ s = ICCCoreRuntimeStatus(); }); return s;
    }
    return @{@"targets":ICCDiagnosticStatus(),
             @"pluginVersion":@"1.4.0",
             @"counterScope":@"process-lifetime-saturating-events-not-unique-views",
             @"counterScopeAppliesTo":@"targets",
             @"effectProof":@"submission-and-key-presence-only-not-rendered-pixels-or-visual-success",
             @"modelMatchMeaning":@"exact-contact-avatar-key-equality-before-classification; toolbar-and-attachment-not-applicable",
             @"reasonCountMeaning":@"stage-events; multiple-reasons-or-leaves-per-entry; lastReason-is-not-a-summary",
             @"headerEvidenceVersion":@"8.0.54", @"deviceConfirmedVersion":@"8.0.78",
             @"compatibility":@"runtime-guarded-no-version-gate", @"hooks":[ICCHooks copy] ?: @{},
             @"unknownIdentitySkipped":@YES, @"conversationList":@"guarded-cell-item-data-session-contact-path",
             @"chatSenderBinding":@"requires-exact-declared-contact-avatar-key-match-otherwise-skipped",
             @"visualTechnique":@"additive-presentation-animation-device-confirmed"};
}

#import <UIKit/UIKit.h>
#import "WcMaxCompat.h"
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import "WcMaxStyleColorCache.h"


static CAShapeLayer* CHCreateShapeBorderLayer(CGRect bounds, CGFloat borderWidth, UIColor *borderColor, CGFloat cornerRadius, NSString *position, NSString *name) {
    CAShapeLayer *shapeLayer = [CAShapeLayer layer];
    shapeLayer.name = name;
    shapeLayer.fillColor = [UIColor clearColor].CGColor;
    shapeLayer.strokeColor = borderColor.CGColor;
    shapeLayer.lineWidth = borderWidth;
    UIBezierPath *path = [UIBezierPath bezierPath];
    CGFloat halfBorder = borderWidth / 2.0f;
    if ([position isEqualToString:@"top"]) {
        [path moveToPoint:CGPointMake(halfBorder, bounds.size.height)];
        [path addLineToPoint:CGPointMake(halfBorder, cornerRadius + halfBorder)];
        [path addArcWithCenter:CGPointMake(cornerRadius + halfBorder, cornerRadius + halfBorder)
                        radius:cornerRadius
                    startAngle:M_PI
                      endAngle:3 * M_PI / 2.0
                     clockwise:YES];
        [path addLineToPoint:CGPointMake(bounds.size.width - cornerRadius - halfBorder, halfBorder)];
        [path addArcWithCenter:CGPointMake(bounds.size.width - cornerRadius - halfBorder, cornerRadius + halfBorder)
                        radius:cornerRadius
                    startAngle:3 * M_PI / 2.0
                      endAngle:0
                     clockwise:YES];
        [path addLineToPoint:CGPointMake(bounds.size.width - halfBorder, bounds.size.height)];
    } else if ([position isEqualToString:@"bottom"]) {
        [path moveToPoint:CGPointMake(halfBorder, 0)];
        [path addLineToPoint:CGPointMake(halfBorder, bounds.size.height - cornerRadius - halfBorder)];
        [path addArcWithCenter:CGPointMake(cornerRadius + halfBorder, bounds.size.height - cornerRadius - halfBorder)
                        radius:cornerRadius
                    startAngle:M_PI
                      endAngle:M_PI / 2.0
                     clockwise:NO];
        [path addLineToPoint:CGPointMake(bounds.size.width - cornerRadius - halfBorder, bounds.size.height - halfBorder)];
        [path addArcWithCenter:CGPointMake(bounds.size.width - cornerRadius - halfBorder, bounds.size.height - cornerRadius - halfBorder)
                        radius:cornerRadius
                    startAngle:M_PI / 2.0
                      endAngle:0
                     clockwise:NO];
        [path addLineToPoint:CGPointMake(bounds.size.width - halfBorder, 0)];
    }
    shapeLayer.path = path.CGPath;
    shapeLayer.frame = bounds;
    return shapeLayer;
}

// 声明 WCSearchBar 类及其属性
@interface WCSearchBar : UIView
@property (retain, nonatomic) UIView *searchBoxContainer;
@end

@interface MMHeadImageView : UIView
@property (retain, nonatomic) UIView *headImageView;
@end

@interface FakeHeadImageView : UIView
@end

@interface MenuButton : UIButton
@end

@interface MMAssetView : UIView
@end

@interface WCImageFullScreenViewContainer : UIView
@property (retain, nonatomic) UIView *m_container;
@end

@interface WCSNSNodeVideoView : UIView
@property (retain, nonatomic) UIView *thumbImageView;
@property (retain, nonatomic) UIView *playerView;
@end

@interface WCContentItemFinderView : UIView
@property (retain, nonatomic) UIView *contentImageView;
@end

@interface WCImageView : UIView
@end

@interface MMEmoticonView : UIView
@end

@interface EmoticonViewWithPreview : UIView
@property (retain, nonatomic) UIView *m_emoticonView;
@end

@interface EmoticonCustomManageView : UIView
@property (retain, nonatomic) UIView *contentContainerView;
@end

@interface MMInputToolView : UIView
@property (retain, nonatomic) UIView *toolView;
@end

@interface MMGrowTextView : UIView
@end

@interface MMTransparentButton : UIView
@end

@interface MMNewMsgContentNavBar : UIView
@end

@interface MMMsgContentNavBar : UIView
@end

// 头像圆角配置键
static NSString * const kAvatarCornerEnabledKey = @"kAvatarCornerEnabled";   // 总开关
static NSString * const kAvatarCornerPercentKey = @"kAvatarCornerPercent";   // 圆角百分比 0-100，默认 100
static NSString * const kAvatarBorderEnabledKey = @"kAvatarBorderEnabled";   // 边框开关
static NSString * const kAvatarBorderWidthKey = @"kAvatarBorderWidth";       // 边框宽度(px)
static NSString * const kAvatarBorderColorKey = @"kAvatarBorderColor";       // 边框颜色（NSData<UIColor>）

// 搜索框圆角配置键
static NSString * const kSearchCornerEnabledKey = @"kSearchCornerEnabled";   // 总开关
static NSString * const kSearchCornerRadiusKey = @"kSearchCornerRadius";   // 圆角半径
static NSString * const kSearchBorderEnabledKey = @"kSearchBorderEnabled";   // 边框开关
static NSString * const kSearchBorderWidthKey = @"kSearchBorderWidth";       // 边框宽度(px)
static NSString * const kSearchBorderColorKey = @"kSearchBorderColor";       // 边框颜色（NSData<UIColor>）

// 左滑菜单圆角配置键
static NSString * const kSlideMenuCornerEnabledKey = @"kSlideMenuCornerEnabled";
static NSString * const kSlideMenuCornerRadiusKey = @"kSlideMenuCornerRadius";
static NSString * const kSlideMenuBorderEnabledKey = @"kSlideMenuBorderEnabled";
static NSString * const kSlideMenuBorderWidthKey = @"kSlideMenuBorderWidth";
static NSString * const kSlideMenuBorderColorKey = @"kSlideMenuBorderColor";

// 相册选择圆角配置键
static NSString * const kAlbumCornerEnabledKey = @"kAlbumCornerEnabled";
static NSString * const kAlbumCornerRadiusKey = @"kAlbumCornerRadius";
static NSString * const kAlbumBorderEnabledKey = @"kAlbumBorderEnabled";
static NSString * const kAlbumBorderWidthKey = @"kAlbumBorderWidth";
static NSString * const kAlbumBorderColorKey = @"kAlbumBorderColor";

// 配置键：朋友圈圆角相关
static NSString * const kMomentsCornerEnabledKey = @"kMomentsCornerEnabled";
static NSString * const kMomentsCornerRadiusKey = @"kMomentsCornerRadius";
static NSString * const kMomentsBorderEnabledKey = @"kMomentsBorderEnabled";
static NSString * const kMomentsBorderWidthKey = @"kMomentsBorderWidth";
static NSString * const kMomentsBorderColorKey = @"kMomentsBorderColor";

// 配置键：表情包圆角相关
static NSString * const kEmoticonCornerEnabledKey = @"kEmoticonCornerEnabled";
static NSString * const kEmoticonCornerRadiusKey = @"kEmoticonCornerRadius";
static NSString * const kEmoticonBorderEnabledKey = @"kEmoticonBorderEnabled";
static NSString * const kEmoticonBorderWidthKey = @"kEmoticonBorderWidth";
static NSString * const kEmoticonBorderColorKey = @"kEmoticonBorderColor";

// 配置键：底部输入工具栏圆角相关
static NSString * const kInputToolCornerEnabledKey = @"kInputToolCornerEnabled";
static NSString * const kInputToolCornerRadiusKey = @"kInputToolCornerRadius";
static NSString * const kInputToolBorderEnabledKey = @"kInputToolBorderEnabled";
static NSString * const kInputToolBorderWidthKey = @"kInputToolBorderWidth";
static NSString * const kInputToolBorderColorKey = @"kInputToolBorderColor";

// 配置键：聊天界面顶部导航栏圆角相关
static NSString * const kChatNavBarCornerEnabledKey = @"kChatNavBarCornerEnabled";
static NSString * const kChatNavBarCornerRadiusKey = @"kChatNavBarCornerRadius";
static NSString * const kChatNavBarBorderEnabledKey = @"kChatNavBarBorderEnabled";
static NSString * const kChatNavBarBorderWidthKey = @"kChatNavBarBorderWidth";
static NSString * const kChatNavBarBorderColorKey = @"kChatNavBarBorderColor";

// 配置键：输入框圆角相关
static NSString * const kInputBoxCornerEnabledKey = @"kInputBoxCornerEnabled";
static NSString * const kInputBoxCornerRadiusKey = @"kInputBoxCornerRadius";
static NSString * const kInputBoxBorderEnabledKey = @"kInputBoxBorderEnabled";
static NSString * const kInputBoxBorderWidthKey = @"kInputBoxBorderWidth";
static NSString * const kInputBoxBorderColorKey = @"kInputBoxBorderColor";

// 头像圆角模式（对标 xmzs：关闭 / 全局 / 单独）
// 0 关闭；1 全局（用 kAvatarCornerPercent）；2 单独（聊天头像 / 其他头像分开）
static BOOL WBAvatarInChat(UIView *view) {
    for (UIView *v = view.superview; v; v = v.superview) {
        NSString *name = NSStringFromClass([v class]);
        if ([name containsString:@"MessageCellView"] || [name containsString:@"MsgContent"]) return YES;
    }
    return NO;
}

static NSInteger WBAvatarPercentForKey(NSUserDefaults *d, UIView *view) {
    NSInteger mode = [d integerForKey:@"kAvatarCornerMode"];
    NSString *key = kAvatarCornerPercentKey;
    if (mode == 2) {
        key = WBAvatarInChat(view) ? @"kAvatarCornerChatPercent" : @"kAvatarCornerOtherPercent";
    }
    if ([d objectForKey:key] == nil) return (mode == 2 ? 50 : 100);
    NSInteger percent = [d integerForKey:key];
    if (percent < 0) percent = 0;
    if (percent > 100) percent = 100;
    return percent;
}

// Keep property ownership separate for each feature. Never reset properties on an untouched layer.
static char kCHOwnedStyles;
static NSUserDefaults *CHDefaults(void) {
    static NSUserDefaults *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ d = [[NSUserDefaults alloc] initWithSuiteName:@"com.wechat.enhance"]; });
    return d;
}
static CGFloat CHNumber(NSUserDefaults *d, NSString *key, CGFloat fallback) {
    id raw = [d objectForKey:key];
    CGFloat value = [raw respondsToSelector:@selector(doubleValue)] ? [raw doubleValue] : fallback;
    return isfinite(value) ? MAX(0, value) : fallback;
}
static UIView *CHChild(UIView *owner, SEL selector, BOOL fallback) {
    id child = nil;
    if ([owner respondsToSelector:selector]) {
        @try {
            NSMethodSignature *signature = [owner methodSignatureForSelector:selector];
            if (signature.numberOfArguments == 2 && signature.methodReturnType[0] == '@')
                child = ((id (*)(id, SEL))objc_msgSend)(owner, selector);
        }
        @catch (__unused NSException *exception) {}
    }
    return [child isKindOfClass:UIView.class] ? child : (!child && fallback ? owner : nil);
}
// Box only values changed by this feature; preserve a newer native/third-party value.
#define CH_UPDATE_SCALAR(PROP, TYPE, GETTER, DESIRED) do { \
    NSNumber *wanted = (DESIRED); \
    NSString *baseKey = @#PROP, *appliedKey = @#PROP @"Applied"; \
    NSNumber *last = state[appliedKey], *current = @(layer.PROP); \
    if (wanted) { \
        if (!last || ![current isEqualToNumber:last]) state[baseKey] = current; \
        if (![current isEqualToNumber:wanted]) layer.PROP = (TYPE)[wanted GETTER]; \
        state[appliedKey] = @(layer.PROP); \
    } else if (last) { \
        if ([current isEqualToNumber:last]) layer.PROP = (TYPE)[state[baseKey] GETTER]; \
        [state removeObjectForKey:baseKey]; [state removeObjectForKey:appliedKey]; \
    } \
} while (0)
static BOOL CHSameColor(CGColorRef a, CGColorRef b) {
    return a == b || (a && b && CGColorEqualToColor(a, b));
}
static CGColorRef CHStoredColor(id value) {
    return [value isKindOfClass:UIColor.class] ? [(UIColor *)value CGColor] : NULL;
}
static void CHUpdateColor(CALayer *layer, NSMutableDictionary *state, UIColor *wanted) {
    id last = state[@"borderColorApplied"];
    if (wanted) {
        if (!last || !CHSameColor(layer.borderColor, CHStoredColor(last))) {
            state[@"borderColor"] = layer.borderColor ? [UIColor colorWithCGColor:layer.borderColor] : NSNull.null;
        }
        if (!CHSameColor(layer.borderColor, wanted.CGColor)) layer.borderColor = wanted.CGColor;
        state[@"borderColorApplied"] = wanted;
    } else if (last) {
        if (CHSameColor(layer.borderColor, CHStoredColor(last))) layer.borderColor = CHStoredColor(state[@"borderColor"]);
        [state removeObjectForKey:@"borderColor"]; [state removeObjectForKey:@"borderColorApplied"];
    }
}
static void CHApply(UIView *view, NSString *feature, BOOL enabled, CGFloat radius, NSNumber *corners,
                    BOOL borderEnabled, CGFloat width, UIColor *color, NSString *shapePosition, NSString *shapeName) {
    if (![NSThread isMainThread] || ![view isKindOfClass:UIView.class]) return;
    if(WcMaxIsForeignAppearanceView(view)){enabled=NO;borderEnabled=NO;}
    CALayer *layer = view.layer;
    NSMutableDictionary *styles = objc_getAssociatedObject(layer, &kCHOwnedStyles);
    NSMutableDictionary *state = styles[feature];
    if (!enabled && !state) return;
    if (!styles) {
        styles = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(layer, &kCHOwnedStyles, styles, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!state) { state = [NSMutableDictionary dictionary]; styles[feature] = state; }
    CGFloat w = view.bounds.size.width, h = view.bounds.size.height;
    BOOL validBounds = isfinite(w) && isfinite(h) && w > 0 && h > 0;
    CGFloat limit = validBounds ? MIN(w,h) / 2 : 0;
    radius = isfinite(radius) ? MIN(MAX(0, radius), limit) : 0;
    width = isfinite(width) ? MIN(MAX(0, width), limit) : 0;
    BOOL nativeBorder = enabled && borderEnabled && !shapePosition && validBounds && width > 0;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    CH_UPDATE_SCALAR(cornerRadius, CGFloat, doubleValue, enabled ? @(radius) : nil);
    CH_UPDATE_SCALAR(masksToBounds, BOOL, boolValue, enabled ? @YES : nil);
    CH_UPDATE_SCALAR(maskedCorners, CACornerMask, unsignedIntegerValue, enabled ? corners : nil);
    CH_UPDATE_SCALAR(borderWidth, CGFloat, doubleValue, nativeBorder ? @(width) : nil);
    CHUpdateColor(layer, state, nativeBorder ? color : nil);
    CAShapeLayer *shape = state[@"shape"];
    if (enabled && borderEnabled && shapePosition && validBounds && width > 0 && color) {
        CGRect bounds = layer.bounds;
        CGFloat pathRadius = MIN(radius, MAX(0, (MIN(w,h)-width)/2));
        BOOL changed = !shape || !CGRectEqualToRect(shape.frame,bounds) || shape.lineWidth != width ||
                       !CHSameColor(shape.strokeColor,color.CGColor) || ![state[@"shapeRadius"] isEqual:@(pathRadius)];
        if (changed) {
            CAShapeLayer *newShape = CHCreateShapeBorderLayer(bounds, width, color, pathRadius, shapePosition, shapeName);
            if (!shape) { shape = newShape; state[@"shape"] = shape; }
            else { shape.frame = bounds; shape.path = newShape.path; shape.lineWidth = width; shape.strokeColor = color.CGColor; }
            state[@"shapeRadius"] = @(pathRadius);
        }
        if (shape.superlayer != layer) [layer addSublayer:shape];
    } else if (shape) {
        [shape removeFromSuperlayer]; [state removeObjectForKey:@"shape"]; [state removeObjectForKey:@"shapeRadius"];
    }
    if (!state.count) [styles removeObjectForKey:feature];
    if (!styles.count) objc_setAssociatedObject(layer, &kCHOwnedStyles, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [CATransaction commit];
}
#undef CH_UPDATE_SCALAR

static void CHApplyConfigured(UIView *view, NSString *feature, BOOL enabled, CGFloat radius, NSNumber *corners,
                              NSString *borderKey, NSString *widthKey, NSString *colorKey, NSString *position, NSString *name) {
    if (!view) return;
    NSUserDefaults *d = CHDefaults();
    BOOL border = enabled && borderKey && [d boolForKey:borderKey];
    CGFloat width = border ? CHNumber(d,widthKey,2) : 0;
    UIColor *color = border ? (WCStyleCachedColor(d,colorKey) ?: [UIColor colorWithWhite:0.85 alpha:1]) : nil;
    CHApply(view,feature,enabled,radius,corners,border,width,color,position,name);
}
static void CHAvatar(UIView *owner, UIView *target) {
    if (!target) return;
    NSUserDefaults *d = CHDefaults();
    BOOL enabled = [d boolForKey:kAvatarCornerEnabledKey];
    CGFloat radius = enabled ? MIN(target.bounds.size.width,target.bounds.size.height)*0.5*WBAvatarPercentForKey(d,owner)/100.0 : 0;
    CHApplyConfigured(target,kAvatarCornerEnabledKey,enabled,radius,nil,kAvatarBorderEnabledKey,kAvatarBorderWidthKey,kAvatarBorderColorKey,nil,nil);
}

%hook MMHeadImageView
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    CHAvatar(self, CHChild(self,@selector(headImageView),YES));
}
%end

%hook FakeHeadImageView
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    CHAvatar(self,self);
}
%end

// SessionSelectController's search field is deliberately excluded.
static void CHApplySearchBarCorner(WCSearchBar *bar) {
    if (![NSThread isMainThread]) return;
    UIView *container = CHChild(bar,@selector(searchBoxContainer),NO);
    if (!container) return;
    BOOL allowed = YES;
    for (UIResponder *r = bar; r; r = r.nextResponder) {
        if ([r isKindOfClass:UIViewController.class]) {
            allowed = ![NSStringFromClass(r.class) containsString:@"SessionSelectController"];
            break;
        }
    }
    NSUserDefaults *d = CHDefaults();
    CHApplyConfigured(container,kSearchCornerEnabledKey,allowed && [d boolForKey:kSearchCornerEnabledKey],CHNumber(d,kSearchCornerRadiusKey,18),nil,kSearchBorderEnabledKey,kSearchBorderWidthKey,kSearchBorderColorKey,nil,nil);
}
%hook WCSearchBar
- (void)layoutSubviews { %orig; CHApplySearchBarCorner(self); }
- (void)arrangeBaseUIElements { %orig; CHApplySearchBarCorner(self); }
%end

%hook MenuButton
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    NSUserDefaults *d = CHDefaults();
    CHApplyConfigured(self,kSlideMenuCornerEnabledKey,[d boolForKey:kSlideMenuCornerEnabledKey],CHNumber(d,kSlideMenuCornerRadiusKey,8),@(kCALayerMinXMinYCorner | kCALayerMinXMaxYCorner),kSlideMenuBorderEnabledKey,kSlideMenuBorderWidthKey,kSlideMenuBorderColorKey,nil,nil);
}
%end

%hook MMAssetView
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    NSUserDefaults *d = CHDefaults();
    CHApplyConfigured(self,kAlbumCornerEnabledKey,[d boolForKey:kAlbumCornerEnabledKey],CHNumber(d,kAlbumCornerRadiusKey,20),nil,kAlbumBorderEnabledKey,kAlbumBorderWidthKey,kAlbumBorderColorKey,nil,nil);
}
%end

%hook WCImageView
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    NSUserDefaults *d = CHDefaults();
    CHApplyConfigured(self,kMomentsCornerEnabledKey,[d boolForKey:kMomentsCornerEnabledKey],CHNumber(d,kMomentsCornerRadiusKey,15),nil,kMomentsBorderEnabledKey,kMomentsBorderWidthKey,kMomentsBorderColorKey,nil,nil);
}
%end

%hook WCImageFullScreenViewContainer
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    NSUserDefaults *d = CHDefaults();
    CHApplyConfigured(CHChild(self,@selector(m_container),NO),@"MomentsFullScreenCorner",[d boolForKey:kMomentsCornerEnabledKey],CHNumber(d,kMomentsCornerRadiusKey,15),nil,nil,nil,nil,nil,nil);
}
%end

%hook WCSNSNodeVideoView
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    NSUserDefaults *d = CHDefaults();
    CHApplyConfigured(CHChild(self,@selector(thumbImageView),NO),kMomentsCornerEnabledKey,[d boolForKey:kMomentsCornerEnabledKey],CHNumber(d,kMomentsCornerRadiusKey,15),nil,kMomentsBorderEnabledKey,kMomentsBorderWidthKey,kMomentsBorderColorKey,nil,nil);
    CHApplyConfigured(CHChild(self,@selector(playerView),NO),kMomentsCornerEnabledKey,[d boolForKey:kMomentsCornerEnabledKey],CHNumber(d,kMomentsCornerRadiusKey,15),nil,kMomentsBorderEnabledKey,kMomentsBorderWidthKey,kMomentsBorderColorKey,nil,nil);
}
%end

%hook WCContentItemFinderView
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    NSUserDefaults *d = CHDefaults();
    CHApplyConfigured(CHChild(self,@selector(contentImageView),NO),kMomentsCornerEnabledKey,[d boolForKey:kMomentsCornerEnabledKey],CHNumber(d,kMomentsCornerRadiusKey,15),nil,kMomentsBorderEnabledKey,kMomentsBorderWidthKey,kMomentsBorderColorKey,nil,nil);
}
%end

%hook MMEmoticonView
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    NSUserDefaults *d = CHDefaults();
    CHApplyConfigured(self,kEmoticonCornerEnabledKey,[d boolForKey:kEmoticonCornerEnabledKey],CHNumber(d,kEmoticonCornerRadiusKey,18),nil,kEmoticonBorderEnabledKey,kEmoticonBorderWidthKey,kEmoticonBorderColorKey,nil,nil);
}
%end

%hook EmoticonViewWithPreview
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    NSUserDefaults *d = CHDefaults();
    CHApplyConfigured(CHChild(self,@selector(m_emoticonView),NO),kEmoticonCornerEnabledKey,[d boolForKey:kEmoticonCornerEnabledKey],CHNumber(d,kEmoticonCornerRadiusKey,18),nil,kEmoticonBorderEnabledKey,kEmoticonBorderWidthKey,kEmoticonBorderColorKey,nil,nil);
}
%end

%hook EmoticonCustomManageView
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    NSUserDefaults *d = CHDefaults();
    CHApplyConfigured(CHChild(self,@selector(contentContainerView),NO),kEmoticonCornerEnabledKey,[d boolForKey:kEmoticonCornerEnabledKey],CHNumber(d,kEmoticonCornerRadiusKey,18),nil,kEmoticonBorderEnabledKey,kEmoticonBorderWidthKey,kEmoticonBorderColorKey,nil,nil);
}
%end

%hook MMInputToolView
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    NSUserDefaults *d = CHDefaults();
    CHApplyConfigured(CHChild(self,@selector(toolView),YES),kInputToolCornerEnabledKey,[d boolForKey:kInputToolCornerEnabledKey],CHNumber(d,kInputToolCornerRadiusKey,25),@(kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner),kInputToolBorderEnabledKey,kInputToolBorderWidthKey,kInputToolBorderColorKey,@"top",@"InputToolTopBorder");
}
%end

%hook MMNewMsgContentNavBar
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    NSUserDefaults *d = CHDefaults();
    CHApplyConfigured(self,kChatNavBarCornerEnabledKey,[d boolForKey:kChatNavBarCornerEnabledKey],CHNumber(d,kChatNavBarCornerRadiusKey,30),@(kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner),kChatNavBarBorderEnabledKey,kChatNavBarBorderWidthKey,kChatNavBarBorderColorKey,@"bottom",@"ChatNavBarBottomBorder");
}
%end

%hook MMMsgContentNavBar
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    NSUserDefaults *d = CHDefaults();
    CHApplyConfigured(self,kChatNavBarCornerEnabledKey,[d boolForKey:kChatNavBarCornerEnabledKey],CHNumber(d,kChatNavBarCornerRadiusKey,30),@(kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner),kChatNavBarBorderEnabledKey,kChatNavBarBorderWidthKey,kChatNavBarBorderColorKey,@"bottom",@"ChatNavBarBottomBorder");
}
%end

static BOOL CHInChat(UIView *view) {
    for (UIResponder *r = view; r; r = r.nextResponder) {
        if ([r isKindOfClass:UIViewController.class]) return [r isKindOfClass:NSClassFromString(@"BaseMsgContentViewController")];
    }
    return NO;
}

%hook MMGrowTextView
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    NSUserDefaults *d = CHDefaults();
    CHApplyConfigured(self,kInputBoxCornerEnabledKey,[d boolForKey:kInputBoxCornerEnabledKey] && CHInChat(self),CHNumber(d,kInputBoxCornerRadiusKey,15),nil,kInputBoxBorderEnabledKey,kInputBoxBorderWidthKey,kInputBoxBorderColorKey,nil,nil);
}
%end

%hook MMTransparentButton
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    NSUserDefaults *d = CHDefaults();
    CHApplyConfigured(self,kInputBoxCornerEnabledKey,[d boolForKey:kInputBoxCornerEnabledKey] && CHInChat(self),CHNumber(d,kInputBoxCornerRadiusKey,15),nil,kInputBoxBorderEnabledKey,kInputBoxBorderWidthKey,kInputBoxBorderColorKey,nil,nil);
}
%end

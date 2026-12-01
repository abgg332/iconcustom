#import "../Controllers/WcMaxPerformanceTrace.h"
#import "WcMaxStartupRecovery.h"
#import "../Headers/WcMaxAppearanceOwnership.h"
#import "WcMaxCompat.h"
#import "../Controllers/WcMaxAsyncNotification.h"
#import <UIKit/UIKit.h>
#import "WcMaxScrollFix.h"
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>
#import "WcMaxStyleColorCache.h"
#import "../Headers/WcMaxListAppearance.h"
#import "../Controllers/WcMaxGroupCore.h"

static NSString * const kListCornerEnabledKey = @"kListCornerEnabled";
static NSString * const kListBorderEnabledKey = @"kListBorderEnabled";
static NSString * const kListBorderWidthKey = @"kListBorderWidth";
static NSString * const kListBorderColorLightKey = @"kListBorderColorLight";
static NSString * const kListBorderColorDarkKey = @"kListBorderColorDark";
static NSString * const kListCornerMarginKey = @"kListCornerMargin";
static NSString * const kListBackgroundColorLightKey = @"kListBackgroundColorLight";
static NSString * const kListBackgroundColorDarkKey = @"kListBackgroundColorDark";
// 首页会话间距由 WcMaxSideSlideGroupHook 的共用分区回调读取。
static NSString * const kInfoBackgroundColorLightKey = @"kInfoBackgroundColorLight";
static NSString * const kInfoBackgroundColorDarkKey = @"kInfoBackgroundColorDark";
static NSString * const kInfoBackgroundEnabledKey = @"kInfoBackgroundEnabled";
static NSString * const kInfoBorderEnabledKey = @"kInfoBorderEnabled";

// 固定参数模式：不再使用配置键或 NSUserDefaults 读取

// 边框位置枚举
typedef NS_ENUM(NSInteger, CellBorderPosition) {
    CellBorderPositionAll = 0,      // 全边框（单独行）
    CellBorderPositionTop = 1,      // 顶部边框（首行：上+左+右）
    CellBorderPositionMiddle = 2,   // 中间边框（中间行：左+右）
    CellBorderPositionBottom = 3    // 底部边框（末行：下+左+右）
};

// ========== 边框工具函数声明 ==========
static UIColor* getDynamicBorderColor(NSString *lightModeKey, NSString *darkModeKey);
static void setCellBorder(CALayer *layer, CellBorderPosition position, CGFloat cornerRadius, BOOL shouldNotShowBorder);
static CALayer* createSideBorderLayer(CGRect bounds, NSString *position, CGFloat width, UIColor *color);
static CAShapeLayer* createShapeBorderLayer(CGRect bounds, CGFloat borderWidth, UIColor *borderColor, CGFloat cornerRadius, NSString *position);

// ========== 边框工具函数实现 ==========

static NSUserDefaults *PPListDefaults(void);
static char kPPListOwnedBorder;
static BOOL PPListColorEqual(CGColorRef a, CGColorRef b) {
    return a == b || (a && b && CGColorEqualToColor(a,b));
}
static CGColorRef PPListStoredColor(id color) {
    return [color isKindOfClass:UIColor.class] ? [(UIColor *)color CGColor] : NULL;
}
static void PPListRestoreBorder(CALayer *layer) {
    NSDictionary *state = objc_getAssociatedObject(layer,&kPPListOwnedBorder);
    if (!state) return;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    for (CALayer *child in state[@"layers"]) if (child.superlayer == layer) [child removeFromSuperlayer];
    if (layer.borderWidth == [state[@"appliedWidth"] doubleValue]) layer.borderWidth = [state[@"originalWidth"] doubleValue];
    if (PPListColorEqual(layer.borderColor,PPListStoredColor(state[@"appliedColor"]))) layer.borderColor = PPListStoredColor(state[@"originalColor"]);
    objc_setAssociatedObject(layer,&kPPListOwnedBorder,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [CATransaction commit];
}
// 仅记录和管理本模块的边框；复用 cell 或关闭边框时恢复。
static void setCellBorder(CALayer *layer, CellBorderPosition position, CGFloat cornerRadius, BOOL shouldNotShowBorder) {
    NSUserDefaults *ds = PPListDefaults();
    CGRect bounds = layer.bounds;
    CGFloat side = MIN(bounds.size.width,bounds.size.height);
    CGFloat w = [ds objectForKey:kListBorderWidthKey] ? [ds floatForKey:kListBorderWidthKey] : 2.0;
    if (shouldNotShowBorder || ![ds boolForKey:kListBorderEnabledKey] || !isfinite(side) || side <= 0 || !isfinite(w) || w <= 0) {
        PPListRestoreBorder(layer); return;
    }
    CGFloat borderWidth = MIN(w,side/2);
    cornerRadius = isfinite(cornerRadius) ? MIN(MAX(0,cornerRadius),MAX(0,(side-borderWidth)/2)) : 0;
    UIColor *borderColor = getDynamicBorderColor(@"CellBorderColorLight", @"CellBorderColorDark");
    id delegate = layer.delegate;
    UITraitCollection *traits = [delegate isKindOfClass:UIView.class] ? ((UIView *)delegate).traitCollection : UITraitCollection.currentTraitCollection;
    UIColor *resolved = [borderColor resolvedColorWithTraitCollection:traits];
    NSDictionary *state = objc_getAssociatedObject(layer,&kPPListOwnedBorder);
    if (state && [state[@"position"] integerValue] == position && CGRectEqualToRect([state[@"bounds"] CGRectValue],bounds) &&
        [state[@"radius"] doubleValue] == cornerRadius && [state[@"width"] doubleValue] == borderWidth &&
        PPListColorEqual(PPListStoredColor(state[@"color"]),resolved.CGColor) &&
        layer.borderWidth == [state[@"appliedWidth"] doubleValue] && PPListColorEqual(layer.borderColor,PPListStoredColor(state[@"appliedColor"]))) {
        BOOL attached = YES;
        for (CALayer *child in state[@"layers"]) if (child.superlayer != layer) { attached = NO; break; }
        if (attached) return;
    }
    PPListRestoreBorder(layer);
    NSNumber *originalWidth = @(layer.borderWidth);
    id originalColor = layer.borderColor ? [UIColor colorWithCGColor:layer.borderColor] : NSNull.null;
    NSMutableArray *layers = [NSMutableArray arrayWithCapacity:2];
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    if (position == CellBorderPositionAll) {
        layer.borderWidth = borderWidth; layer.borderColor = resolved.CGColor;
    } else {
        layer.borderWidth = 0; layer.borderColor = UIColor.clearColor.CGColor;
        if (position == CellBorderPositionMiddle) {
            [layers addObject:createSideBorderLayer(bounds,@"left",borderWidth,resolved)];
            [layers addObject:createSideBorderLayer(bounds,@"right",borderWidth,resolved)];
        } else {
            [layers addObject:createShapeBorderLayer(bounds,borderWidth,resolved,cornerRadius,position == CellBorderPositionTop ? @"top" : @"bottom")];
        }
        for (CALayer *child in layers) [layer addSublayer:child];
    }
    id appliedColor = layer.borderColor ? [UIColor colorWithCGColor:layer.borderColor] : NSNull.null;
    objc_setAssociatedObject(layer,&kPPListOwnedBorder,@{@"originalWidth":originalWidth,@"originalColor":originalColor,
        @"appliedWidth":@(layer.borderWidth),@"appliedColor":appliedColor,@"layers":layers,@"position":@(position),
        @"bounds":[NSValue valueWithCGRect:bounds],@"radius":@(cornerRadius),@"width":@(borderWidth),@"color":resolved},OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [CATransaction commit];
}

// 创建简单边框图层的辅助函数（用于左右边框）
static CALayer* createSideBorderLayer(CGRect bounds, NSString *position, CGFloat width, UIColor *color) {
    CALayer *border = [CALayer layer];
    border.name = @"CustomBorder";
    border.backgroundColor = color.CGColor;
    
    if ([position isEqualToString:@"left"]) {
        border.frame = CGRectMake(0, 0, width, bounds.size.height);
    } else if ([position isEqualToString:@"right"]) {
        border.frame = CGRectMake(bounds.size.width - width, 0, width, bounds.size.height);
    }
    
    return border;
}

// 创建Shape边框图层的辅助函数（用于完美匹配圆角的边框）
static CAShapeLayer* createShapeBorderLayer(CGRect bounds, CGFloat borderWidth, UIColor *borderColor, CGFloat cornerRadius, NSString *position) {
    CAShapeLayer *shapeLayer = [CAShapeLayer layer];
    shapeLayer.name = @"CustomBorder";
    shapeLayer.fillColor = [UIColor clearColor].CGColor;
    shapeLayer.strokeColor = borderColor.CGColor;
    shapeLayer.lineWidth = borderWidth;
    
    // 创建UIBezierPath
    UIBezierPath *path = [UIBezierPath bezierPath];
    
    if ([position isEqualToString:@"top"]) {
        // 首行：上+左+右边框，带上圆角
        CGFloat halfBorder = borderWidth / 2.0;
        
        // 从左下角开始（不包含圆角）
        [path moveToPoint:CGPointMake(halfBorder, bounds.size.height)];
        
        // 左边线到左上角圆角起点
        [path addLineToPoint:CGPointMake(halfBorder, cornerRadius + halfBorder)];
        
        // 左上圆角
        [path addArcWithCenter:CGPointMake(cornerRadius + halfBorder, cornerRadius + halfBorder)
                        radius:cornerRadius
                    startAngle:M_PI
                      endAngle:3 * M_PI / 2
                     clockwise:YES];
        
        // 上边线
        [path addLineToPoint:CGPointMake(bounds.size.width - cornerRadius - halfBorder, halfBorder)];
        
        // 右上圆角
        [path addArcWithCenter:CGPointMake(bounds.size.width - cornerRadius - halfBorder, cornerRadius + halfBorder)
                        radius:cornerRadius
                    startAngle:3 * M_PI / 2
                      endAngle:0
                     clockwise:YES];
        
        // 右边线到右下角
        [path addLineToPoint:CGPointMake(bounds.size.width - halfBorder, bounds.size.height)];
        
    } else if ([position isEqualToString:@"bottom"]) {
        // 末行：下+左+右边框，带下圆角
        CGFloat halfBorder = borderWidth / 2.0;
        
        // 从左上角开始（不包含圆角）
        [path moveToPoint:CGPointMake(halfBorder, 0)];
        
        // 左边线到左下角圆角起点
        [path addLineToPoint:CGPointMake(halfBorder, bounds.size.height - cornerRadius - halfBorder)];
        
        // 左下圆角
        [path addArcWithCenter:CGPointMake(cornerRadius + halfBorder, bounds.size.height - cornerRadius - halfBorder)
                        radius:cornerRadius
                    startAngle:M_PI
                      endAngle:M_PI / 2
                     clockwise:NO];
        
        // 下边线
        [path addLineToPoint:CGPointMake(bounds.size.width - cornerRadius - halfBorder, bounds.size.height - halfBorder)];
        
        // 右下圆角
        [path addArcWithCenter:CGPointMake(bounds.size.width - cornerRadius - halfBorder, bounds.size.height - cornerRadius - halfBorder)
                        radius:cornerRadius
                    startAngle:M_PI / 2
                      endAngle:0
                     clockwise:NO];
        
        // 右边线到右上角
        [path addLineToPoint:CGPointMake(bounds.size.width - halfBorder, 0)];
    }
    
    shapeLayer.path = path.CGPath;
    shapeLayer.frame = bounds;
    
    return shapeLayer;
}

// 工具函数：获取动态背景色（读取配置：浅色/深色）
static UIColor* getDynamicBackgroundColor(NSUserDefaults *defaults, int type) {
    NSUserDefaults *ds = defaults ?: PPListDefaults();
    UIColor *defaultDark = [UIColor colorWithRed:(25.0/255.0) green:(25.0/255.0) blue:(25.0/255.0) alpha:1.0];
    UIColor *lightModeColor = WCStyleCachedColor(ds,type == 1 ? kInfoBackgroundColorLightKey : kListBackgroundColorLightKey) ?: UIColor.whiteColor;
    UIColor *darkModeColor = WCStyleCachedColor(ds,type == 1 ? kInfoBackgroundColorDarkKey : kListBackgroundColorDarkKey) ?: defaultDark;
    static UIColor *lastLight[2], *lastDark[2], *cached[2];
    NSUInteger slot = type == 1 ? 1 : 0;
    if (!cached[slot] || ![lastLight[slot] isEqual:lightModeColor] || ![lastDark[slot] isEqual:darkModeColor]) {
        lastLight[slot] = lightModeColor; lastDark[slot] = darkModeColor;
        cached[slot] = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
            return traits.userInterfaceStyle == UIUserInterfaceStyleDark ? darkModeColor : lightModeColor;
        }];
    }
    return cached[slot];
}

// 获取动态边框颜色
static UIColor* getDynamicBorderColor(__unused NSString *lightModeKey, __unused NSString *darkModeKey) {
    NSUserDefaults *ds = PPListDefaults();
    UIColor *lightModeColor = WCStyleCachedColor(ds,kListBorderColorLightKey) ?: UIColor.blackColor;
    UIColor *darkModeColor = WCStyleCachedColor(ds,kListBorderColorDarkKey) ?: UIColor.whiteColor;
    return [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull traitCollection) {
        return traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? darkModeColor : lightModeColor;
    }];
}

// 声明需要的类和属性
@interface MMTableViewCell : UITableViewCell
@property (retain, nonatomic) UIView *m_subContentView;
@end

@interface MMTableSectionHeaderView : UITableViewHeaderFooterView
@property (retain, nonatomic) UIImageView *backgroundImageView;
@end

@interface MFWebMMBtn : UIButton
@end

@interface MMUIButton : UIButton
@end

@interface NewMainFrameViewController : UIViewController
@end

@interface ContactsViewController : UIViewController
@end

@interface FindFriendEntryViewController : UIViewController
@end
@interface MoreViewController : UIViewController
@end

@interface MFBannerBtn : UIButton
@end

@interface MainFrameSectionFoldView : UIView
@end

// ========== v20（bate101）：分组模式下 cell 的宽不许被表格动画 ==========
// 真机录屏逐帧实测（886x1920 @60fps）：每次展开/收起，可见行的白卡左右
// 边缘都会从 x≈40/846 在 ~0.18s 内张回 21/864，也就是整行（背景 +
// contentView + 内容）横向“缩一下再弹回来”。
// 根因：行是复用的，进表格那一刻的宽是上一轮的旧宽（比目标窄），
// 下面 layout 里的 originalCellWidth >= cellWidth 门把它跳过了（不内收），
// 等表格把 frame 设成表宽后，第二次 layout 才把 bounds 改成内收宽——
// 而这次改动落在展开/收起的 0.2s 动画块里，被 UIView 当成 bounds 动画，
// 于是一整行横向滑一段。修法：分组首页的 cell 强制按屏宽算宽、不看门，
// 并且把 layer 上已经在跑的 bounds 动画摘掉（position 保留，行还能上下滑）。
// [清理] 已移除编译器确认无引用的旧工具实现：PPQQCellIsHomeCell。


// v26：左滑手势（原生 标为未读/置顶/删除 操作条）靠移动 contentView 实现。
// 我们为了圆角内收，会在 layout/setFrame 里把 contentView.frame 同步回来，
// 这一步在滑动过程中就会把 contentView 拽回原位——表现就是“按钮滑出来了、
// 会话内容一动不动”，用户感知成“左滑没反应”。所以：contentView 一旦被
// 位移（或 cell 里出现了原生操作条容器）就完全跳过内收同步。
// v27（bate108）：真机录屏逐帧（886x1920 @120fps，f136~f160）看到的是
// 内容一格都不动、操作条却在「四个按钮 ⇄ 通栏红条 清空记录同时不显示聊天」
// 之间来回跳，松手也不删。说明手势每一步都被我们拽回原点，进度越攒越大。
// 除了几何判定，再加一个「操作条打开中」的全局标记（PPQQSwipeHook.xm 里
// 用 delegate 的 willBeginEditing/didEndEditing 置位，带 2s 自动过期），
// 并把判定放宽到：editing / contentView 位移或变换 / 右缘贴边的宽容器。
BOOL gPPQQSwipeSession = NO;     // PPQQSwipeHook.xm 置位/清零

// [清理] 已移除编译器确认无引用的旧工具实现：PPQQCellIsSwiping。


// v28（bate109）：热路径默认值缓存。
// `[[NSUserDefaults alloc] initWithSuiteName:]` 每次都要建一份字典副本，
// 而 -setFrame: / -layoutSubviews 是滚动时最热的两个 hook（一个 cell 一次
// layout 里面这里读十几次）——bate108 多出来的几何写让 layout 次数变多，
// 这些 alloc 就被放大成“滑动特别卡”。这里统一成：单例 NSUserDefaults +
// 0.5s 缓存，滚动路径上基本不再分配对象。
static NSUserDefaults *PPListDefaults(void) {
    static NSUserDefaults *sDS = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ sDS = [[NSUserDefaults alloc] initWithSuiteName:@"com.wechat.enhance"]; });
    return sDS;
}

// One snapshot for enable/radius/margin; invalidate together on settings writes.
static BOOL sPPListConfigValid=NO, sPPListEnabled=NO;
static CGFloat sPPListRadius=18, sPPListMargin=9;
static void PPListReadConfiguration(void) {
    if(sPPListConfigValid)return;
    NSUserDefaults *d=PPListDefaults();
    sPPListEnabled=[d boolForKey:kListCornerEnabledKey];
    sPPListRadius=WcMaxConfiguredListRadius(d);
    CGFloat margin=[d objectForKey:kListCornerMarginKey]?[d doubleForKey:kListCornerMarginKey]:9;
    sPPListMargin=isfinite(margin)?MAX(0,margin):9;
    sPPListConfigValid=YES;
}
static BOOL PPListCornerEnabled(void) { PPListReadConfiguration();return sPPListEnabled; }
static CGFloat PPListCornerMargin(void) { PPListReadConfiguration();return sPPListMargin; }
static CGFloat PPListCornerRadius(void) { PPListReadConfiguration();return sPPListRadius; }

// v34（bate115）：微信首页的 cell 是 MMBaseMultiMenuTableViewCell 的子类，
// 自带左滑菜单。`isMenuHidden` 为 NO 就是“操作条正开着/正在滑”，
// 这时一格几何都不能碰（碰了就把 contentView 拽回原点，左滑失效）。
@interface NSObject (PPQQMenuState)
- (BOOL)isMenuHidden;
@end

static BOOL PPQQHomeMenuHidden(UITableViewCell *cell) {
    if (!cell) return YES;
    if ([cell respondsToSelector:@selector(isMenuHidden)]) {
        @try { return [cell isMenuHidden]; } @catch (__unused NSException *e) { return NO; }
    }
    return YES;
}

// 把分组首页的 cell 宽钉成“屏宽 − 左右内收”，并保证这一步不带任何动画。
// v27：只改宽、保留 origin 的小工具。左滑之所以能滑，是因为微信移动
// *contentView 的 origin*；只要我们不把它归零，滑动就不会被拽回去。
// Track public properties independently so a later native/theme write is not lost.
static char kPPListOwnedValues;
static BOOL PPListEqual(id a, id b) { return a == b || [a isEqual:b]; }
static id PPListReadValue(id object, NSString *key) {
    if ([object isKindOfClass:UIView.class]) {
        UIView *v = object;
        if ([key isEqualToString:@"backgroundColor"]) return v.backgroundColor;
        if ([key isEqualToString:@"hidden"]) return @(v.hidden);
    } else if ([object isKindOfClass:CALayer.class]) {
        CALayer *l = object;
        if ([key isEqualToString:@"mask"]) return l.mask;
        if ([key isEqualToString:@"cornerRadius"]) return @(l.cornerRadius);
        if ([key isEqualToString:@"maskedCorners"]) return @(l.maskedCorners);
        if ([key isEqualToString:@"masksToBounds"]) return @(l.masksToBounds);
    }
    return nil;
}
static void PPListWriteValue(id object, NSString *key, id value) {
    if ([object isKindOfClass:UIView.class]) {
        UIView *v = object;
        if ([key isEqualToString:@"backgroundColor"]) v.backgroundColor = value;
        else if ([key isEqualToString:@"hidden"]) v.hidden = [value boolValue];
    } else if ([object isKindOfClass:CALayer.class]) {
        CALayer *l = object;
        if ([key isEqualToString:@"mask"]) l.mask = [value isKindOfClass:CALayer.class] ? value : nil;
        else if ([key isEqualToString:@"cornerRadius"]) l.cornerRadius = [value doubleValue];
        else if ([key isEqualToString:@"maskedCorners"]) l.maskedCorners = (CACornerMask)[value unsignedIntegerValue];
        else if ([key isEqualToString:@"masksToBounds"]) l.masksToBounds = [value boolValue];
    }
}
static void PPListSetValue(id object, NSString *key, id value) {
    if (!object) return;
    id current = PPListReadValue(object,key) ?: NSNull.null;
    id desired = value ?: NSNull.null;
    NSMutableDictionary *states = objc_getAssociatedObject(object,&kPPListOwnedValues);
    NSArray *state = states[key];
    if (PPListEqual(current,desired)) return;
    if (!states) {
        states = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(object,&kPPListOwnedValues,states,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    id original = state && PPListEqual(current,state[1]) ? state[0] : current;
    PPListWriteValue(object,key,value);
    states[key] = @[original,PPListReadValue(object,key) ?: NSNull.null];
}
static void PPListRestoreValues(id object) {
    if (!object) return;
    NSDictionary *states = objc_getAssociatedObject(object,&kPPListOwnedValues);
    if (!states) return;
    objc_setAssociatedObject(object,&kPPListOwnedValues,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    for (NSString *key in states) {
        NSArray *state = states[key];
        if (PPListEqual(PPListReadValue(object,key) ?: NSNull.null,state[1]))
            PPListWriteValue(object,key,state[0] == NSNull.null ? nil : state[0]);
    }
}
static void PPListRestoreCell(UITableViewCell *cell) {
    PPListRestoreBorder(cell.layer);
    PPListRestoreValues(cell);PPListRestoreValues(cell.layer);
    PPListRestoreValues(cell.contentView);
    PPListRestoreValues(cell.backgroundView);PPListRestoreValues(cell.backgroundView.layer);
}

// Keep responder walks bounded even if a foreign responder implementation cycles.
static UIViewController *PPListOwner(UIResponder *start) {
    for (NSUInteger i = 0; start && i < 64; i++) {
        if ([start isKindOfClass:UIViewController.class]) return (UIViewController *)start;
        UIResponder *next = start.nextResponder;
        if (next == start) break;
        start = next;
    }
    return nil;
}
static BOOL PPListDiscoverOwner(NSString *name) {
    return [name containsString:@"FindFriendEntryViewController"];
}
static BOOL PPListSpecialDestination(NSString *name) {
    // Feed, camera, game and mini-program canvases must own their geometry.
    return [name containsString:@"WCTimeLine"] || [name containsString:@"Finder"] ||
           [name containsString:@"Scan"] || [name containsString:@"Game"] ||
           [name containsString:@"AppBrand"] || [name containsString:@"MiniProgram"] ||
           [name containsString:@"MiniApp"] || [name containsString:@"WASdk"];
}
static UITableView *PPListContainingTable(UIView *view) {
    for (NSUInteger i = 0; view && i < 64; i++, view = view.superview)
        if ([view isKindOfClass:UITableView.class]) return (UITableView *)view;
    return nil;
}
// Only the host app's actual controllers/cells qualify; do not infer ownership
// from a generic UIViewController name (other tweaks also use MMTableViewCell).
static BOOL PPListHostClass(Class cls) {
    if (!cls) return NO;
    // KVO 动态子类没有独立镜像；只解开系统 KVO 包装，不借父类接管第三方独立页面。
    while ([NSStringFromClass(cls) hasPrefix:@"NSKVONotifying_"] && class_getSuperclass(cls)) cls=class_getSuperclass(cls);
    static NSString *executable;
    static NSCache<NSValue *, NSNumber *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        executable = NSBundle.mainBundle.executablePath.stringByResolvingSymlinksInPath;
        cache = [NSCache new]; cache.countLimit = 512;
    });
    NSValue *key = [NSValue valueWithPointer:(__bridge const void *)cls];
    NSNumber *cached = [cache objectForKey:key];
    if (cached) return cached.boolValue;
    const char *image = class_getImageName(cls);
    if (!image) return NO;
    NSString *path = [[NSString stringWithUTF8String:image] stringByResolvingSymlinksInPath];
    BOOL owned = WcMaxImageIsHostExecutable(path.UTF8String, executable.UTF8String);
    if (!owned && [path hasPrefix:[NSBundle.mainBundle.bundlePath stringByAppendingString:@"/Frameworks/"]]) {
        // 微信拆分到框架的版本：只信任已知原生根页的同一镜像，不信任整个 Frameworks 目录。
        for (NSString *name in @[@"NewMainFrameViewController",@"ContactsViewController",@"FindFriendEntryViewController",@"MoreViewController",@"NewSettingViewController"]) {
            Class anchor=NSClassFromString(name);const char *anchorImage=anchor?class_getImageName(anchor):NULL;
            if (anchorImage && [path isEqual:[[NSString stringWithUTF8String:anchorImage] stringByResolvingSymlinksInPath]]) { owned=YES;break; }
        }
    }
    [cache setObject:@(owned) forKey:key];
    return owned;
}
static BOOL PPListHostOwner(UIViewController *vc) {
    if (!vc || !PPListHostClass(object_getClass(vc))) return NO;
    NSString *name = NSStringFromClass(object_getClass(vc));
    static NSArray<NSString *> *foreign;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ foreign = @[@"MiYou", @"XMMM", @"WcMax", @"GuoZi", @"HBWechat", @"xmzs"]; });
    for (NSString *word in foreign) if ([name containsString:word]) return NO;
    return YES;
}
/**
 * 原生列表可能由 UIKit 子控制器托管；沿父控制器找到真实微信页面。
 * 明确的第三方/本插件独立页是边界，不借父导航控制器扩大装饰范围。
 */
static UIViewController *PPListNativePageOwner(UIResponder *start) {
    UIViewController *owner = PPListOwner(start);
    for (NSUInteger depth = 0; owner && depth < 16; depth++) {
        Class cls = object_getClass(owner);
        if (PPListHostOwner(owner)) {
            // 微信表格可由通用子控制器托管；优先识别原生根页祖先，避免提前归到包装页。
            UIViewController *ancestor = owner.parentViewController;
            for (NSUInteger i=0; ancestor && i<12; i++,ancestor=ancestor.parentViewController) {
                if (!PPListHostOwner(ancestor) && WcMaxIsForeignAppearanceClass(object_getClass(ancestor))) break;
                for (NSString *name in @[@"NewMainFrameViewController",@"ContactsViewController",@"FindFriendEntryViewController",@"MoreViewController",@"NewSettingViewController"]) {
                    Class cls=NSClassFromString(name);
                    if(cls && [ancestor isKindOfClass:cls])return ancestor;
                }
            }
            return owner;
        }
        if (WcMaxIsForeignAppearanceClass(cls)) return nil;
        NSString *name = NSStringFromClass(cls);
        if ([name hasPrefix:@"WcMax"]) return nil;
        UIViewController *parent = owner.parentViewController;
        if (parent == owner) break;
        owner = parent;
    }
    return nil;
}

static BOOL PPListIsChatContent(NSString *name) {
    return [name containsString:@"BaseMsgContentViewController"] || [name containsString:@"ChatContentViewController"];
}
static char kPPListCellLayoutRunning, kPPListVisualStyled;
// Stage377: the five native root lists have known controller identities. Do not
// depend exclusively on the image path of a dynamically registered cell class.
// In particular NewMainFrameCell need not inherit MMTableViewCell on every build.
static NSInteger PPListRootKind(UIViewController *vc) {
    if (!vc) return 0;
    static NSArray *names; static dispatch_once_t once;
    dispatch_once(&once, ^{ names = @[@"NewMainFrameViewController",@"ContactsViewController",@"FindFriendEntryViewController",@"MoreViewController",@"NewSettingViewController"]; });
    NSUInteger index = NSNotFound;
    for (NSUInteger i = 0; i < names.count; i++) {
        Class nativeClass = NSClassFromString(names[i]);
        if (nativeClass && [vc isKindOfClass:nativeClass]) { index = i; break; }
    }
    if (index == NSNotFound) return 0;
    if (index == 0 && [PPListDefaults() boolForKey:@"kPPGEnabled"]) {
        NSInteger mode = PPHomeGroupEffectiveMode();
        if (mode == 3 || mode == 4) return 0; // Preserve independent card modes.
    }
    return (NSInteger)index+1;
}
static NSInteger PPListRootTableKind(UITableView *table) {
    if (!table) return 0;
    UIViewController *owner = PPListNativePageOwner(table);
    NSInteger kind = PPListRootKind(owner);
    if (kind && owner.isViewLoaded && (table == owner.view || [table isDescendantOfView:owner.view])) return kind;
    // Some MMTableView responder chains end at a generic wrapper. A native
    // controller delegate can establish ownership, but never override a named
    // foreign/specialized controller.
    if (owner && object_getClass(owner) != UIViewController.class) return 0;
    id delegate = table.delegate;
    if (![delegate isKindOfClass:UIViewController.class]) return 0;
    UIViewController *vc = delegate;
    kind = PPListRootKind(vc);
    return kind && vc.isViewLoaded && (table == vc.view || [table isDescendantOfView:vc.view]) ? kind : 0;
}
/** 外观归属沿包装视图传播，原生列表须以控制器、表格类和数据源共同核验。 */
static BOOL PPListVerifiedNativeTable(UITableView *table) {
    if (!table || !PPListHostOwner(PPListNativePageOwner(table))) return NO;
    Class cls=object_getClass(table);
    if (WcMaxIsForeignAppearanceClass(cls) && !PPListHostClass(cls)) return NO;
    id delegate = table.delegate;
    id dataSource = table.dataSource;
    for (id source in @[delegate ?: NSNull.null,dataSource ?: NSNull.null]) {
        if (source==NSNull.null) continue;
        Class owner=object_getClass(source);
        if (WcMaxIsForeignAppearanceClass(owner) && !PPListHostClass(owner)) return NO;
    }
    return YES;
}
static BOOL PPListVerifiedNativeCellView(UIView *view,UITableView *table) {
    Class cls=object_getClass(view);
    return PPListVerifiedNativeTable(table) && (!WcMaxIsForeignAppearanceClass(cls) || PPListHostClass(cls));
}
static char kPPListDeferredRefresh;
static void PPListScheduleTableRefresh(UITableView *table);

static NSInteger PPListTableKind(UITableView *table) {
    if(!table || (WcMaxIsForeignAppearanceView(table) && !PPListVerifiedNativeTable(table)))return 0;
    NSInteger root=PPListRootTableKind(table);
    if(root)return root;
    UIViewController *owner=PPListNativePageOwner(table);
    NSString *name=NSStringFromClass(owner.class);
    // An independent card home, message canvas or embedded third-party page
    // must not become an ordinary list merely because it contains a table.
    if(!PPListHostOwner(owner) || [name isEqualToString:@"NewMainFrameViewController"] ||
       PPListIsChatContent(name))return 0;
    // [覆盖] 原生页面中的 UIKit 表格子类、搜索/二级普通列表也统一处理。
    // 非列表画布不进入此入口；独立第三方视图已在归属检查中排除。
    return 6;
}
static BOOL PPListRootCellAllowed(UITableViewCell *cell, NSInteger kind, __unused BOOL grouped) {
    if (!cell || !kind || (WcMaxIsForeignAppearanceView(cell) && !PPListVerifiedNativeCellView(cell,PPListContainingTable(cell.superview)))) return NO;
    NSString *name = NSStringFromClass(object_getClass(cell));
    // Never decorate plugin cards (including plain UIKit cells used as a host).
    static NSArray *foreign;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ foreign = @[@"WcMax",@"PPCard",@"PPQQ",@"PPWeb",@"MiYou",@"XMMM",@"GuoZi",@"HBWechat",@"ThemeBox",@"xmzs"]; });
    NSString *reuse = cell.reuseIdentifier ?: @"";
    for (NSString *word in foreign) {
        // Our standard rows embedded in a native details section are ordinary
        // list rows, whereas independent home/preview cards keep their shape.
        if(kind==6 && [word isEqualToString:@"WcMax"])continue;
        if ([name containsString:word] || [reuse containsString:word]) return NO;
    }
    // Personal profile header has its own shape/background editor.
    if (kind == 4 && ([name containsString:@"Profile"] || [name containsString:@"UserInfo"] || [name containsString:@"TextState"])) return NO;
    // [覆盖] 上层已验证是微信原生列表；UIKit 自带 Cell 子类同样应用参数。
    return [cell isKindOfClass:UITableViewCell.class];
}
@interface PPListRootRowStyle : NSObject
@property(nonatomic,weak) UITableView *table;
@property(nonatomic,strong) CAShapeLayer *clip;
@property(nonatomic,strong) CALayer *nativeMask; // [恢复] 原遮罩只保存，不修改其路径或尺寸。
@property(nonatomic,copy) NSArray<CALayer *> *borders;
@property(nonatomic,copy) NSArray *signature;
@property(nonatomic,strong) NSHashTable<UIView *> *backings;
@end
@implementation PPListRootRowStyle
@end
static char kPPListRootRow, kPPListRootTableRows, kPPListRootTableRunning, kPPListRootSwipeCell, kPPListRootPlainTableBackground;
static char kPPListQQCornerBatch;
extern "C" void WcMaxSetQQCornerBatchActive(UITableView *table, BOOL active) {
    if (!table || !NSThread.isMainThread) return;
    objc_setAssociatedObject(table,&kPPListQQCornerBatch,active ? @YES : nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static BOOL PPListQQCornerBatchActive(UITableView *table) {
    return table && [objc_getAssociatedObject(table,&kPPListQQCornerBatch) boolValue];
}
static void PPListStopCornerAnimations(CALayer *layer) {
    // Remove only competing corner interpolation, preserving native navigation,
    // row insertion, swipe, opacity, bounds and position animations.
    [layer removeAnimationForKey:@"cornerRadius"];
    [layer removeAnimationForKey:@"maskedCorners"];
}
static void PPListRootRestoreRow(UITableViewCell *cell) {
    PPListRootRowStyle *state = objc_getAssociatedObject(cell,&kPPListRootRow);
    if (!state) return;
    objc_setAssociatedObject(cell,&kPPListRootRow,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    @try {
        if (cell.layer.mask == state.clip) cell.layer.mask = state.nativeMask; // 仅恢复仍由我们持有的遮罩。
        for (CALayer *border in state.borders) if (border.superlayer == cell.layer) [border removeFromSuperlayer];
        for(UIView *backing in state.backings.allObjects)PPListRestoreValues(backing.layer);
        PPListRestoreCell(cell);
    } @finally { [CATransaction commit]; }
}
static BOOL PPListRootQQ(NSInteger kind) {
    return kind == 1 && [PPListDefaults() boolForKey:@"kPPGEnabled"] && PPHomeGroupEffectiveMode() == 2;
}
static UIBezierPath *PPListSectionPath(CGRect rect,CGFloat radius,BOOL first,BOOL last) {
    // Explicit quarter circles: UIKit roundedRect may constrain two-corner rows
    // to half their height, producing different radii in the same section.
    CGFloat x=CGRectGetMinX(rect),y=CGRectGetMinY(rect),right=CGRectGetMaxX(rect),bottom=CGRectGetMaxY(rect);
    CGFloat top=first?radius:0,lower=last?radius:0;
    UIBezierPath *path=[UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(x+top,y)];
    [path addLineToPoint:CGPointMake(right-top,y)];
    if(top>0)[path addArcWithCenter:CGPointMake(right-top,y+top) radius:top startAngle:-M_PI_2 endAngle:0 clockwise:YES];
    [path addLineToPoint:CGPointMake(right,bottom-lower)];
    if(lower>0)[path addArcWithCenter:CGPointMake(right-lower,bottom-lower) radius:lower startAngle:0 endAngle:M_PI_2 clockwise:YES];
    [path addLineToPoint:CGPointMake(x+lower,bottom)];
    if(lower>0)[path addArcWithCenter:CGPointMake(x+lower,bottom-lower) radius:lower startAngle:M_PI_2 endAngle:M_PI clockwise:YES];
    [path addLineToPoint:CGPointMake(x,y+top)];
    if(top>0)[path addArcWithCenter:CGPointMake(x+top,y+top) radius:top startAngle:M_PI endAngle:3*M_PI_2 clockwise:YES];
    [path closePath];return path;
}
static void PPListRootApplyRowInternal(UITableViewCell *cell, UITableView *table, NSInteger kind, BOOL grouped, BOOL provisional, BOOL first, BOOL last) {
    PPListRootRowStyle *state = objc_getAssociatedObject(cell,&kPPListRootRow);
    if (state && state.table != table) { PPListRootRestoreRow(cell); state = nil; }
    BOOL header = NO;
    if (!gPPQQSwipeSession && objc_getAssociatedObject(cell,&kPPListRootSwipeCell))
        objc_setAssociatedObject(cell,&kPPListRootSwipeCell,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    BOOL keepDuringBatch = grouped && state && state.table == table &&
        cell.layer.mask == state.clip && PPListQQCornerBatchActive(table) &&
        PPListContainingTable(cell.superview) == table;
    BOOL realSwipe = !header && (cell.isEditing || (kind == 1 && gPPQQSwipeSession &&
        (objc_getAssociatedObject(cell,&kPPListRootSwipeCell) || !PPQQHomeMenuHidden(cell))));
    BOOL transientGeometry = !header && ((kind == 1 && fabs(cell.contentView.frame.origin.x) > 0.5) ||
        !CGAffineTransformIsIdentity(cell.contentView.transform));
    if (!PPListCornerEnabled() || !PPListRootCellAllowed(cell,kind,grouped) || realSwipe ||
        (table.isEditing && !header)) {
        PPListRootRestoreRow(cell); return;
    }
    if (transientGeometry && state) {
        // A transition may temporarily transform a cell; do not expose its
        // native square background while UIKit is animating the row.
        return; // Keep the existing clipping throughout the native transition.
    }
    if (!provisional) {
        NSIndexPath *ip = [table indexPathForCell:cell];
        if (!ip || ip.section < 0 || ip.section >= table.numberOfSections || ip.row < 0) {
            return; // Not yet attached/indexed: do not flash the native square row.
        }
        NSInteger rows = [table numberOfRowsInSection:ip.section];
        if (ip.row >= rows) { if (!keepDuringBatch) PPListRootRestoreRow(cell); return; }
        first = ip.row == 0; last = ip.row == rows-1;
        if (grouped && ip.section >= 1) {
            first = ip.section == 1 && ip.row == 0;
            NSInteger end = table.numberOfSections-1;
            while (end > 1 && [table numberOfRowsInSection:end] == 0) end--;
            last = ip.section == end && ip.row == rows-1;
        }
    }
    CGRect bounds = cell.bounds;
    CGFloat width = CGRectGetWidth(table.bounds), margin = MIN(PPListCornerMargin(),MAX(0,(width-1)/2));
    CGRect actual;
    if (provisional && PPListContainingTable(cell.superview) != table) {
        // Newly dequeued rows have no indexPath/superview yet. Only use a
        // plausible native full or already-inset width; never change the frame.
        CGFloat w = CGRectGetWidth(bounds);
        if (!isfinite(w) || w <= 1 || w > width+2 || w < width-2*margin-2) return;
        actual = CGRectMake(CGRectGetMidX(table.bounds)-w/2,0,w,CGRectGetHeight(bounds));
    } else actual = [cell convertRect:bounds toView:table];
    if (!isfinite(width) || width <= 1 || !isfinite(CGRectGetMinX(actual)) || !isfinite(CGRectGetWidth(actual)) ||
        !isfinite(CGRectGetHeight(bounds)) || CGRectGetWidth(actual) <= 1 || CGRectGetHeight(bounds) <= 0) { if (!keepDuringBatch && !provisional) PPListRootRestoreRow(cell); return; }
    // Intersect with the same table-relative horizontal edges as the grouped header.
    // Existing native insets are never doubled. The mask changes paint only,
    // not the native frame, touch area, vertical animation, or scroll position.
    CGFloat left = MAX(0,CGRectGetMinX(table.bounds)+margin-CGRectGetMinX(actual));
    CGFloat right = MAX(0,CGRectGetMaxX(actual)-(CGRectGetMaxX(table.bounds)-margin));
    CGFloat w = CGRectGetWidth(bounds)-left-right, h = CGRectGetHeight(bounds);
    if (!isfinite(w) || w <= 1 || !isfinite(h)) { if (!keepDuringBatch && !provisional) PPListRootRestoreRow(cell); return; }
    CGRect rect = CGRectMake(left,0,w,h);
    CGRect borderRect = CGRectOffset(rect,bounds.origin.x,bounds.origin.y);
    CGFloat radius = WcMaxListEffectiveRadius(PPListCornerRadius(),w,h,first,last);
    UIRectCorner corners = (UIRectCorner)((first ? UIRectCornerTopLeft|UIRectCornerTopRight : 0) |
        (last ? UIRectCornerBottomLeft|UIRectCornerBottomRight : 0));
    UIColor *color = [getDynamicBorderColor(nil,nil) resolvedColorWithTraitCollection:cell.traitCollection];
    CGFloat bw = [PPListDefaults() objectForKey:kListBorderWidthKey] ? [PPListDefaults() floatForKey:kListBorderWidthKey] : 2;
    bw = [PPListDefaults() boolForKey:kListBorderEnabledKey] && isfinite(bw) ? MIN(MAX(0,bw),MIN(w,h)/2) : 0;
    NSArray *signature = @[[NSValue valueWithCGRect:bounds],[NSValue valueWithCGRect:rect],@(radius),@(corners),@(bw),color];
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    @try {
        if (!state) {
            if (!header) PPListRestoreCell(cell);
            if (!CGRectEqualToRect(cell.bounds,bounds)) return;
            objc_setAssociatedObject(cell,&kPPListVisualStyled,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            state = [PPListRootRowStyle new]; state.table = table;
            state.nativeMask = cell.layer.mask;
            state.clip = [CAShapeLayer layer]; state.clip.fillColor = UIColor.blackColor.CGColor;
            objc_setAssociatedObject(cell,&kPPListRootRow,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        // [修复] 已有 UIKit/主题遮罩不再使整行圆角被跳过；保存后来写入的遮罩，
        // 启用时由统一参数绘制，关闭/复用时按所有权恢复，不改原生 frame/触摸范围。
        if (cell.layer.mask != state.clip) state.nativeMask = cell.layer.mask;
        if (!header) {
            if(kind<=5 || (!cell.backgroundColor && !cell.backgroundView))PPListSetValue(cell,@"backgroundColor",getDynamicBackgroundColor(nil,0));
            PPListStopCornerAnimations(cell.layer);
            PPListSetValue(cell.layer,@"cornerRadius",@0);
        }
        if(!state.backings)state.backings=[NSHashTable weakObjectsHashTable];
        NSMutableArray<UIView *> *backings=[NSMutableArray array];
        if(cell.backgroundView)[backings addObject:cell.backgroundView];
        if(cell.selectedBackgroundView)[backings addObject:cell.selectedBackgroundView];
        if(cell.contentView)[backings addObject:cell.contentView];
        // UIKit background/selection wrappers may carry their own smaller
        // corner radius. Never walk labels, avatars, buttons or plugin content.
        for(UIView *v in cell.subviews){
            NSString *name=NSStringFromClass(v.class);
            if(([name containsString:@"Background"] || [name containsString:@"Selected"]) &&
               CGRectGetWidth(v.bounds)>=CGRectGetWidth(bounds)*.6)[backings addObject:v];
        }
        for(UIView *v in backings){
            if(WcMaxIsForeignAppearanceView(v) && !PPListVerifiedNativeCellView(v,table))continue;
            PPListStopCornerAnimations(v.layer);
            PPListSetValue(v.layer,@"cornerRadius",@0);
            PPListSetValue(v.layer,@"mask",nil); // 背景子层不能再用旧半径二次裁切。
            [state.backings addObject:v];
        }
        BOOL rebuild = ![state.signature isEqual:signature];
        for (CALayer *border in state.borders) if (border.superlayer != cell.layer) { rebuild = YES; break; }
        if (rebuild) {
            state.clip.frame = bounds;
            UIBezierPath *path = PPListSectionPath(rect,radius,first,last);
            state.clip.path = path.CGPath;
            for (CALayer *border in state.borders) if (border.superlayer == cell.layer) [border removeFromSuperlayer];
            NSMutableArray *borders = [NSMutableArray array];
            if (bw > 0) {
                CGRect local = CGRectMake(0,0,w,h);
                CGFloat r = WcMaxListEffectiveRadius(MAX(0,radius-bw/2),w-bw,h-bw,first,last);
                if (first && last) {
                    CAShapeLayer *border = [CAShapeLayer layer]; border.frame = borderRect;
                    CGRect inset = CGRectInset(local,bw/2,bw/2);
                    border.path = [UIBezierPath bezierPathWithRoundedRect:inset cornerRadius:r].CGPath;
                    border.fillColor = UIColor.clearColor.CGColor; border.strokeColor = color.CGColor; border.lineWidth = bw;
                    [borders addObject:border];
                } else if (first || last) {
                    CAShapeLayer *border = createShapeBorderLayer(local,bw,color,r,first ? @"top" : @"bottom");
                    border.frame = borderRect; [borders addObject:border];
                } else {
                    for (NSString *side in @[@"left",@"right"]) {
                        CALayer *border = createSideBorderLayer(local,side,bw,color);
                        border.frame = CGRectOffset(border.frame,left+bounds.origin.x,bounds.origin.y); [borders addObject:border];
                    }
                }
            }
            for (CALayer *border in borders) [cell.layer addSublayer:border];
            state.borders = borders; state.signature = signature;
        }
        if (cell.layer.mask != state.clip) cell.layer.mask = state.clip;
    } @finally { [CATransaction commit]; }
}
static void PPListRootApplyRow(UITableViewCell *cell, UITableView *table, NSInteger kind, BOOL grouped) {
    PPListRootApplyRowInternal(cell,table,kind,grouped,NO,NO,NO);
}
extern "C" void WcMaxPrepareQQCornerRow(UITableViewCell *cell, UITableView *table, BOOL first, BOOL last) {
    if (!cell || !table || !NSThread.isMainThread || !PPListQQCornerBatchActive(table) ||
        !PPListCornerEnabled() || !PPListRootQQ(1) || PPListRootTableKind(table) != 1) return;
    @try { PPListRootApplyRowInternal(cell,table,1,YES,YES,first,last); }
    @catch (__unused NSException *e) {}
}

static void PPListRootUpdateTableBackground(UITableView *table, BOOL styled) {
    UIView *old = objc_getAssociatedObject(table,&kPPListRootPlainTableBackground);
    UIView *bg = table.backgroundView;
    BOOL plain = styled && bg && object_getClass(bg) == UIView.class && !bg.subviews.count &&
        !bg.layer.contents && !bg.layer.sublayers.count;
    if (old && (old != bg || !plain)) {
        PPListRestoreValues(old);
        objc_setAssociatedObject(table,&kPPListRootPlainTableBackground,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // 主题盒子负责页面背景时只恢复本模块的底色写入，不能再铺系统灰色。
    if(WcMaxThemeBoxPresent()) {
        PPListRestoreValues(table);
        if(old)PPListRestoreValues(old);
        objc_setAssociatedObject(table,&kPPListRootPlainTableBackground,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    // 有图片/材质背景时保持透明；纯色列表用分组底色显出圆角缺口。
    if (styled) PPListSetValue(table,@"backgroundColor",(bg && !plain) ? UIColor.clearColor : UIColor.systemGroupedBackgroundColor);
    else PPListRestoreValues(table);
    if (plain) {
        PPListSetValue(bg,@"backgroundColor",UIColor.clearColor);
        if (old != bg) objc_setAssociatedObject(table,&kPPListRootPlainTableBackground,bg,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void PPListRootApplyTable(UITableView *table, NSInteger kind) {
    NSHashTable *tracked = objc_getAssociatedObject(table,&kPPListRootTableRows);
    BOOL active = kind && PPListCornerEnabled();
    if ((!active && !tracked) || objc_getAssociatedObject(table,&kPPListRootTableRunning)) return;
    objc_setAssociatedObject(table,&kPPListRootTableRunning,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    uint64_t interval = WcMaxPerformanceBegin(WcMaxPerformanceNativeList); // [采样] 默认关闭。
    @try {
        if (tracked) for (UITableViewCell *cell in tracked.allObjects) {
            PPListRootRowStyle *state = objc_getAssociatedObject(cell,&kPPListRootRow);
            if (state.table != table) { [tracked removeObject:cell]; continue; }
            BOOL attached = PPListContainingTable(cell.superview) == table;
            if (!active || !attached) {
                PPListRootRestoreRow(cell); [tracked removeObject:cell];
            }
        }
        if (!active) {
            if (tracked) PPListRootUpdateTableBackground(table,NO);
            objc_setAssociatedObject(table,&kPPListRootTableRows,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC); return;
        }
        if (!tracked) { tracked = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(table,&kPPListRootTableRows,tracked,OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        // Expose the actual page/ThemeBox backdrop, never remove an image view.
        // A native home table may have no recognized rows yet (cold start / collapsed group).
        // Expose its existing wallpaper from the first layout, independent of row arrival.
        BOOL styled = kind == 1;
        BOOL grouped = PPListRootQQ(kind);
        for (UITableViewCell *cell in table.visibleCells) {
            @try { PPListRootApplyRow(cell,table,kind,grouped); } @catch (__unused NSException *e) {}
            if (objc_getAssociatedObject(cell,&kPPListRootRow)) { [tracked addObject:cell]; styled = YES; }
        }
        PPListRootUpdateTableBackground(table,styled); // 二级普通列表也需要露出圆角缺口，不能白底叠白底。
    } @finally {
        WcMaxPerformanceEnd(WcMaxPerformanceNativeList, interval);
        objc_setAssociatedObject(table,&kPPListRootTableRunning,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

/** 保留同步首帧，再合并补一次本轮原生/主题布局之后的遮罩应用。 */
static void PPListScheduleTableRefresh(UITableView *table) {
    if (!table.window || objc_getAssociatedObject(table,&kPPListDeferredRefresh)) return;
    objc_setAssociatedObject(table,&kPPListDeferredRefresh,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UITableView *weak=table;
    dispatch_async(dispatch_get_main_queue(),^{
        UITableView *current=weak;if(!current)return;
        @try { if(current.window)WcMaxRefreshNativeListCorners(current); }
        @finally { objc_setAssociatedObject(current,&kPPListDeferredRefresh,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    });
}

// Used after the original group fold animation / native swipe transition.
extern "C" void WcMaxRefreshNativeListCorners(UITableView *table) {
    if (!table || !NSThread.isMainThread) return;
    @try { PPListRootApplyTable(table,PPListCornerEnabled() ? PPListTableKind(table) : 0); }
    @catch (__unused NSException *e) {}
}
extern "C" void WcMaxSuspendNativeListCornerForCell(UITableViewCell *cell) {
    if (!cell || !NSThread.isMainThread || !objc_getAssociatedObject(cell,&kPPListRootRow)) return;
    @try {
        objc_setAssociatedObject(cell,&kPPListRootSwipeCell,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        PPListRootRestoreRow(cell);
    } @catch (__unused NSException *e) {}
}
%group WcMaxListCorners

// One cell styling path. No row-width/content-width writes or forced relayout.
static void PPListApplyCell(UITableViewCell *cell) {
    if(!NSThread.isMainThread || objc_getAssociatedObject(cell,&kPPListCellLayoutRunning))return;
    objc_setAssociatedObject(cell,&kPPListCellLayoutRunning,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    @try {
        UITableView *table=PPListContainingTable(cell.superview);
        NSInteger kind=PPListCornerEnabled()?PPListTableKind(table):0;
        if(kind){PPListRootApplyRow(cell,table,kind,PPListRootQQ(kind));PPListScheduleTableRefresh(table);}
        else PPListRootRestoreRow(cell);
    } @catch(__unused NSException *e){}
    @finally { objc_setAssociatedObject(cell,&kPPListCellLayoutRunning,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
}
%hook MMTableViewCell
- (void)layoutSubviews {
    %orig;
    PPListApplyCell(self);
}
%end

// ========== 微信首页分隔处理 ==========
// 2026-11-08 修复：本文件原来在这里用 %hook 实现了
//   tableView:viewForHeaderInSection: / tableView:heightForHeaderInSection:
// 而 SessionGroupHook.xm 又用 %new 往同一个类加同名 selector。
// 微信原生 NewMainFrameViewController 没有这两个方法：
//   · 本文件的 %hook 会让 Logos 补一个返回 0/nil 的空实现并 hook 它；
//   · 另一边的 %new 走 class_addMethod，selector 已存在时静默失败，
//     分组段头永远出不来；反过来 %hook 的空视图又会盖掉分组段头。
// 两个功能因此必然互斥。现已把这两个 selector 统一收敛到
// SessionGroupHook.xm 的单个实现里（分组分段优先，列表圆角间距次之）。
// 本文件保留其余圆角 / 分隔线逻辑不变。

// ========== 通讯录Section Header透明化 ==========

%hook MMTableSectionHeaderView

// 阻止设置backgroundImageView
- (void)setBackgroundImageView:(UIImageView *)backgroundImageView {
    NSString *name = NSStringFromClass(PPListOwner(self).class);
    BOOL known = [name containsString:@"NewMainFrameViewController"] || [name containsString:@"ContactsViewController"];
    if (!PPListCornerEnabled() || !known || PPListSpecialDestination(name)) { %orig; return; }
    // Only suppress the original home/contact header artwork, never destination headers.
    return;
}

%end

// 处理区域的背景 - 微信首页UIView透明设置 + MainFrameTableView控制器层级记录
static char kPPListPlainBackground;
static void PPListPlainBackground(UIView *view, BOOL enabled) {
    NSArray *state = objc_getAssociatedObject(view,&kPPListPlainBackground);
    UIColor *current = view.backgroundColor;
    if (!enabled) {
        if (state && [current isEqual:UIColor.clearColor]) view.backgroundColor = state[0] == NSNull.null ? nil : state[0];
        if (state) objc_setAssociatedObject(view,&kPPListPlainBackground,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if ([current isEqual:UIColor.clearColor]) return;
    view.backgroundColor = UIColor.clearColor;
    objc_setAssociatedObject(view,&kPPListPlainBackground,@[current ?: NSNull.null],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
%hook UIView

// 这个钩子挂在 UIView 上，全 App 每个视图每次布局都会进来；
// 原来一进来就 alloc NSUserDefaults + 走 responder 链 + 十几次字符串比较，
// 聊天页滚动时布局极频繁，直接被拖到「滑不动」。
// 现在：先按类名做一次极廉价的排除（只有原生 UIView 才可能命中），
// 再用缓存的开关键，最后才做字符串判断。
- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread] || object_getClass(self) != UIView.class) return;   // 绝大多数视图在这里就返回
    if (!PPListCornerEnabled() || WcMaxIsForeignAppearanceView(self)) { PPListPlainBackground(self,NO); return; }

    UIView *parent = self.superview;
    UIView *grandparent = parent.superview;
    NSString *p = NSStringFromClass(parent.class), *g = NSStringFromClass(grandparent.class);
    if (![p containsString:@"TableView"] && ![g containsString:@"TableView"]) {
        PPListPlainBackground(self,NO); return;
    }
    UIViewController *responder = PPListOwner(self);
    NSString *className = NSStringFromClass([responder class]);
    if (!className.length || PPListDiscoverOwner(className) || PPListSpecialDestination(className)) {
        PPListPlainBackground(self,NO); return;
    }

    // 统一处理所有控制器的UIView透明设置
    if (responder) {
        UIView *parentView = self.superview;
        UIView *grandparentView = parentView ? parentView.superview : nil;
        NSString *parentClassName = parentView ? NSStringFromClass([parentView class]) : @"";
        NSString *grandparentClassName = grandparentView ? NSStringFromClass([grandparentView class]) : @"";
        
        BOOL shouldSetTransparent = NO;
        
        // 1. 微信首页
        if ([className containsString:@"NewMainFrameViewController"] && 
            [parentClassName containsString:@"MainFrameTableView"]) {
            shouldSetTransparent = YES;
        }
        
        // 2-3. 服务号消息页面和聊天列表页面 - MMTableView祖父视图下的UIView
        else if (([className containsString:@"BrandSessionViewController"] ||      // 微信首页-->公众号列表页面
                  [className containsString:@"ChatBoxSessionListViewController"] ||  // 微信首页-->群收折叠页面
                  [className containsString:@"OpenIMBrandContactListViewController"]) &&  // 通讯录-->企业微信联系人
                 [grandparentClassName containsString:@"MMTableView"]) {
            shouldSetTransparent = YES;
        }
        
        // 4-6. 标签详情页面 - 三层嵌套UIView结构
        else if ([className containsString:@"ContactTagNewDetailViewController"] &&  // 通讯录-->标签-->标签详情页面
                 [parentClassName isEqualToString:@"UIView"] &&
                 [grandparentClassName isEqualToString:@"MMTableView"]) {
            shouldSetTransparent = YES;
        }
        
        // 5. 群聊页面 - 两种层级结构
        else if ([className containsString:@"ChatRoomListViewController"]) {  // 通讯录-->群聊
            // 情况1：直接父视图为MMTableView
            if ([parentClassName isEqualToString:@"MMTableView"]) {
                shouldSetTransparent = YES;
            }
            // 情况2：父视图为UIView，祖父视图为MMTableView
            else if ([parentClassName isEqualToString:@"UIView"] &&
                     [grandparentClassName isEqualToString:@"MMTableView"]) {
                shouldSetTransparent = YES;
            }
        }
        
        // 6-8. 通讯录相关页面 - 含MMUILabel子视图的底部数量显示
        else if (([className containsString:@"BrandServiceContactsViewController"] ||  // 通讯录-->服务号_底部数量显示
                  [className containsString:@"BrandContactsViewController"] ||      // 通讯录-->公众号_底部数量显示
                  [className containsString:@"ContactsViewController"]) &&          // 通讯录页面_底部数量显示
                 ([parentClassName containsString:@"MMTableView"] || [parentClassName containsString:@"MMMainTableView"])) {
            
            // 检查是否包含MMUILabel子视图（朋友数量区域）
            for (UIView *subview in self.subviews) {
                if ([NSStringFromClass([subview class]) containsString:@"MMUILabel"]) {
                    shouldSetTransparent = YES;
                    break;
                }
            }
        }
        
        // 9. MoreViewController页面 - MMUIButton父视图下的UIView
        else if ([className containsString:@"MoreViewController"] &&
                 [parentClassName containsString:@"MMUIButton"] &&
                 [grandparentClassName containsString:@"TextStateProfileTableView"]) {
            shouldSetTransparent = YES;
        }
        
        // 统一设置透明背景
        if (shouldSetTransparent) PPListPlainBackground(self,YES);
        else PPListPlainBackground(self,NO);
    } else PPListPlainBackground(self,NO);
}

%end

// ========== MFWebMMBtn 设备登录按钮颜色统一 ==========
%hook MFWebMMBtn

- (void)layoutSubviews {
    %orig;
    if (![[[NSUserDefaults alloc] initWithSuiteName:@"com.wechat.enhance"] boolForKey:kListCornerEnabledKey]) {
        return;
    }
    
    // 获取当前视图控制器，确保只在微信首页生效
    UIViewController *responder = PPListOwner(self);
    
    NSString *className = NSStringFromClass([responder class]);
    if (responder && [className containsString:@"NewMainFrameViewController"]) {
        self.backgroundColor = getDynamicBackgroundColor(nil, 0);
    }
}

%end

// ========== MFBannerBtn 收藏置顶 ==========
%hook MFBannerBtn

- (void)layoutSubviews {
    %orig;
    if (![[[NSUserDefaults alloc] initWithSuiteName:@"com.wechat.enhance"] boolForKey:kListCornerEnabledKey]) {
        return;
    }
    // 获取当前视图控制器，确保只在微信首页生效
    UIViewController *responder = PPListOwner(self);
    
    NSString *className = NSStringFromClass([responder class]);
    if (responder && [className containsString:@"NewMainFrameViewController"]) {
        self.backgroundColor = getDynamicBackgroundColor(nil, 0);
    }
}

%end

// ========== 群置顶折叠按钮 ==========
%hook MainFrameSectionFoldView

- (void)layoutSubviews {
    %orig;
    if (![[[NSUserDefaults alloc] initWithSuiteName:@"com.wechat.enhance"] boolForKey:kListCornerEnabledKey]) { PPListRestoreBorder(self.layer);
        return;
    }
    
    // 获取当前视图控制器，确保只在微信首页生效
    UIViewController *responder = PPListOwner(self);
    
    NSString *className = NSStringFromClass([responder class]);
    if (responder && [className containsString:@"NewMainFrameViewController"]) {
        NSUserDefaults *ds_rf = [[NSUserDefaults alloc] initWithSuiteName:@"com.wechat.enhance"];
        CGFloat cornerRadius = PPListCornerRadius();
        CGFloat screenWidth = [UIScreen mainScreen].bounds.size.width;
        CGFloat cellHorizontalMargin = [ds_rf floatForKey:kListCornerMarginKey];
        if ([ds_rf objectForKey:kListCornerMarginKey] == nil) cellHorizontalMargin = 9.0;
        CGFloat horizontalMargin = (CGFloat)cellHorizontalMargin;
        CGFloat containerWidth = screenWidth - (horizontalMargin * 2);
        
        // 调整容器的frame以实现左右间距
        CGRect containerFrame = self.frame;
        containerFrame.origin.x = horizontalMargin;
        containerFrame.size.width = containerWidth;
        self.frame = containerFrame;
        
        // 根据折叠状态设置圆角
        if ([self respondsToSelector:@selector(isFolding)]) {
            BOOL isFolding = ((BOOL (*)(id, SEL))objc_msgSend)((id)self, @selector(isFolding));
            
            if (isFolding) {
                // 折叠状态：设置四个圆角
                self.layer.cornerRadius = (CGFloat)cornerRadius;
                self.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
            } else {
                // 展开状态：只设置底部圆角
                self.layer.cornerRadius = (CGFloat)cornerRadius;
                self.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
            }
        } else {
            // 如果无法获取折叠状态，默认设置四个圆角
            self.layer.cornerRadius = (CGFloat)cornerRadius;
            self.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
        }
        
        setCellBorder(self.layer, CellBorderPositionAll, cornerRadius, NO);
        
        self.layer.masksToBounds = YES;
        
        // 设置背景色与列表cell一致
        self.backgroundColor = getDynamicBackgroundColor(nil, 0);
    }
}

%end

// 用户信息区域圆角
%hook MMUIButton

- (void)layoutSubviews {
    %orig;
    if (![[[NSUserDefaults alloc] initWithSuiteName:@"com.wechat.enhance"] boolForKey:kListCornerEnabledKey]) { PPListRestoreBorder(self.layer); return; }
    
    // 3. 判断是否在"我"页面
    UIViewController *currentVC = PPListOwner(self);
    
    NSString *vcClassName = NSStringFromClass([currentVC class]);
    if (![vcClassName isEqualToString:@"MoreViewController"]) {
        return;
    }
    
    // 4. 识别用户信息卡按钮
    BOOL isUserInfoCard = NO;
    BOOL hasHeadImage = NO;
    
    // 检查子视图类型来识别用户信息卡，必须包含头像才能被识别为用户信息卡容器
    // 这样可以避免其他包含MMUILabel的按钮被误识别
    for (UIView *subview in self.subviews) {
        NSString *className = NSStringFromClass([subview class]);
        if ([className isEqualToString:@"MMHeadImageView"]) {
            hasHeadImage = YES;
            break;
        }
    }
    
    // 检查是否同时满足包含头像和高度大于50的条件
    isUserInfoCard = hasHeadImage && self.frame.size.height > 50;
    
    // 如果不是用户信息卡按钮，直接返回
    if (!isUserInfoCard) {
        return;
    }
    
    // 6. 处理标签宽度和二维码隐藏
    for (UIView *subview in self.subviews) {
        NSString *className = NSStringFromClass([subview class]);
        
        // 子视图[网名/微信号]: MMCPLabel/MMUILabel，根据实际文本内容动态设置宽度
        // 如果启用了顶部填充模式或主题盒子居中修复，则跳过标签宽度的动态设置
        if ([className isEqualToString:@"MMCPLabel"] || [className isEqualToString:@"MMUILabel"]) {
            if ([subview isKindOfClass:[UILabel class]]) {
                UILabel *label = (UILabel *)subview;
                if (label.text && label.text.length > 0) {
                    [label sizeToFit];
                }
            }
        } else if ([className isEqualToString:@"MMUIButton"] || [className isEqualToString:@"UIButton"]) {
            [subview removeFromSuperview];
        }
    }
    
    BOOL infoBgEnabled = [[[NSUserDefaults alloc] initWithSuiteName:@"com.wechat.enhance"] boolForKey:kInfoBackgroundEnabledKey];
    if (infoBgEnabled) {
        self.backgroundColor = getDynamicBackgroundColor(nil, 1);
    }

    // 8. 设置圆角和边距
    NSUserDefaults *ds_ib = [[NSUserDefaults alloc] initWithSuiteName:@"com.wechat.enhance"];

    // 检查是否为顶部填充模式，如果是则不设置圆角和边距
    BOOL isProfileCardBackgroundEnabled = [ds_ib boolForKey:@"kProfileCardBackgroundEnabled"];
    NSInteger backgroundContentMode = [ds_ib integerForKey:@"kProfileCardBackgroundContentMode"];
    if (isProfileCardBackgroundEnabled && backgroundContentMode == 3) {
        PPListRestoreBorder(self.layer);
        return;
    }
    CGFloat cornerRadius = PPListCornerRadius();

    CGFloat cellHorizontalMargin = [ds_ib floatForKey:kListCornerMarginKey];
    if ([ds_ib objectForKey:kListCornerMarginKey] == nil) cellHorizontalMargin = 9.0;
    CGFloat horizontalMargin = (CGFloat)cellHorizontalMargin;
    CGFloat screenWidth = [UIScreen mainScreen].bounds.size.width;
    CGFloat newWidth = screenWidth - (horizontalMargin * 2);

    // 调整卡片的frame
    CGRect newFrame = self.frame;
    newFrame.origin.x = horizontalMargin;
    newFrame.size.width = newWidth;
    self.frame = newFrame;

    // 应用圆角
    self.layer.cornerRadius = cornerRadius;
    self.layer.masksToBounds = YES;

    BOOL infoBorderEnabled = [ds_ib boolForKey:kInfoBorderEnabledKey];
    setCellBorder(self.layer, CellBorderPositionAll, cornerRadius, !infoBorderEnabled);
}

%end

%hook UITableViewCell
- (void)layoutSubviews { %orig; PPListApplyCell(self); }
- (void)didMoveToSuperview { %orig; PPListApplyCell(self); }
- (void)didMoveToWindow { %orig; PPListApplyCell(self); }
- (void)prepareForReuse {
    if ([NSThread isMainThread]) {
        @try { PPListRootRestoreRow(self); } @catch (__unused NSException *e) {}
        objc_setAssociatedObject(self,&kPPListRootSwipeCell,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if ([NSThread isMainThread] && (objc_getAssociatedObject(self,&kPPListVisualStyled))) {
        @try {
            PPListRestoreCell(self);
            objc_setAssociatedObject(self,&kPPListVisualStyled,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } @catch (__unused NSException *e) {}
    }
    %orig;
}
%end

extern "C" void WcMax379HomeTableDidLayout(UITableView *table);

%hook UITableView

- (void)layoutSubviews {
    %orig;
    if (![NSThread isMainThread]) return;
    if(WcMaxIsForeignAppearanceView(self) && !PPListVerifiedNativeTable(self))return;
    NSInteger rootKind = 0;
    @try {
        rootKind = PPListCornerEnabled() ? PPListTableKind(self) : 0;
        PPListRootApplyTable(self,rootKind);
        if(rootKind)PPListScheduleTableRefresh(self);
    } @catch (__unused NSException *e) {}
    // Recheck coverage after the actual home table lays out, including a late theme background.
    // This does not reload data or force a recursive layout.
    if (rootKind == 1 || [NSStringFromClass(object_getClass(self)) isEqualToString:@"MainFrameTableView"]) {
        WcMax379HomeTableDidLayout(self);
    }
    if (rootKind) return;

}

%end



// 版本标记：用来确认设备上跑的到底是哪一版（写 诊断日志/build.txt）
// 启动追踪：确认卡死发生在「dylib 加载后多久」
%ctor {
    // 诊断日志已停写（Taylor 2026-11-28：不要写诊断文件）。
}

static void PPListRefreshTree(UIView *view, NSUInteger depth) {
    if(!view || depth>32)return;
    // UIWindow 是刷新入口，不把其 UIApplication 响应链当作具体列表的归属。
    if(![view isKindOfClass:UIWindow.class] && WcMaxIsForeignAppearanceView(view) && !PPListHostOwner(PPListNativePageOwner(view)))return;
    if([view isKindOfClass:UITableView.class]){
        WcMaxRefreshNativeListCorners((UITableView *)view);PPListScheduleTableRefresh((UITableView *)view);return;
    }
    for(UIView *child in view.subviews)PPListRefreshTree(child,depth+1);
}
// 微信常用表格子类可能重写布局而不调 UITableView 的父实现，直接覆盖该末端入口。
%hook MMTableView
- (void)layoutSubviews {
    %orig;
    UITableView *table=(UITableView *)self;
    if(!NSThread.isMainThread || (WcMaxIsForeignAppearanceView(table) && !PPListVerifiedNativeTable(table)))return;
    WcMaxRefreshNativeListCorners(table);
    if(PPListCornerEnabled() && PPListTableKind(table))PPListScheduleTableRefresh(table);
}
%end
extern "C" void WcMaxInvalidateNativeListAppearance(void) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ WcMaxInvalidateNativeListAppearance(); });
        return;
    }
    sPPListConfigValid = NO;
    PPListReadConfiguration();
    #pragma clang diagnostic push
    #pragma clang diagnostic ignored "-Wdeprecated-declarations"
    for (UIWindow *window in UIApplication.sharedApplication.windows)
        if (!window.hidden) PPListRefreshTree(window, 0);
    #pragma clang diagnostic pop
}

%hook UIViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if(!NSThread.isMainThread || !self.isViewLoaded || !PPListHostOwner(self))return;
    sPPListConfigValid=NO;
    PPListRefreshTree(self.viewIfLoaded,0);
}
%end

// 原生根页布局后复核，不依赖主题插件是否调用 UITableView 的父类 layoutSubviews。
%hook NewMainFrameViewController
- (void)viewDidLayoutSubviews { %orig; if(NSThread.isMainThread && self.isViewLoaded)PPListRefreshTree(self.viewIfLoaded,0); }
%end
%hook FindFriendEntryViewController
- (void)viewDidLayoutSubviews { %orig; if(NSThread.isMainThread && self.isViewLoaded)PPListRefreshTree(self.viewIfLoaded,0); }
%end
%hook MoreViewController
- (void)viewDidLayoutSubviews { %orig; if(NSThread.isMainThread && self.isViewLoaded)PPListRefreshTree(self.viewIfLoaded,0); }
%end
%hook ContactsViewController
- (void)viewDidLayoutSubviews { %orig; if(NSThread.isMainThread && self.isViewLoaded)PPListRefreshTree(self.viewIfLoaded,0); }
%end
%hook NewSettingViewController
- (void)viewDidLayoutSubviews { %orig; UIViewController *vc=(UIViewController *)self;if(NSThread.isMainThread && vc.isViewLoaded)PPListRefreshTree(vc.viewIfLoaded,0); }
%end

%end // WcMaxListCorners

%ctor {
    // List rounding is independent of the isolated glass/background hooks.
    // Keep the user's existing radius, margin and border settings active.
    %init(WcMaxListCorners);
    WcMaxObserveMainCoalesced(NSUserDefaultsDidChangeNotification,nil,^(__unused NSNotification *note){
        BOOL wasEnabled=PPListCornerEnabled();
        CGFloat oldRadius=PPListCornerRadius(),oldMargin=PPListCornerMargin();
        sPPListConfigValid=NO;PPListReadConfiguration();
        if(wasEnabled==sPPListEnabled && oldRadius==sPPListRadius && oldMargin==sPPListMargin)return;
        #pragma clang diagnostic push
        #pragma clang diagnostic ignored "-Wdeprecated-declarations"
        for(UIWindow *window in UIApplication.sharedApplication.windows)
            if(!window.hidden)PPListRefreshTree(window,0);
        #pragma clang diagnostic pop
    });
}

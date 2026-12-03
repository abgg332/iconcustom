#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import "WcMaxStyleColorCache.h"
#import "../Controllers/WcMaxMaterialStore.h"

/**
 * 气泡圆角样式 Hook
 * 功能：自定义微信聊天气泡的颜色和圆角程度
 * 支持：发送方/接收方分别设置颜色，自定义圆角半径
 */

// ==================== 配置键 ====================
static NSString * const kBubbleCornerEnabledKey = @"kBubbleCornerEnabled";          // 功能总开关
static NSString * const kBubbleCornerRadiusKey = @"kBubbleCornerRadius";            // 圆角半径（CGFloat）
// 浅色模式颜色
static NSString * const kBubbleSenderColorLightKey = @"kBubbleSenderColorLight";    // 发送方气泡颜色-浅色（UIColor）
static NSString * const kBubbleReceiverColorLightKey = @"kBubbleReceiverColorLight"; // 接收方气泡颜色-浅色（UIColor）
// 深色模式颜色
static NSString * const kBubbleSenderColorDarkKey = @"kBubbleSenderColorDark";      // 发送方气泡颜色-深色（UIColor）
static NSString * const kBubbleReceiverColorDarkKey = @"kBubbleReceiverColorDark";  // 接收方气泡颜色-深色（UIColor）
// 消息类型开关
static NSString * const kBubbleEnableTextKey = @"kBubbleEnableText";                // 文本及其他通用消息
static NSString * const kBubbleEnableCardKey = @"kBubbleEnableCard";                // 42 - 名片
static NSString * const kBubbleEnableLocationKey = @"kBubbleEnableLocation";        // 48 - 位置
static NSString * const kBubbleEnableMergeForwardKey = @"kBubbleEnableMergeForward"; // 49(type=19) - 合并转发
static NSString * const kBubbleEnableTransferKey = @"kBubbleEnableTransfer";        // 49(type=2000) - 转账
static NSString * const kBubbleEnableRedPacketKey = @"kBubbleEnableRedPacket";      // 49(type=2001) - 红包

// ==================== 微信类声明 ====================

// 消息包装类（包含消息的所有数据）
@interface CMessageWrap : NSObject
@property(nonatomic) unsigned int m_uiMessageType;          // 消息类型
@end

// 消息视图模型基类
@interface CommonMessageViewModel : NSObject
@property(readonly, nonatomic) BOOL isSender;               // 是否是发送者
@property(readonly, nonatomic) NSArray *subViewModels;      // 子视图模型列表（用于长消息分段）
@property(retain, nonatomic) CMessageWrap *messageWrap;     // 消息包装对象
@end

// 文本消息子视图模型（继承自 CommonMessageViewModel）
// 用于长文本消息分段显示
@interface TextMessageSubViewModel : CommonMessageViewModel
@property(readonly, nonatomic) CommonMessageViewModel *parentModel; // 父模型
@end

// 异步图片视图（继承自 UIImageView）
// 微信用于显示气泡背景
@interface YYAsyncImageView : UIImageView
@end

// 消息单元格视图
@interface CommonMessageCellView : UIView
@property(readonly, nonatomic) CommonMessageViewModel *viewModel;   // 消息视图模型
@property(retain, nonatomic) YYAsyncImageView *m_bgImageView;       // 气泡背景图片视图
- (id)getBgImageView;
- (void)updateNodeStatus;                                           // 更新节点状态（原方法）
- (void)updateStatus;                                               // 更新状态（8.0.68+ 新增）
@end

// Track visible cells through the existing native status hooks. No global window scan.
static void WCTrackBubbleCell(CommonMessageCellView *cell) {
    if (!cell || ![NSThread isMainThread]) return;
    static NSHashTable<CommonMessageCellView *> *cells;
    static BOOL pending = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cells = [NSHashTable weakObjectsHashTable];
        [[NSNotificationCenter defaultCenter] addObserverForName:WcMaxThemeMaterialDidChangeNotification
            object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *note) {
            if (pending) return;
            pending = YES;
            dispatch_async(dispatch_get_main_queue(), ^{
                pending = NO;
                for (CommonMessageCellView *target in cells.allObjects) {
                    if (!target.window || ![target respondsToSelector:@selector(updateStatus)]) continue;
                    @try {
                        [target updateStatus];
                        [target setNeedsLayout];
                    } @catch (__unused NSException *exception) {}
                }
            });
        }];
    });
    [cells addObject:cell];
}

// Restore only properties still owned by the independent color style before native updates.
static char kWCBubbleStyleState;
static void WCRestoreBubbleStyle(CommonMessageCellView *cell) {
    if (![NSThread isMainThread] || ![cell respondsToSelector:@selector(getBgImageView)]) return;
    id candidate = [cell getBgImageView];
    if (![candidate isKindOfClass:UIImageView.class]) return;
    UIImageView *view = candidate;
    NSDictionary *state = objc_getAssociatedObject(view, &kWCBubbleStyleState);
    if (!state) return;
    objc_setAssociatedObject(view, &kWCBubbleStyleState, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!view.image) view.image = state[@"image"] == NSNull.null ? nil : state[@"image"];
    if ([view.backgroundColor isEqual:state[@"appliedColor"]]) view.backgroundColor = state[@"color"] == NSNull.null ? nil : state[@"color"];
    if (view.layer.cornerRadius == [state[@"appliedRadius"] doubleValue]) view.layer.cornerRadius = [state[@"radius"] doubleValue];
    if (view.layer.masksToBounds == [state[@"appliedMasks"] boolValue]) view.layer.masksToBounds = [state[@"masks"] boolValue];
    if (view.layer.maskedCorners == [state[@"appliedCorners"] unsignedIntegerValue]) view.layer.maskedCorners = [state[@"corners"] unsignedIntegerValue];
}

// ==================== 共享函数：应用气泡样式 ====================

/**
 * 共享函数：为消息气泡应用自定义样式
 * 参数：cellView - 消息单元格视图
 */
static void applyBubbleStyle(CommonMessageCellView *cellView) {
    if (![NSThread isMainThread]) return;
    WCTrackBubbleCell(cellView);
    // ========== 1. 检查功能开关 ==========
    static NSUserDefaults *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ d = [[NSUserDefaults alloc] initWithSuiteName:@"com.wechat.enhance"]; });
    // 如果功能未开启，直接返回，不做任何修改
    if (![d boolForKey:kBubbleCornerEnabledKey]) {
        return;
    }

    // ========== 检查消息类型是否启用 ==========
    // 获取消息类型，根据用户设置的开关决定是否应用样式
    if (![cellView respondsToSelector:@selector(viewModel)]) return;
    CommonMessageViewModel *viewModel = cellView.viewModel;
    if (!viewModel || ![viewModel respondsToSelector:@selector(messageWrap)] || ![viewModel respondsToSelector:@selector(isSender)]) return;
    CMessageWrap *messageWrap = viewModel.messageWrap;
    if (![messageWrap respondsToSelector:@selector(m_uiMessageType)]) return;

    // 通过 messageWrap 获取消息类型
    if (messageWrap) {
        unsigned int msgType = messageWrap.m_uiMessageType;

        // 读取消息类型开关配置
        BOOL enableText = [d boolForKey:kBubbleEnableTextKey];
        BOOL enableCard = [d boolForKey:kBubbleEnableCardKey];
        BOOL enableLocation = [d boolForKey:kBubbleEnableLocationKey];
        BOOL enableMergeForward = [d boolForKey:kBubbleEnableMergeForwardKey];
        BOOL enableTransfer = [d boolForKey:kBubbleEnableTransferKey];
        BOOL enableRedPacket = [d boolForKey:kBubbleEnableRedPacketKey];

        // 根据消息类型和对应的开关决定是否应用样式
        BOOL shouldApplyStyle = NO;
        switch (msgType) {
            case 42: // 名片
                shouldApplyStyle = enableCard;
                break;
            case 48: // 位置
                shouldApplyStyle = enableLocation;
                break;
            case 49: { // AppMessage（合并转发/转账/红包等）
                NSString *content = [messageWrap respondsToSelector:@selector(m_nsContent)] ? [messageWrap performSelector:@selector(m_nsContent)] : nil;
                if (![content isKindOfClass:NSString.class]) break;
                if (content && content.length > 0) {
                    // 检查具体的 AppMessage 类型
                    if ([content rangeOfString:@"<type>19</type>"].location != NSNotFound) {
                        // 合并转发
                        shouldApplyStyle = enableMergeForward;
                    } else if ([content rangeOfString:@"<type>2000</type>"].location != NSNotFound) {
                        // 转账
                        shouldApplyStyle = enableTransfer;
                    } else if ([content rangeOfString:@"<type>2001</type>"].location != NSNotFound) {
                        // 红包
                        shouldApplyStyle = enableRedPacket;
                    } else {
                        // 其他 AppMessage 类型使用文本消息开关（如引用消息等）
                        shouldApplyStyle = enableText;
                    }
                }
                break;
            }
            default:
                // 其他所有消息类型（文本、语音、图片、视频、表情、通话等）都使用文本消息开关
                shouldApplyStyle = enableText;
                break;
        }

        if (!shouldApplyStyle) {
            return;
        }
    }

    // ========== 2. 读取用户配置 ==========

    // 读取圆角半径（默认 18.0）
    CGFloat userCornerRadius = 18.0f;
    if ([d objectForKey:kBubbleCornerRadiusKey] != nil) {
        userCornerRadius = [d floatForKey:kBubbleCornerRadiusKey];
    }

    userCornerRadius = isfinite(userCornerRadius) ? MAX(0, userCornerRadius) : 18.0;

    // 判断当前是深色模式还是浅色模式
    BOOL isDarkMode = NO;
    if (@available(iOS 12.0, *)) {
        UITraitCollection *traitCollection = cellView.traitCollection;
        isDarkMode = (traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    }

    UIColor *senderColor = nil;
    UIColor *receiverColor = nil;

    if (isDarkMode) {
        // ========== 深色模式：读取深色颜色配置 ==========

        // 读取发送方气泡颜色（深色模式，默认亮蓝色 #60A5FA）
        senderColor = WCStyleCachedColor(d, kBubbleSenderColorDarkKey);
        if (!senderColor) {
            senderColor = [UIColor colorWithRed:96.0/255.0 green:165.0/255.0 blue:250.0/255.0 alpha:1.0];
        }

        // 读取接收方气泡颜色（深色模式，默认深灰色 #374151）
        receiverColor = WCStyleCachedColor(d, kBubbleReceiverColorDarkKey);
        if (!receiverColor) {
            receiverColor = [UIColor colorWithRed:55.0/255.0 green:65.0/255.0 blue:81.0/255.0 alpha:1.0];
        }
    } else {
        // ========== 浅色模式：读取浅色颜色配置 ==========

        // 读取发送方气泡颜色（浅色模式，默认蓝色 #3B82F6）
        senderColor = WCStyleCachedColor(d, kBubbleSenderColorLightKey);
        if (!senderColor) {
            senderColor = [UIColor colorWithRed:59.0/255.0 green:130.0/255.0 blue:246.0/255.0 alpha:1.0];
        }

        // 读取接收方气泡颜色（浅色模式，默认浅灰色 #F3F4F6）
        receiverColor = WCStyleCachedColor(d, kBubbleReceiverColorLightKey);
        if (!receiverColor) {
            receiverColor = [UIColor colorWithRed:243.0/255.0 green:244.0/255.0 blue:246.0/255.0 alpha:1.0];
        }
    }

    // ========== 3. 获取消息视图信息 ==========
    // viewModel 已在前面获取，这里直接使用
    id candidate = [cellView respondsToSelector:@selector(getBgImageView)] ? [cellView getBgImageView] : nil;
    if (![candidate isKindOfClass:[UIImageView class]]) return;
    UIImageView *bgImageView = (UIImageView *)candidate;
    // A theme image actually returned by BubbleInfo takes precedence over the color fallback.
    if (bgImageView.image && [objc_getAssociatedObject(bgImageView.image, (const void *)@selector(wcmaxThemeBubbleMaterialMarker)) boolValue]) return;

    BOOL isSender = viewModel.isSender;  // 判断是发送方还是接收方
    BOOL isSegmented = [viewModel isKindOfClass:%c(TextMessageSubViewModel)];  // 判断是否是分段消息
    NSUInteger segmentIndex = NSNotFound;
    NSUInteger totalSegments = 0;

    // ========== 4. 设置气泡背景 ==========

    NSMutableDictionary *state = [@{@"image":bgImageView.image ?: NSNull.null, @"color":bgImageView.backgroundColor ?: NSNull.null, @"radius":@(bgImageView.layer.cornerRadius), @"masks":@(bgImageView.layer.masksToBounds), @"corners":@(bgImageView.layer.maskedCorners)} mutableCopy];
    // 移除微信默认的气泡背景图
    bgImageView.image = nil;

    // 根据发送方/接收方设置自定义背景颜色
    if (isSender) {
        bgImageView.backgroundColor = senderColor;
    } else {
        bgImageView.backgroundColor = receiverColor;
    }

    // ========== 5. 处理圆角样式 ==========

    // 默认：四个角都有圆角
    CGFloat cornerRadius = userCornerRadius;
    BOOL masksToBounds = YES;
    CACornerMask maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner |
                                  kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;

    // 处理长消息分段的特殊情况
    // 长消息会被分成多段显示，需要根据段的位置调整圆角
    if (isSegmented) {
        TextMessageSubViewModel *subViewModel = (TextMessageSubViewModel *)viewModel;
        CommonMessageViewModel *parentModel = [subViewModel respondsToSelector:@selector(parentModel)] ? subViewModel.parentModel : nil;
        id models = [parentModel respondsToSelector:@selector(subViewModels)] ? parentModel.subViewModels : nil;
        NSArray *subViewModels = [models isKindOfClass:NSArray.class] ? models : nil;
        totalSegments = subViewModels.count;
        if (totalSegments) segmentIndex = [subViewModels indexOfObjectIdenticalTo:subViewModel];

        if (totalSegments <= 1 || segmentIndex == NSNotFound) {
            // 只有一个分段，视为普通消息，四角都圆角
            cornerRadius = userCornerRadius;
            masksToBounds = YES;
            maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner |
                            kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
        } else if (segmentIndex == 0) {
            // 第一段：只有顶部两个角圆角
            cornerRadius = userCornerRadius;
            masksToBounds = YES;
            maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
        } else if (segmentIndex == totalSegments - 1) {
            // 最后一段：只有底部两个角圆角
            cornerRadius = userCornerRadius;
            masksToBounds = YES;
            maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
        } else {
            // 中间段：没有圆角，直角连接
            cornerRadius = 0;
            masksToBounds = NO;
        }
    }

    // ========== 6. 应用圆角样式 ==========
    bgImageView.layer.cornerRadius = cornerRadius;
    bgImageView.layer.masksToBounds = masksToBounds;
    bgImageView.layer.maskedCorners = maskedCorners;
    state[@"appliedColor"] = bgImageView.backgroundColor;
    state[@"appliedRadius"] = @(cornerRadius);
    state[@"appliedMasks"] = @(masksToBounds);
    state[@"appliedCorners"] = @(maskedCorners);
    objc_setAssociatedObject(bgImageView, &kWCBubbleStyleState, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// A subclass may call a hooked superclass method. Restore/apply once per outer native update.
static char kWCBubbleUpdateDepth;
static BOOL WCBeginBubbleUpdate(CommonMessageCellView *cell) {
    if (![NSThread isMainThread]) return NO;
    NSUInteger depth = [objc_getAssociatedObject(cell, &kWCBubbleUpdateDepth) unsignedIntegerValue];
    objc_setAssociatedObject(cell, &kWCBubbleUpdateDepth, @(depth + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!depth) {
        @try { WCRestoreBubbleStyle(cell); } @catch (__unused NSException *e) {}
    }
    return YES;
}
static void WCEndBubbleUpdate(CommonMessageCellView *cell, BOOL tracked, BOOL completed) {
    if (!tracked) return;
    NSUInteger depth = [objc_getAssociatedObject(cell, &kWCBubbleUpdateDepth) unsignedIntegerValue];
    objc_setAssociatedObject(cell, &kWCBubbleUpdateDepth, depth > 1 ? @(depth - 1) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (depth == 1 && completed) {
        @try { applyBubbleStyle(cell); } @catch (__unused NSException *e) {}
    }
}

// ==================== Hook 实现 ====================

%hook CommonMessageCellView

- (void)updateNodeStatus {
    BOOL tracked = WCBeginBubbleUpdate((CommonMessageCellView *)self);
    BOOL completed = NO;
    @try { %orig; completed = YES; }
    @finally { WCEndBubbleUpdate((CommonMessageCellView *)self, tracked, completed); }
}

- (void)updateStatus {
    BOOL tracked = WCBeginBubbleUpdate((CommonMessageCellView *)self);
    BOOL completed = NO;
    @try { %orig; completed = YES; }
    @finally { WCEndBubbleUpdate((CommonMessageCellView *)self, tracked, completed); }
}

%end

// Hook 语音消息
%hook VoiceMessageCellView

- (void)updateStatus {
    BOOL tracked = WCBeginBubbleUpdate((CommonMessageCellView *)self);
    BOOL completed = NO;
    @try { %orig; completed = YES; }
    @finally { WCEndBubbleUpdate((CommonMessageCellView *)self, tracked, completed); }
}

%end

// Hook VoIP 通话消息
%hook VoIPBubbleMessageCellView

- (void)updateStatus {
    BOOL tracked = WCBeginBubbleUpdate((CommonMessageCellView *)self);
    BOOL completed = NO;
    @try { %orig; completed = YES; }
    @finally { WCEndBubbleUpdate((CommonMessageCellView *)self, tracked, completed); }
}

%end

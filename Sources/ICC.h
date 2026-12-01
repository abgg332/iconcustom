#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Seven independent surfaces. Scales are stored as multipliers (percent / 100).
typedef struct {
    BOOL enabled;
    CGFloat friendScale;
    CGFloat publicScale;
    CGFloat toolbarScale;
    CGFloat attachmentScale;
    CGFloat bottomScale;
    CGFloat menuScale;
    CGFloat globalScale;
} ICCConfig;

FOUNDATION_EXPORT NSString *const ICCDomain;
FOUNDATION_EXPORT NSString *const ICCPreferencesChangedNotification;
// Icon whitelist: only listed icons are scaled, each with its own percent.
// nameRules maps a normalized icon resource name to a percent (50–150).
FOUNDATION_EXPORT NSString *const ICCNameRulesKey;
FOUNDATION_EXPORT NSString * ICCNormalizeIconName(NSString * _Nullable raw);
// Bind a normalized resource name to an image instance for whitelist matching.
FOUNDATION_EXPORT void ICCAssociateIconName(UIImage * _Nullable image, NSString * _Nullable raw);
// Percent for a normalized name, or 0 if absent (not whitelisted).
FOUNDATION_EXPORT NSInteger ICCNameRulePercent(NSString *normalizedName);
// Per-image whitelist scale. If the whitelist is empty, returns fallback
// unchanged. Otherwise a named hit returns its own percent/100 (independent of
// global sliders); a named miss returns 1.0 (leave that icon untouched).
FOUNDATION_EXPORT CGFloat ICCWhitelistedScaleForImage(UIImage * _Nullable image, CGFloat fallback);
FOUNDATION_EXPORT ICCConfig ICCCurrentConfig(void);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *ICCPreferenceValues(void);
FOUNDATION_EXPORT BOOL ICCSavePreference(NSString *key, id value);
FOUNDATION_EXPORT BOOL ICCResetPreferences(void);
FOUNDATION_EXPORT void ICCReloadPreferences(void);

// SVG icon dyeing (MMThemeManager color substitution), ported feature set.
FOUNDATION_EXPORT NSString *const ICCDyeEnabledKey;
FOUNDATION_EXPORT NSString *const ICCDyeModeKey;          // 0 random, 1 specific
FOUNDATION_EXPORT NSString *const ICCDyeRandomColorsKey;  // array of 8 HEX strings ("" = slot off)
FOUNDATION_EXPORT NSString *const ICCDyeSpecificColorsKey;// array of 8 HEX strings
FOUNDATION_EXPORT NSString *const ICCDyeMapKey;           // normalized icon name -> HEX color
FOUNDATION_EXPORT NSString *const ICCDyeWhitelistKey;     // array of normalized names kept original
FOUNDATION_EXPORT NSUInteger ICCDyeSlotCount(void);
FOUNDATION_EXPORT NSString * ICCDyeNormalizeHex(NSString * _Nullable raw); // #RGB/#RRGGBB/#RRGGBBAA -> #RRGGBBAA or nil
FOUNDATION_EXPORT BOOL ICCDyeIsValidHex(NSString * _Nullable raw);
FOUNDATION_EXPORT NSBundle * _Nullable ICCResourceBundle(void);


// 列表圆角（WcMax 原样源码模块）。设置页与运行时共用 com.wechat.enhance suite。
@interface ICCListCornerController : UITableViewController
@end
// 供主设置页显示当前启用状态，不引入 suite 读取细节。
FOUNDATION_EXPORT BOOL ICCListCornerEnabledStatus(void);

// ===== 界面圆角（按 WCRefine 功能清单重建） =====
// 每个元素对应一个微信真实 view 类；设置页与运行时共用此表，保证一一对应。
typedef struct {
    const char *key;                // 配置前缀，如 "toolbarCorner"
    const char *label;              // 中文显示名
    const char *cls;                // 微信真实类名
    BOOL hasBorder;                 // 是否提供边框色/宽度配置
    CGFloat defaultRadius;          // 默认圆角半径
} ICCRoundSpec;
FOUNDATION_EXPORT const ICCRoundSpec *ICCRoundSpecs(NSUInteger * _Nullable count);
FOUNDATION_EXPORT NSString *const ICCRoundMasterKey;       // 界面圆角总开关
FOUNDATION_EXPORT NSString *const ICCRoundGlobalEnabledKey;// 全局统一圆角开关
FOUNDATION_EXPORT NSString *const ICCRoundGlobalRadiusKey; // 全局统一圆角半径
// 生成某个元素的偏好键：prefix + suffix（Enabled/Radius/BorderEnabled/BorderSize/ColorLight/ColorDark）
FOUNDATION_EXPORT NSString * ICCRoundKey(NSString *prefix, NSString *suffix);
FOUNDATION_EXPORT void ICCStartRoundRuntime(void);
FOUNDATION_EXPORT void ICCRefreshRoundTargets(void);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *ICCRoundRuntimeStatus(void);
@interface ICCRoundController : UITableViewController
@end

// Two self-contained runtime modules. Each owns its hooks, weak owner table and
// per-process counters; neither shares state with the other.
FOUNDATION_EXPORT void ICCStartCoreRuntime(void);
FOUNDATION_EXPORT void ICCRefreshCoreVisibleTargets(void);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *ICCCoreRuntimeStatus(void);
FOUNDATION_EXPORT void ICCStartExtraRuntime(void);
FOUNDATION_EXPORT void ICCRefreshExtraVisibleTargets(void);
FOUNDATION_EXPORT void ICCStartDyeRuntime(void);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *ICCDyeRuntimeStatus(void);
FOUNDATION_EXPORT void ICCDyeResetColorCache(void);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *ICCExtraRuntimeStatus(void);

// Joined entry points used by registration and by the settings page.
FOUNDATION_EXPORT void ICCStartRuntime(void);
FOUNDATION_EXPORT void ICCRefreshVisibleTargets(void);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *ICCRuntimeStatus(void);

FOUNDATION_EXPORT void ICCStartRegistration(void);
FOUNDATION_EXPORT BOOL ICCIsRegistered(void);

@interface ICCSettingsController : UITableViewController
@end

NS_ASSUME_NONNULL_END

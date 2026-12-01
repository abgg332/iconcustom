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


// Visual features ported from WcMax: bubble corners, list corners, and nine
// general corner surfaces (avatar / album / search / slide menu / moments /
// emoticon / input tool / chat nav bar / input box).
FOUNDATION_EXPORT NSString *const ICCBubbleEnabledKey;
FOUNDATION_EXPORT NSString *const ICCBubbleRadiusKey;
FOUNDATION_EXPORT NSString *const ICCBubbleSenderLightKey;
FOUNDATION_EXPORT NSString *const ICCBubbleSenderDarkKey;
FOUNDATION_EXPORT NSString *const ICCBubbleReceiverLightKey;
FOUNDATION_EXPORT NSString *const ICCBubbleReceiverDarkKey;
FOUNDATION_EXPORT NSString *const ICCBubbleKindsKey;
FOUNDATION_EXPORT NSString *const ICCListEnabledKey;
FOUNDATION_EXPORT NSString *const ICCListRadiusKey;
FOUNDATION_EXPORT NSString *const ICCListMarginKey;
FOUNDATION_EXPORT NSString *const ICCListTopSpacingKey;
FOUNDATION_EXPORT NSString *const ICCListNormalSpacingKey;
FOUNDATION_EXPORT NSString *const ICCListBgLightKey;
FOUNDATION_EXPORT NSString *const ICCListBgDarkKey;
FOUNDATION_EXPORT NSString *const ICCListBorderEnabledKey;
FOUNDATION_EXPORT NSString *const ICCListBorderWidthKey;
FOUNDATION_EXPORT NSString *const ICCListBorderLightKey;
FOUNDATION_EXPORT NSString *const ICCListBorderDarkKey;
FOUNDATION_EXPORT NSString *const ICCCornerEnabledPrefix;
FOUNDATION_EXPORT NSString *const ICCCornerRadiusPrefix;
FOUNDATION_EXPORT NSString *const ICCCornerBorderPrefix;
FOUNDATION_EXPORT NSString *const ICCCornerBorderWidthPrefix;
FOUNDATION_EXPORT NSString *const ICCCornerColorPrefix;
FOUNDATION_EXPORT void ICCStartVisualRuntime(void);
FOUNDATION_EXPORT void ICCRefreshVisualTargets(void);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *ICCVisualRuntimeStatus(void);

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

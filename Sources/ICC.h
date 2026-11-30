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
FOUNDATION_EXPORT ICCConfig ICCCurrentConfig(void);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *ICCPreferenceValues(void);
FOUNDATION_EXPORT BOOL ICCSavePreference(NSString *key, id value);
FOUNDATION_EXPORT BOOL ICCResetPreferences(void);
FOUNDATION_EXPORT void ICCReloadPreferences(void);
FOUNDATION_EXPORT NSBundle * _Nullable ICCResourceBundle(void);

// Two self-contained runtime modules. Each owns its hooks, weak owner table and
// per-process counters; neither shares state with the other.
FOUNDATION_EXPORT void ICCStartCoreRuntime(void);
FOUNDATION_EXPORT void ICCRefreshCoreVisibleTargets(void);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *ICCCoreRuntimeStatus(void);
FOUNDATION_EXPORT void ICCStartExtraRuntime(void);
FOUNDATION_EXPORT void ICCRefreshExtraVisibleTargets(void);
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

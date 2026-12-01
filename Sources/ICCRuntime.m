// Joined entry points for the two runtime modules. No hook lives here: each module
// keeps its own IMP slots, weak owner table and counters so one cannot disturb the other.
#import "ICC.h"
#import <math.h>

void ICCStartRuntime(void) {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ ICCStartRuntime(); }); return; }
    ICCStartCoreRuntime();
    ICCStartExtraRuntime();
    ICCStartDyeRuntime();
    ICCStartVisualRuntime();
}
void ICCRefreshVisibleTargets(void) {
    if (![NSThread isMainThread]) { dispatch_async(dispatch_get_main_queue(), ^{ ICCRefreshVisibleTargets(); }); return; }
    ICCRefreshCoreVisibleTargets();
    ICCRefreshExtraVisibleTargets();
    // Retry any visual hook whose target class loaded late, and re-apply corner
    // radii to already-visible views after a setting change.
    ICCStartVisualRuntime();
    ICCRefreshVisualTargets();
}
NSDictionary<NSString *, id> *ICCRuntimeStatus(void) {
    ICCConfig c = ICCCurrentConfig();
    NSDictionary *core = ICCCoreRuntimeStatus() ?: @{};
    NSDictionary *extra = ICCExtraRuntimeStatus() ?: @{};
    NSDictionary *dye = ICCDyeRuntimeStatus() ?: @{};
    return @{@"hostVersion": [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"unknown",
             @"pluginVersion": @"1.3.0",
             @"effectivePreferences": @{
                 @"enabled": @(c.enabled),
                 @"friendPercent": @((long)round(100 * fmax(0.5, fmin(1.25, c.friendScale)))),
                 @"publicPercent": @((long)round(100 * fmax(0.5, fmin(1.25, c.publicScale)))),
                 @"toolbarPercent": @((long)round(100 * fmax(0.5, fmin(1.5, c.toolbarScale)))),
                 @"attachmentPercent": @((long)round(100 * fmax(0.5, fmin(1.5, c.attachmentScale)))),
                 @"bottomPercent": @((long)round(100 * fmax(0.5, fmin(1.5, c.bottomScale)))),
                 @"menuPercent": @((long)round(100 * fmax(0.5, fmin(1.5, c.menuScale)))),
                 @"globalPercent": @((long)round(100 * fmax(0.5, fmin(1.5, c.globalScale))))},
             @"core": core, @"extra": extra, @"dye": dye, @"visual": ICCVisualRuntimeStatus(),
             @"coreEvidence": @"8.0.54 headers, runtime-guarded",
             @"extraEvidence": @"8.0.78 on-device view structure",
             @"deviceConfirmedVersion": @"8.0.78",
             @"counterScope": @"process-lifetime-saturating-events-not-unique-views",
             @"effectProof": @"submission-and-key-presence-only-not-rendered-pixels-or-visual-success",
             @"visualTechnique": @"additive-presentation-transform-device-confirmed",
             @"privacy": @"no text, pixels, contacts, identifiers or view addresses are read or stored"};
}

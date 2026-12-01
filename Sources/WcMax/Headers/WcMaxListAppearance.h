#pragma once
#import <UIKit/UIKit.h>
#import <math.h>

NS_ASSUME_NONNULL_BEGIN

// A single radius policy for native list cards and the plugin settings surfaces.
// The enable switch still governs WeChat list decoration, not the settings theme.
static inline CGFloat WcMaxConfiguredListRadius(NSUserDefaults *defaults) {
    id raw = [defaults objectForKey:@"kListCornerRadius"];
    if (![raw isKindOfClass:NSNumber.class]) return 18.0;
    double radius = [raw doubleValue];
    return isfinite(radius) ? (CGFloat)MIN(30.0, MAX(0.0, radius)) : 18.0;
}

// Section cards share one policy on root lists and contact/chat details.
static inline CACornerMask WcMaxListSectionCornerMask(NSInteger row,NSInteger rows) {
    if(rows<=0 || row<0 || row>=rows)return 0;
    CACornerMask corners=0;
    if(row==0)corners|=kCALayerMinXMinYCorner|kCALayerMaxXMinYCorner;
    if(row==rows-1)corners|=kCALayerMinXMaxYCorner|kCALayerMaxXMaxYCorner;
    return corners;
}

// First/last rows of a multi-row card have only two rounded corners. Their
// radius need not be halved by row height as if all four corners occupied it.
static inline double WcMaxListEffectiveRadius(double radius,double width,double height,int first,int last) {
    if(!isfinite(radius) || !isfinite(width) || !isfinite(height) || width<=0 || height<=0 || (!first && !last))return 0;
    double limit=fmin(width/2.0,height/((first && last)?2.0:1.0));
    return fmin(fmax(0,radius),limit);
}

#ifdef __cplusplus
extern "C" {
#endif
/** 设置写入后在主线程刷新可见原生列表；不重载数据，不移动会话行。 */
void WcMaxInvalidateNativeListAppearance(void);
void WcMaxRefreshNativeListCorners(UITableView *table);
void WcMaxSetQQCornerBatchActive(UITableView *table, BOOL active);
void WcMaxPrepareQQCornerRow(UITableViewCell *cell, UITableView *table, BOOL first, BOOL last);
void WcMaxSuspendNativeListCornerForCell(UITableViewCell *cell);
#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END

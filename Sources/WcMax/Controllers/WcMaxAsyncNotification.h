#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

// 原工程把跨模块通知封装在这里；列表圆角模块只引用了共入口观察器。
void WcMaxObserveMainCoalesced(NSString *name, id _Nullable object, void (^block)(NSNotification *note));

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END

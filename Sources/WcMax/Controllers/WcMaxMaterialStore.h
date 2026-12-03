#pragma once
#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

// 原工程主题材质仓库模块的通知名。气泡圆角 Hook 监听此通知，在颜色设置
// 写入后刷新可见气泡；本移植保留同名常量，设置页写入颜色后投递该通知。
FOUNDATION_EXPORT NSString * const WcMaxThemeMaterialDidChangeNotification;

#ifdef __cplusplus
}
#endif

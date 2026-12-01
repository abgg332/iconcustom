#pragma once
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

// 从 defaults 读取 NSKeyedUnarchiver 归档的 UIColor（确认制写入），带进程级缓存。
UIColor * _Nullable WCStyleCachedColor(NSUserDefaults * _Nullable defaults, NSString * _Nonnull key);
// 设置写入后清空缓存，保证下一次读取拿到新颜色。
void WCStyleResetColorCache(void);

#ifdef __cplusplus
}
#endif

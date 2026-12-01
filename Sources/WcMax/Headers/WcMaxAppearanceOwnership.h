#pragma once
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

// path == executable after symlink resolution; both resolved by the caller.
BOOL WcMaxImageIsHostExecutable(const char *path, const char *executable);

// 外观归属：判断一个类/视图是否由微信宿主之外（其他插件）创建。
// 原生列表必须由宿主镜像内的类构成，第三方插件的独立页面一律排除。
BOOL WcMaxIsForeignAppearanceClass(Class cls);
BOOL WcMaxIsForeignAppearanceView(UIView *view);

// 原工程的"主题盒子"模块负责页面背景；本移植不含该模块，恒为不存在。
BOOL WcMaxThemeBoxPresent(void);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END

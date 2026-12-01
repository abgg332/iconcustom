#pragma once
#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

// 分组核心在本移植中没有对应功能；返回 0 表示"未启用任何分组模式"，
// 列表模块对 mode==2/3/4 的分支因此全部走原生路径。
NSInteger PPHomeGroupEffectiveMode(void);

#ifdef __cplusplus
}
#endif

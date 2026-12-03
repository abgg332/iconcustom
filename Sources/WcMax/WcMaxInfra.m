// WcMax 列表圆角模块的基础设施实现（对应原工程未随摘录打包的公共部分）。
// 语义与原工程保持一致：宿主镜像判定、外观归属、颜色缓存与合并通知。
#import "Headers/WcMaxAppearanceOwnership.h"
#import "Hooks/WcMaxStyleColorCache.h"
#import "Controllers/WcMaxAsyncNotification.h"
#import "Controllers/WcMaxGroupCore.h"
#import "Controllers/WcMaxMaterialStore.h"
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <string.h>
#import <objc/runtime.h>

NSString * const WcMaxThemeMaterialDidChangeNotification = @"WcMaxThemeMaterialDidChangeNotification";

BOOL WcMaxImageIsHostExecutable(const char *path, const char *executable) {
    if (!path || !executable || !path[0] || !executable[0]) return NO;
    return strcmp(path, executable) == 0;
}

// KVO 动态子类没有独立镜像；与原工程一致，只解开系统 KVO 包装。
static Class WcMaxUnwrapKVOClass(Class cls) {
    while ([NSStringFromClass(cls) hasPrefix:@"NSKVONotifying_"] && class_getSuperclass(cls)) cls = class_getSuperclass(cls);
    return cls;
}

BOOL WcMaxIsForeignAppearanceClass(Class cls) {
    if (!cls) return NO;
    cls = WcMaxUnwrapKVOClass(cls);
    static NSString *executable;
    static NSCache<NSValue *, NSNumber *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        executable = NSBundle.mainBundle.executablePath.stringByResolvingSymlinksInPath;
        cache = [NSCache new];
        cache.countLimit = 512;
    });
    NSValue *key = [NSValue valueWithPointer:(__bridge const void *)cls];
    NSNumber *cached = [cache objectForKey:key];
    if (cached) return !cached.boolValue;
    const char *image = class_getImageName(cls);
    if (!image) return YES;
    NSString *path = [[NSString stringWithUTF8String:image] stringByResolvingSymlinksInPath];
    BOOL owned = WcMaxImageIsHostExecutable(path.UTF8String, executable.UTF8String);
    if (!owned) {
        // 微信拆分到框架的版本：只信任已知原生根页所在的镜像，不信任整个目录。
        for (NSString *name in @[@"NewMainFrameViewController", @"ContactsViewController",
                                 @"FindFriendEntryViewController", @"MoreViewController",
                                 @"NewSettingViewController"]) {
            Class anchor = NSClassFromString(name);
            const char *anchorImage = anchor ? class_getImageName(anchor) : NULL;
            if (anchorImage && [path isEqual:[[NSString stringWithUTF8String:anchorImage] stringByResolvingSymlinksInPath]]) {
                owned = YES;
                break;
            }
        }
    }
    [cache setObject:@(owned) forKey:key];
    return !owned;
}

BOOL WcMaxIsForeignAppearanceView(UIView *view) {
    return view ? WcMaxIsForeignAppearanceClass(object_getClass(view)) : NO;
}

BOOL WcMaxThemeBoxPresent(void) {
    // 原工程的"主题盒子"负责页面背景接管；本移植不含该模块，故恒不存在。
    return NO;
}

void WcMaxObserveMainCoalesced(NSString *name, __unused id object, void (^block)(NSNotification *note)) {
    if (!name || !block) return;
    __block BOOL scheduled = NO;
    __block NSNotification *last = nil;
    [[NSNotificationCenter defaultCenter] addObserverForName:name object:nil queue:nil
        usingBlock:^(NSNotification *note) {
            last = note;
            if (scheduled) return;
            scheduled = YES;
            dispatch_async(dispatch_get_main_queue(), ^{
                scheduled = NO;
                NSNotification *deliver = last;
                last = nil;
                if (deliver) block(deliver);
            });
        }];
}

NSInteger PPHomeGroupEffectiveMode(void) {
    // 分组功能不在本移植范围；0 表示未启用，列表模块走原生路径。
    return 0;
}

// 原工程首页分区模块提供的联动入口；本移植无首页间距功能，保持为空。
void WcMax379HomeTableDidLayout(UITableView *table) { (void)table; }

UIColor *WCStyleCachedColor(NSUserDefaults *defaults, NSString *key) {
    if (!key) return nil;
    static NSCache<NSString *, UIColor *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 256; });
    UIColor *cached = [cache objectForKey:key];
    if (cached) return cached;
    NSData *data = [defaults objectForKey:key];
    if (![data isKindOfClass:NSData.class]) return nil;
    UIColor *color = [NSKeyedUnarchiver unarchivedObjectOfClass:UIColor.class fromData:data error:nil];
    if (color) [cache setObject:color forKey:key];
    return color;
}

void WCStyleResetColorCache(void) {
    static NSCache<NSString *, UIColor *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 256; });
    [cache removeAllObjects];
}

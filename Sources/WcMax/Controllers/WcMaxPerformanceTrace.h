#pragma once
#import <Foundation/Foundation.h>

// Perf sampling is compiled out in this port; the list module calls these
// around the hot table pass. Keep the same call shape as the original module.
typedef NS_ENUM(NSInteger, WcMaxPerformanceCounter) {
    WcMaxPerformanceNativeList = 0,
};

static inline uint64_t WcMaxPerformanceBegin(__unused WcMaxPerformanceCounter counter) { return 0; }
static inline void WcMaxPerformanceEnd(__unused WcMaxPerformanceCounter counter, __unused uint64_t interval) {}

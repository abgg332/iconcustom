#ifndef ICC_POLICY_H
#define ICC_POLICY_H
#include <math.h>
#include <stdbool.h>
#include <stddef.h>
#include <string.h>
/* Portable policy shared by runtime and host-independent tests. */
static inline const char *ICCSkipQualifiers(const char *type) {
    while (type && *type && strchr("rnNoORV", *type)) ++type;
    return type ? type : "";
}
static inline double ICCClampedScale(double scale, double maximum) {
    if (!isfinite(scale)) return 1.0;
    return fmax(0.5, fmin(maximum, scale));
}
static inline int ICCClassify(bool modelIsContact, bool linkageVerified,
                              bool brand, bool normal) {
    if (!modelIsContact || !linkageVerified) return 0;
    return brand ? 2 : (normal ? 1 : 0);
}
typedef struct {
    double x, y, width, height;
    bool visible, hasImage, sameBackgroundImage;
} ICCCarrierCandidate;
/* Select only one visible, centered inner image after excluding an exact full-button background. */
static inline int ICCSelectPanelCarrier(const ICCCarrierCandidate *items, size_t count,
    double px, double py, double pw, double ph) {
    if (!items || !count || count > 16 || !isfinite(px) || !isfinite(py) ||
        !isfinite(pw) || !isfinite(ph) || pw <= 0 || ph <= 0) return -1;
    int selected = -1;
    size_t fullBackgroundCount = 0;
    const double eps = 0.5;
    for (size_t i = 0; i < count; ++i) {
        const ICCCarrierCandidate c = items[i];
        if (!c.visible || !c.hasImage) continue;
        if (!isfinite(c.x) || !isfinite(c.y) || !isfinite(c.width) || !isfinite(c.height) ||
            c.width <= 0 || c.height <= 0) return -1;
        bool fullBackground = c.sameBackgroundImage &&
            fabs(c.x - px) <= eps && fabs(c.y - py) <= eps &&
            fabs(c.width - pw) <= eps && fabs(c.height - ph) <= eps;
        if (fullBackground) {
            if (++fullBackgroundCount != 1) return -1;
            continue;
        }
        if (c.sameBackgroundImage) return -1;
        bool contained = c.x >= px - eps && c.y >= py - eps &&
            c.x + c.width <= px + pw + eps && c.y + c.height <= py + ph + eps;
        bool centered = fabs((c.x + c.width/2) - (px + pw/2)) <= 1.0 &&
            fabs((c.y + c.height/2) - (py + ph/2)) <= 1.0;
        bool inner = c.width >= pw*0.2 && c.height >= ph*0.2 &&
            c.width <= pw*0.75 && c.height <= ph*0.75;
        if (!contained || !centered || !inner || selected >= 0) return -1;
        selected = (int)i;
    }
    return fullBackgroundCount == 1 ? selected : -1;
}
#endif

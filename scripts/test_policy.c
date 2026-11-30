/* Host-independent checks for the portable policy shared by the runtime and tests. */
#include "../Sources/ICCPolicy.h"
#include <stdio.h>

static int failures;
static void check(int condition, const char *name) {
    if (condition) return;
    fprintf(stderr, "FAIL %s\n", name);
    ++failures;
}
static int near(double a, double b) { return fabs(a - b) < 1e-9; }

int main(void) {
    /* scale clamping: non-finite falls back to 1.0, otherwise clamped to [0.5, max] */
    check(near(ICCClampedScale(0.4, 1.5), 0.5), "clamp low");
    check(near(ICCClampedScale(1.0, 1.5), 1.0), "clamp exact");
    check(near(ICCClampedScale(2.0, 1.5), 1.5), "clamp high");
    check(near(ICCClampedScale(1.3, 1.25), 1.25), "clamp avatar cap");
    check(near(ICCClampedScale(0.0 / 0.0, 1.5), 1.0), "clamp nan");
    check(near(ICCClampedScale(1.0 / 0.0, 1.5), 1.0), "clamp inf");

    /* classification: requires contact model + verified linkage */
    check(ICCClassify(true, true, false, true) == 1, "classify normal");
    check(ICCClassify(true, true, true, false) == 2, "classify brand");
    check(ICCClassify(true, true, false, false) == 0, "classify unknown");
    check(ICCClassify(true, true, true, true) == 2, "classify brand wins");
    check(ICCClassify(false, true, false, true) == 0, "classify non-contact");
    check(ICCClassify(true, false, false, true) == 0, "classify unlinked");

    /* carrier selection: exactly one full-button background plus one centered inner image */
    const double w = 100, h = 120;
    ICCCarrierCandidate ok[2] = {
        {0, 0, w, h, true, true, true},
        {40, 48, 20, 24, true, true, false},
    };
    check(ICCSelectPanelCarrier(ok, 2, 0, 0, w, h) == 1, "panel single inner");

    ICCCarrierCandidate noBackground[1] = {{40, 45, 20, 20, true, true, false}};
    check(ICCSelectPanelCarrier(noBackground, 1, 0, 0, w, h) == -1, "panel missing background");

    ICCCarrierCandidate twoBackgrounds[3] = {
        {0, 0, w, h, true, true, true},
        {0, 0, w, h, true, true, true},
        {40, 45, 20, 20, true, true, false},
    };
    check(ICCSelectPanelCarrier(twoBackgrounds, 3, 0, 0, w, h) == -1, "panel two backgrounds");

    ICCCarrierCandidate twoInner[3] = {
        {0, 0, w, h, true, true, true},
        {30, 45, 20, 20, true, true, false},
        {50, 45, 20, 20, true, true, false},
    };
    check(ICCSelectPanelCarrier(twoInner, 3, 0, 0, w, h) == -1, "panel two inner");

    ICCCarrierCandidate tooBig[2] = {
        {0, 0, w, h, true, true, true},
        {5, 5, 90, 90, true, true, false},
    };
    check(ICCSelectPanelCarrier(tooBig, 2, 0, 0, w, h) == -1, "panel oversized inner");

    ICCCarrierCandidate offCenter[2] = {
        {0, 0, w, h, true, true, true},
        {5, 5, 20, 20, true, true, false},
    };
    check(ICCSelectPanelCarrier(offCenter, 2, 0, 0, w, h) == -1, "panel off-center inner");

    ICCCarrierCandidate backgroundElsewhere[2] = {
        {0, 0, w, h, true, true, false},
        {40, 45, 20, 20, true, true, false},
    };
    check(ICCSelectPanelCarrier(backgroundElsewhere, 2, 0, 0, w, h) == -1, "panel background mismatch");

    ICCCarrierCandidate hidden[2] = {
        {0, 0, w, h, true, true, true},
        {40, 45, 20, 20, false, true, false},
    };
    check(ICCSelectPanelCarrier(hidden, 2, 0, 0, w, h) == -1, "panel hidden inner");

    check(ICCSelectPanelCarrier(NULL, 2, 0, 0, w, h) == -1, "panel null");
    check(ICCSelectPanelCarrier(ok, 0, 0, 0, w, h) == -1, "panel empty");
    check(ICCSelectPanelCarrier(ok, 2, 0, 0, 0, h) == -1, "panel zero width");

    if (failures) { fprintf(stderr, "%d policy failure(s)\n", failures); return 1; }
    printf("policy ok\n");
    return 0;
}

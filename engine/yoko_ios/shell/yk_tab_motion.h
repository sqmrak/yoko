#ifndef YOKO_IOS_SHELL_YK_TAB_MOTION_H
#define YOKO_IOS_SHELL_YK_TAB_MOTION_H

#include <math.h>

static inline int yk_tab_dismiss(double width, double dx, double velocity) {
    if (width <= 0 || dx * velocity < -5000)
        return 0;
    return fabs(dx) >= width * 0.42 ||
           (fabs(dx) >= 16 && fabs(velocity) >= 750 && dx * velocity > 0);
}

#endif

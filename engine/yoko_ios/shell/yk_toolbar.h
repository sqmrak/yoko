#ifndef YOKO_IOS_SHELL_YK_TOOLBAR_H
#define YOKO_IOS_SHELL_YK_TOOLBAR_H

static inline int yk_zoom_percent(double x, double width) {
    if (width <= 8)
        return 100;
    double fraction = (x - 4) / (width - 8);
    if (fraction <= 0)
        return 50;
    if (fraction >= 1)
        return 200;
    return 50 + 5 * (int)(fraction * 30 + 0.5);
}

static inline double yk_overlay_position(double fraction, double space) {
    if (space <= 0 || !(fraction > 0))
        return 0;
    return fraction < 1 ? fraction * space : space;
}

static inline double yk_edge_progress(double width, double pull) {
    double threshold = width < 400 ? width * 0.3 : 120;
    if (pull <= 0 || threshold <= 0)
        return 0;
    return pull >= threshold ? 1 : pull / threshold;
}

static inline int yk_site_icon_target(double scale) {
    return scale >= 3 ? 120 : scale >= 2 ? 80 : 40;
}

static inline int yk_site_icon_fits(int width, int height, int current) {
    return width == height && width >= 16 && width <= 128 && width > current;
}

static inline double yk_search_progress(double scroll, double search_top) {
    /* UIKit reports a zero frame before the first home layout */
    if (search_top <= 0)
        return 0;
    double start = search_top - 16;
    if (scroll <= start)
        return 0;
    if (scroll >= start + 64)
        return 1;
    return (scroll - start) / 64;
}

static inline int yk_wide_toolbar(int tablet, double width) {
    return tablet && width >= 700;
}

static inline int yk_home_buttons(int classic, int wide, int new_tab, int editing) {
    return new_tab && !editing && (classic || !wide);
}

static inline double yk_home_top(int landscape, double height, double logo_height) {
    /* leave room for the search field, both actions and a row of sites */
    double top = landscape ? (height - logo_height - 270) * 0.4 : height * 0.06;
    if (!landscape && top > 62)
        return 62;
    return top < 12 ? 12 : top;
}

static const int YKTabGap = 6;

static inline double yk_strip_tab_width(double width, unsigned count) {
    if (!count)
        return 0;
    double each = (width - 16 - YKTabGap * (count - 1)) / count;
    return each < 132 ? 132 : each > 232 ? 232 : each;
}

static inline int yk_grid_columns(double width) {
    int columns = (int)(width / 190);
    return columns < 2 ? 2 : columns > 5 ? 5 : columns;
}

static inline int yk_toolbar_slot(double width) {
    return width >= 360 ? 48 : 44;
}

static inline int yk_tab_count_overflows(unsigned count) {
    return count >= 10;
}

/* leave half a command visible when more rows follow below the fold */
static inline double yk_menu_height(double content, double available, double preview) {
    if (content <= available)
        return content;
    if (preview > 0 && preview <= available)
        return preview;
    return available;
}

/* a reversal starts at the last turning point, even after a long drag */
static inline int yk_toolbar_hidden(int hidden, double y, double delta, double *travel) {
    if (y <= 0) {
        *travel = 0;
        return 0;
    }
    *travel += hidden ? -delta : delta;
    if (*travel < 0)
        *travel = 0;
    if (*travel <= (hidden ? 16 : 32))
        return hidden;
    *travel = 0;
    return !hidden;
}

#endif

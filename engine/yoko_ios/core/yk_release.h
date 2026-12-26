#ifndef YOKO_IOS_CORE_YK_RELEASE_H
#define YOKO_IOS_CORE_YK_RELEASE_H

#ifdef __cplusplus
extern "C" {
#endif

/* returns -1 for an invalid version, 0 for current or older, 1 for newer */
int yk_release_newer(const char *installed, const char *tag);

#ifdef __cplusplus
}
#endif
#endif

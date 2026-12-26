#ifndef YOKO_IOS_CORE_YK_JIT_START_H
#define YOKO_IOS_CORE_YK_JIT_START_H

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include <string>

namespace yoko {

// iOS can terminate the process on the first write to executable memory
inline bool BeginJitStart(const std::string &data) {
    const std::string path = data + "/jit-starting";
    int fd = open(path.c_str(), O_WRONLY | O_CREAT | O_EXCL, 0600);
    if (fd >= 0 && close(fd) == 0)
        return true;
    fprintf(stderr, "yoko: cannot mark JIT startup: %s\n", strerror(errno));
    return false;
}

inline void EndJitStart(const std::string &data) {
    if (unlink((data + "/jit-starting").c_str()) != 0 && errno != ENOENT)
        fprintf(stderr, "yoko: cannot clear JIT startup: %s\n", strerror(errno));
}

inline bool JitDisabled(const std::string &data) {
    const std::string disabled = data + "/jitless";
    if (rename((data + "/jit-starting").c_str(), disabled.c_str()) == 0) {
        fprintf(stderr, "yoko: previous V8 startup interrupted, disabling JIT\n");
        return true;
    }
    if (errno != ENOENT) {
        fprintf(stderr, "yoko: cannot recover JIT setting: %s\n", strerror(errno));
        return true;
    }
    if (access(disabled.c_str(), F_OK) == 0)
        return true;
    if (errno == ENOENT)
        return false;
    fprintf(stderr, "yoko: cannot read JIT setting: %s\n", strerror(errno));
    return true;
}

}  // namespace yoko

#endif

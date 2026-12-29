#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdarg.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#include "compat.h"

#undef dirfd
YK_HIDDEN int dirfd(DIR *stream) {
    YK_SYSTEM(dirfd);
    return yk_system ? yk_system(stream) : stream->__dd_fd;
}

static int yk_directory_name(int fd, char *name, size_t capacity, struct stat *info) {
    if (fstat(fd, info) != 0)
        return -1;
    if (!S_ISDIR(info->st_mode)) {
        errno = ENOTDIR;
        return -1;
    }
    /* F_GETPATH has no length parameter */
    if (capacity < PATH_MAX) {
        errno = ENAMETOOLONG;
        return -1;
    }
    return fcntl(fd, F_GETPATH, name);
}

YK_HIDDEN DIR *fdopendir(int fd) {
    YK_SYSTEM(fdopendir);
    if (yk_system)
        return yk_system(fd);

    char name[PATH_MAX];
    struct stat original, opened;
    if (yk_directory_name(fd, name, sizeof(name), &original) < 0)
        return NULL;
    DIR *stream = opendir(name);
    if (!stream)
        return NULL;
    /* a rename between F_GETPATH and opendir must not switch directories */
    int error = 0;
    if (fstat(dirfd(stream), &opened) < 0)
        error = errno;
    else if (original.st_dev != opened.st_dev || original.st_ino != opened.st_ino)
        error = ESTALE;
    else if (close(fd) < 0)
        error = errno;
    if (!error)
        return stream;
    closedir(stream);
    errno = error;
    return NULL;
}

struct yk_relative_path {
    char storage[PATH_MAX];
    const char *name;
};

static int yk_resolve_at(struct yk_relative_path *result, int fd, const char *name) {
    if (!name || !*name) {
        errno = name ? ENOENT : EFAULT;
        return -1;
    }
    if (name[0] == '/' || fd == AT_FDCWD) {
        result->name = name;
        return 0;
    }

    /* changing cwd would also redirect other Chromium threads */
    struct stat info;
    char *base = result->storage;
    size_t capacity = sizeof(result->storage);
    if (yk_directory_name(fd, base, capacity, &info) < 0)
        return -1;
    size_t end = strnlen(base, capacity);
    if (end && end < capacity && base[end - 1] != '/')
        base[end++] = '/';
    size_t length = strnlen(name, capacity - end);
    if (length == capacity - end) {
        errno = ENAMETOOLONG;
        return -1;
    }
    memcpy(base + end, name, length + 1);
    result->name = base;
    return 0;
}

YK_HIDDEN int fstatat(int fd, const char *name, struct stat *info, int options) {
    YK_SYSTEM(fstatat);
    if (yk_system)
        return yk_system(fd, name, info, options);
    if (options != 0 && options != AT_SYMLINK_NOFOLLOW) {
        errno = EINVAL;
        return -1;
    }
    struct yk_relative_path path;
    if (yk_resolve_at(&path, fd, name))
        return -1;
    return options ? lstat(path.name, info) : stat(path.name, info);
}

YK_HIDDEN ssize_t readlinkat(int fd, const char *name, char *output, size_t capacity) {
    YK_SYSTEM(readlinkat);
    if (yk_system)
        return yk_system(fd, name, output, capacity);
    struct yk_relative_path path;
    return yk_resolve_at(&path, fd, name) ? -1 : readlink(path.name, output, capacity);
}

YK_HIDDEN int openat(int fd, const char *name, int flags, ...) {
    YK_SYSTEM(openat);
    if (yk_system && !(flags & O_CREAT))
        return yk_system(fd, name, flags);
    mode_t permissions = 0;
    if (flags & O_CREAT) {
        va_list args;
        va_start(args, flags);
        permissions = (mode_t)va_arg(args, int);
        va_end(args);
    }
    if (yk_system)
        return yk_system(fd, name, flags, permissions);
    struct yk_relative_path path;
    return yk_resolve_at(&path, fd, name) ? -1 : open(path.name, flags, permissions);
}

YK_HIDDEN int mkdirat(int fd, const char *name, mode_t permissions) {
    YK_SYSTEM(mkdirat);
    if (yk_system)
        return yk_system(fd, name, permissions);
    struct yk_relative_path path;
    return yk_resolve_at(&path, fd, name) ? -1 : mkdir(path.name, permissions);
}

YK_HIDDEN int unlinkat(int fd, const char *name, int options) {
    YK_SYSTEM(unlinkat);
    if (yk_system)
        return yk_system(fd, name, options);
    if (options != 0 && options != AT_REMOVEDIR) {
        errno = EINVAL;
        return -1;
    }
    struct yk_relative_path path;
    if (yk_resolve_at(&path, fd, name))
        return -1;
    return options ? rmdir(path.name) : unlink(path.name);
}

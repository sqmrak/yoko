#ifndef YOKO_IOS_SHELL_YK_STARTUP_H
#define YOKO_IOS_SHELL_YK_STARTUP_H

using YokoEntry = int (*)(int, const char **);
int YokoRun(int argc, char **argv, bool interpreter_only, YokoEntry entry);

#endif

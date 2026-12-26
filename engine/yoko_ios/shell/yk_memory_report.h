#ifndef YOKO_IOS_SHELL_YK_MEMORY_REPORT_H
#define YOKO_IOS_SHELL_YK_MEMORY_REPORT_H

namespace yoko {

/* writes the process's memory and the device's page counts to the engine log */
void LogMemory(const char *when);
unsigned VirtualMemoryMB();

}  // namespace yoko

#endif

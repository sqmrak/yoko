#include "yoko_ios/shell/yk_memory_report.h"

#include <mach/mach.h>
#include <mach/vm_statistics.h>
#include <sys/sysctl.h>
#include <unistd.h>

#include "base/logging.h"

namespace yoko {

static bool TaskMemory(mach_task_basic_info_data_t &basic) {
    mach_msg_type_number_t basic_count = MACH_TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO,
                  reinterpret_cast<task_info_t>(&basic),
                  &basic_count) != KERN_SUCCESS) {
        LOG(WARNING) << "yoko: memory report failed";
        return false;
    }
    return true;
}

unsigned VirtualMemoryMB() {
    mach_task_basic_info_data_t basic = {};
    return TaskMemory(basic) ? basic.virtual_size / (1024 * 1024) : 0;
}

void LogMemory(const char *when) {
    mach_task_basic_info_data_t basic = {};
    if (!TaskMemory(basic))
        return;
    vm_statistics_data_t pages = {};
    mach_msg_type_number_t page_count = HOST_VM_INFO_COUNT;
    kern_return_t page_result =
        host_statistics(mach_host_self(), HOST_VM_INFO,
                        reinterpret_cast<host_info_t>(&pages), &page_count);
    uint64_t free_bytes = page_result == KERN_SUCCESS
        ? (uint64_t)pages.free_count * (uint64_t)vm_page_size
        : 0;

    uint64_t physical = 0;
    size_t length = sizeof(physical);
    if (sysctlbyname("hw.memsize", &physical, &length, nullptr, 0) != 0)
        physical = 0;

    LOG(WARNING) << "yoko: memory (" << (when ? when : "report") << "): "
                 << "resident " << basic.resident_size / (1024 * 1024)
                 << " MB, virtual " << basic.virtual_size / (1024 * 1024)
                 << " MB, free pages " << free_bytes / (1024 * 1024)
                 << " MB, physical " << physical / (1024 * 1024) << " MB";
}

}  // namespace yoko

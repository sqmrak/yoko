#include "yoko_ios/core/yk_jit_start.h"
#include "yoko_ios/shell/yk_memory_budget.h"

#include <CoreFoundation/CoreFoundation.h>
#include <libkern/OSCacheControl.h>
#include <mach-o/dyld.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <sys/utsname.h>
#include <sys/wait.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include <string>
#include <utility>
#include <vector>

extern "C" int ContentAppMain(int argc, const char **argv);

namespace {

const char *kEnabledFeatures =
    "EnableTLS13EarlyData,SpdyHeadersToHttpResponseUseBuilder,"
    "IgnoreDuplicateNavs,AsyncBeforeUnload,ProcessHtmlDataImmediately,"
    "AvoidUnnecessaryForcedLayoutMeasurements,"
    "V8MemoryPoolReleaseOnMallocFailures,ANGLEPerContextBlobCache,"
    // keep offscreen tiles from competing with visible layers on the EAGL queue
    "SmallerInterestArea:size_in_pixels/1200";

const char *kDisabledFeatures =
    "MemoryCacheStrongReference,NavigationPredictor,"
    "PartitionAllocUseDenserDistribution,"
    "PrivacySandboxAdsAPIsM1Override,Fledge,InterestGroupStorage,"
    "BrowsingTopics,SharedStorageAPI,ConversionMeasurement,"
    "PrivateAggregationApi,FencedFrames,DIPS,"
    "UpdatedDeviceMemoryLimitsFor2026,"
    "CanvasResourceIsWebGPUCompatible,"
    "FallbackToSWIfGLES3NotSupported,GpuPersistentCache";

bool Exists(const std::string &path) {
    return !path.empty() && access(path.c_str(), F_OK) == 0;
}

bool MakeDirectory(const std::string &path, mode_t mode) {
    if (path.empty())
        return false;
    if (mkdir(path.c_str(), mode) == 0)
        return true;
    return errno == EEXIST;
}

bool MakeOneLevel(const std::string &path) {
    if (MakeDirectory(path, 0700))
        return true;
    fprintf(stderr, "yoko: %s: %s\n", path.c_str(), strerror(errno));
    return false;
}

std::string ExecutablePath(const char *argument) {
    char path[1024];
    uint32_t size = sizeof(path);
    if (_NSGetExecutablePath(path, &size) == 0) {
        char real[1024];
        if (realpath(path, real))
            return real;
        return path;
    }
    return argument ? argument : "";
}

std::string HomeDirectory() {
    const char *home = getenv("HOME");
    return home && home[0] ? home : "";
}

bool StartsWith(const std::string &text, const char *prefix) {
    size_t length = strlen(prefix);
    return text.size() >= length && text.compare(0, length, prefix) == 0;
}

bool InstalledInApplications(const std::string &exe) {
    return StartsWith(exe, "/Applications/") ||
           StartsWith(exe, "/var/jb/Applications/") ||
           StartsWith(exe, "/var/stash/Applications/");
}

std::string DataDirectory(const std::string &exe, const std::string &home) {
    if (home.empty())
        return "/tmp/yoko";
    if (InstalledInApplications(exe))
        return home + "/Library/Yoko";
    return home + "/Documents/Yoko";
}

std::string CacheDirectory(const std::string &home) {
    if (home.empty())
        return "/tmp/yoko/cache";
    return home + "/Library/Caches/com.sqmrak.yoko";
}

uint64_t PhysicalBytes() {
    uint64_t value = 0;
    size_t length = sizeof(value);
    if (sysctlbyname("hw.memsize", &value, &length, nullptr, 0) != 0)
        return 0;
    return value;
}

unsigned ActiveCores() {
    unsigned cores = 0;
    size_t length = sizeof(cores);
    if (sysctlbyname("hw.activecpu", &cores, &length, nullptr, 0) != 0 || !cores)
        return 1;
    return cores;
}

bool IsPad() {
    utsname name;
    return uname(&name) == 0 && strncmp(name.machine, "iPad", 4) == 0;
}

enum class CodeMode { kAnywhere, kJitRegion, kNone };

const char *ModeName(CodeMode mode) {
    switch (mode) {
    case CodeMode::kAnywhere: return "anywhere";
    case CodeMode::kJitRegion: return "region";
    case CodeMode::kNone: return "none";
    }
    return "none";
}

#ifndef MAP_JIT
#define MAP_JIT 0x800
#endif

void WriteCode(void *memory, int value) {
    uint32_t *code = static_cast<uint32_t *>(memory);
#if defined(__arm64__)
    code[0] = 0x52800000u | (static_cast<uint32_t>(value & 0xFFFF) << 5);
    code[1] = 0xD65F03C0u;
#elif defined(__arm__)
    code[0] = 0xE3A00000u | static_cast<uint32_t>(value & 0xFF);
    code[1] = 0xE12FFF1Eu;
#else
    code[0] = 0;
    code[1] = 0;
#endif
    sys_icache_invalidate(memory, 2 * sizeof(*code));
}

int RunCode(void *memory, int value) {
#if defined(__arm__) || defined(__arm64__)
    return reinterpret_cast<int (*)()>(memory)() == value ? 0 : 2;
#else
    (void)memory;
    (void)value;
    return 2;
#endif
}

#if defined(__arm__) && !defined(__arm64__)
int ProbeMappedRwx() {
    void *memory = mmap(nullptr, 16384, PROT_READ | PROT_WRITE | PROT_EXEC,
                        MAP_PRIVATE | MAP_ANON, -1, 0);
    if (memory == MAP_FAILED)
        return 1;
    WriteCode(memory, 7);
    return RunCode(memory, 7);
}

int ProbeMadeRwx() {
    void *memory = mmap(nullptr, 16384, PROT_READ | PROT_WRITE,
                        MAP_PRIVATE | MAP_ANON, -1, 0);
    if (memory == MAP_FAILED)
        return 1;
    WriteCode(memory, 9);
    if (mprotect(memory, 16384, PROT_READ | PROT_EXEC) != 0)
        return 1;
    if (RunCode(memory, 9) != 0)
        return 2;
    if (mprotect(memory, 16384, PROT_READ | PROT_WRITE) != 0)
        return 1;
    WriteCode(memory, 11);
    if (mprotect(memory, 16384, PROT_READ | PROT_EXEC) != 0)
        return 1;
    return RunCode(memory, 11);
}

#endif

int ProbeMappedJit() {
    void *memory = mmap(nullptr, 16384, PROT_READ | PROT_WRITE | PROT_EXEC,
                        MAP_PRIVATE | MAP_ANON | MAP_JIT, -1, 0);
    if (memory == MAP_FAILED)
        return 1;
    WriteCode(memory, 13);
    return RunCode(memory, 13);
}

/* each probe is a child, because an execute that the kernel refuses can leave
   the process in a fault loop that never returns
   dear kernel, can i run this? blink twice if you can still hear me */
int RunProbeInChild(int (*probe)()) {
    pid_t child = fork();
    if (child < 0)
        return -3;
    if (child == 0) {
        int result = probe();
        _exit(result & 0x7f);
    }
    for (int waited = 0; waited < 1000; ++waited) {
        int status = 0;
        pid_t done = waitpid(child, &status, WNOHANG);
        if (done == child) {
            if (WIFEXITED(status))
                return WEXITSTATUS(status) == 0 ? 0 : 1;
            return 2;
        }
        if (done < 0 && errno != EINTR)
            return -3;
        usleep(1000);
    }
    kill(child, SIGKILL);
    int status = 0;
    while (waitpid(child, &status, 0) < 0) {
        if (errno != EINTR)
            return -3;
    }
    return -2;
}

CodeMode ProbeCode() {
#if defined(__arm64__)
    // gin reserves V8 code through MAP_JIT on arm64, even when plain RWX works
    return RunProbeInChild(&ProbeMappedJit) == 0 ? CodeMode::kJitRegion : CodeMode::kNone;
#elif defined(__arm__)
    int mapped = RunProbeInChild(&ProbeMappedRwx);
    if (mapped == -3)
        return CodeMode::kNone;
    if (mapped == 0 && RunProbeInChild(&ProbeMadeRwx) == 0)
        return CodeMode::kAnywhere;
    return RunProbeInChild(&ProbeMappedJit) == 0 ? CodeMode::kJitRegion : CodeMode::kNone;
#else
    return CodeMode::kAnywhere;
#endif
}

void ReadFlags(const std::string &path, std::vector<std::string> *switches) {
    FILE *file = fopen(path.c_str(), "r");
    if (!file)
        return;
    char line[1024];
    while (fgets(line, sizeof(line), file)) {
        std::string text(line);
        while (!text.empty() &&
               (text.back() == '\n' || text.back() == '\r' || text.back() == ' '))
            text.pop_back();
        if (text.rfind("--", 0) == 0)
            switches->push_back(text);
    }
    fclose(file);
}

void RotateLogs(const std::string &data) {
    const std::string old3 = data + "/yoko.previous-3.log";
    const std::string old2 = data + "/yoko.previous-2.log";
    const std::string old1 = data + "/yoko.previous.log";
    const std::string log = data + "/yoko.log";
    rename(old2.c_str(), old3.c_str());
    rename(old1.c_str(), old2.c_str());
    rename(log.c_str(), old1.c_str());
}

}  // namespace

int main(int argc, char **argv) {
    std::string exe = ExecutablePath(argv[0]);
    std::string home = HomeDirectory();
    std::string data = DataDirectory(exe, home);
    std::string cache = CacheDirectory(home);
    MakeOneLevel(data);
    MakeOneLevel(cache);
    MakeOneLevel(data + "/profile");
    if (setenv("YOKO_DATA", data.c_str(), 1) != 0) {
        perror("yoko: YOKO_DATA");
        return 1;
    }
    setenv("YOKO_CACHES", cache.c_str(), 1);
    RotateLogs(data);

    std::vector<std::string> switches;
    switches.push_back("--single-process");
    switches.push_back("--in-process-gpu");
    switches.push_back("--enable-logging");
    switches.push_back(std::string("--log-file=") + data + "/yoko.log");
    bool debug = Exists(data + "/debug") ||
        CFPreferencesGetAppBooleanValue(CFSTR("YKDebugOverlay"), kCFPreferencesCurrentApplication, nullptr);
    switches.push_back(debug ? "--log-level=0" : "--log-level=1");
    switches.push_back("--autoplay-policy=no-user-gesture-required");
    switches.push_back("--disable-lcd-text");
    switches.push_back(std::string("--user-data-dir=") + data + "/profile");
    switches.push_back(std::string("--kept-web-fonts=") + cache + "/Web Fonts");
    switches.push_back(std::string("--enable-features=") + kEnabledFeatures);
    switches.push_back(std::string("--disable-features=") + kDisabledFeatures);
    switches.push_back("--disable-back-forward-cache");

    uint64_t memory = PhysicalBytes();
    bool little = memory > 0 && memory <= 384ull * 1024 * 1024;
    const unsigned cores = ActiveCores();
    bool low_end = true;
    bool small_gpu = little;
    bool limit_sgx_memory = false;
#if defined(__arm__) && !defined(__arm64__)
    limit_sgx_memory = yk_limit_sgx_memory(kCFCoreFoundationVersionNumber,
                               kCFCoreFoundationVersionNumber_iOS_6_0,
                               kCFCoreFoundationVersionNumber_iOS_7_0);
    if (yk_small_address_space(memory)) {
        small_gpu = true;
    }
#elif defined(__arm64__)
    low_end = !yk_large_heap(memory);
#endif
    switches.push_back(little ? "--mse-video-buffer-size-limit-mb=8"
                              : "--mse-video-buffer-size-limit-mb=30");
    switches.push_back(little ? "--mse-audio-buffer-size-limit-mb=1"
                              : "--mse-audio-buffer-size-limit-mb=4");
    if (!little && yk_small_address_space(memory)) {
        switches.pop_back();
        switches.pop_back();
        switches.push_back("--mse-video-buffer-size-limit-mb=15");
        switches.push_back("--mse-audio-buffer-size-limit-mb=2");
    }
    switches.push_back("--max-active-webgl-contexts=8");
    if (low_end && !Exists(data + "/nolowend")) {
        switches.push_back("--enable-low-end-device-mode");
        if (!little)
            switches.push_back("--disable-rgba-4444-textures");
    }
    if (Exists(data + "/nogpu")) {
        switches.push_back("--disable-gpu");
        switches.push_back("--disable-gpu-compositing");
    } else {
        switches.push_back("--disable-skia-graphite");
        // CPU raster requests client-buffer surfaces that the EAGL backend cannot create
        switches.push_back("--enable-gpu-rasterization");
        switches.push_back("--ignore-gpu-blocklist");
        switches.push_back("--disable-gpu-memory-buffer-compositor-resources");
        switches.push_back("--disable-gpu-memory-buffer-video-frames");
        // bound speculative tile work while Blink and V8 share the same process
        if (small_gpu || cores < 4)
            switches.push_back("--num-raster-threads=1");
        else
            switches.push_back("--num-raster-threads=2");
        switches.push_back(low_end ? "--gpu-disk-cache-size-kb=1024"
                                   : "--gpu-disk-cache-size-kb=4096");
        if (small_gpu) {
            switches.push_back("--force-gpu-mem-available-mb=16");
            switches.push_back("--force-gpu-mem-discardable-limit-mb=8");
        } else if (!limit_sgx_memory && memory >= 1536ull * 1024 * 1024) {
            switches.push_back("--force-gpu-mem-available-mb=144");
            switches.push_back("--force-gpu-mem-discardable-limit-mb=72");
        } else if (!limit_sgx_memory && memory >= 768ull * 1024 * 1024) {
            switches.push_back("--force-gpu-mem-available-mb=96");
            switches.push_back("--force-gpu-mem-discardable-limit-mb=48");
        } else {
            switches.push_back("--force-gpu-mem-available-mb=48");
            switches.push_back("--force-gpu-mem-discardable-limit-mb=24");
        }
    }
    if (!IsPad())
        switches.push_back("--enable-blink-features=VideoFullscreenOrientationLock");
#if defined(__arm__) && !defined(__arm64__)
    switches.push_back("--disable-quic");
#endif

    CFBundleRef bundle = CFBundleGetMainBundle();
    bool interpreter = bundle && CFBundleGetValueForInfoDictionaryKey(
        bundle, CFSTR("YKInterpreterBuild")) == kCFBooleanTrue;
    const bool disabled = interpreter || yoko::JitDisabled(data);
    CodeMode mode = disabled ? CodeMode::kNone : ProbeCode();
    // a user who disabled JIT can request a fresh probe on the next launch
    const char *capability = disabled && !interpreter ? "off" : ModeName(mode);
    if (setenv("YOKO_JIT_MODE", capability, 1) != 0) {
        perror("yoko: YOKO_JIT_MODE");
        return 1;
    }
    fprintf(stderr, "yoko: code mode %s\n", capability);
    std::string js_flags;
    const bool jitless = mode == CodeMode::kNone;
    if (jitless)
        js_flags = "--jitless";
#if defined(__arm__) && !defined(__arm64__)
    else if (mode == CodeMode::kJitRegion)
        js_flags = "--jit-region-mb=64";
    // pooled V8 pages compete with shared response buffers on 32-bit iOS
    if (!js_flags.empty())
        js_flags += " ";
    // compiling regexp bytecode into armv7 code can exhaust executable pages even after the last gc
    js_flags += "--no-memory-pool --regexp-interpret-all";
    js_flags += yk_armv7_v8_flags(memory, !jitless && mode == CodeMode::kAnywhere);
#elif defined(__arm64__)
    if (!jitless)
        js_flags = yk_arm64_v8_flags(memory, cores);
#endif
    // local flags must not override jitless or the fixed armv7 code region
    if (mode != CodeMode::kAnywhere)
        ReadFlags(data + "/flags", &switches);
    if (!js_flags.empty())
        switches.push_back("--js-flags=" + js_flags);
    if (mode == CodeMode::kAnywhere)
        ReadFlags(data + "/flags", &switches);
    switches.push_back("about:blank");

    std::vector<const char *> arguments;
    arguments.reserve(static_cast<size_t>(argc) + switches.size() + 1);
    for (int index = 0; index < argc; ++index)
        arguments.push_back(argv[index]);
    for (const std::string &sw : switches)
        arguments.push_back(sw.c_str());
    arguments.push_back(nullptr);
    return ContentAppMain(static_cast<int>(arguments.size()) - 1,
                          arguments.data());
}

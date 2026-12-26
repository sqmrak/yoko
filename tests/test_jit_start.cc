#include "yk_jit_start.h"

#include <cassert>
#include <cstdlib>

int main() {
    char directory[] = "/tmp/yoko-jit-XXXXXX";
    assert(mkdtemp(directory));
    const std::string data(directory);
    assert(!yoko::JitDisabled(data));
    assert(yoko::BeginJitStart(data));
    yoko::EndJitStart(data);
    assert(!yoko::JitDisabled(data));

    assert(yoko::BeginJitStart(data));
    assert(!yoko::BeginJitStart(data));
    assert(yoko::JitDisabled(data));
    assert(yoko::JitDisabled(data));
    assert(unlink((data + "/jitless").c_str()) == 0);
    assert(!yoko::JitDisabled(data));
    assert(rmdir(directory) == 0);
    assert(!yoko::BeginJitStart(data));
    return 0;
}

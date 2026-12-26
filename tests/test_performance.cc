#include "yk_performance.h"

#include <cassert>
#include <thread>

static void compile_code() {
    for (unsigned i = 0; i < 10000; ++i)
        yoko::RecordCode(yoko::Maglev);
}

int main() {
    assert(!yoko::measuring.load());
    std::thread worker(compile_code);
    compile_code();
    worker.join();
    assert(yoko::compiled[yoko::Maglev].load() == 20000);
    assert(yoko::compiled[yoko::TurboFan].load() == 0);
    yoko::RecordTime(yoko::Collection, 12);
    yoko::RecordTime(yoko::Collection, 21);
    yoko::RecordTime(yoko::Layout, 75);
    assert(yoko::collections.exchange(0) == 2);
    assert(yoko::micros[yoko::Collection].exchange(0) == 33);
    assert(yoko::micros[yoko::Collection].load() == 0);
    assert(yoko::micros[yoko::Layout].load() == 75);
    assert(yoko::micros[yoko::Style].load() == 0);
    return 0;
}

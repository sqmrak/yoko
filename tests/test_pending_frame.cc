#include "yk_pending_frame.h"

#include <atomic>
#include <cassert>
#include <memory>
#include <thread>

struct Image {
    unsigned sequence;
    std::atomic<unsigned> releases{0};
};

static void release_image(Image* image) {
    assert(image->releases.fetch_add(1) == 0);
}

using Slot = yoko::PendingFrame<Image*, release_image>;

int main() {
    Image first{1}, last{2}, cancelled{3}, abandoned{4};
    auto slot = std::make_shared<Slot>();
    assert(slot->Submit(&first));
    assert(!slot->Submit(&last));
    assert(first.releases == 1);
    Image* visible = slot->Take();
    assert(visible == &last);
    release_image(visible);
    assert(slot->Submit(&cancelled));
    auto callback = slot;
    slot->Cancel();
    slot.reset();
    assert(!callback->Take());
    assert(cancelled.releases == 1);
    assert(callback->Submit(&abandoned));
    callback.reset();
    assert(abandoned.releases == 1);

    Slot frames;
    constexpr unsigned count = 50000;
    auto images = std::make_unique<Image[]>(count);
    std::atomic<unsigned> queued{0};
    std::atomic<bool> done{false};
    std::thread producer([&] {
        for (unsigned i = 0; i < count; ++i) {
            images[i].sequence = i + 1;
            if (frames.Submit(&images[i]))
                ++queued;
        }
        done = true;
    });
    unsigned shown = 0;
    while (!done || queued) {
        if (!queued) {
            std::this_thread::yield();
            continue;
        }
        --queued;
        Image* next = frames.Take();
        assert(next && next->sequence > shown);
        shown = next->sequence;
        release_image(next);
    }
    producer.join();
    assert(shown == count);
    for (unsigned i = 0; i < count; ++i)
        assert(images[i].releases == 1);
}

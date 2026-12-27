#ifndef YOKO_IOS_CORE_YK_PENDING_FRAME_H
#define YOKO_IOS_CORE_YK_PENDING_FRAME_H

#include <atomic>

namespace yoko {

template <typename Image, void (*Release)(Image)>
class PendingFrame {
 public:
    ~PendingFrame() { Cancel(); }

    // the first frame queues a main-thread callback, later frames replace its image
    bool Submit(Image image) {
        Image stale = image_.exchange(image);
        if (!stale)
            return true;
        Release(stale);
        return false;
    }

    Image Take() { return image_.exchange(nullptr); }

    void Cancel() {
        if (Image image = Take())
            Release(image);
    }

 private:
    std::atomic<Image> image_{nullptr};
};

}  // namespace yoko

#endif

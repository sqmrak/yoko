#ifndef YOKO_IOS_SHELL_YK_BLINK_TIME_H
#define YOKO_IOS_SHELL_YK_BLINK_TIME_H

#include "base/time/time.h"
#include "yoko_ios/core/yk_performance.h"

namespace yoko {

inline base::TimeTicks StartMeasurement() {
    return measuring.load(std::memory_order_relaxed) ? base::TimeTicks::Now() : base::TimeTicks();
}

inline void FinishMeasurement(Phase phase, base::TimeTicks start) {
    if (!start.is_null())
        RecordTime(phase, (base::TimeTicks::Now() - start).InMicroseconds());
}

class BlinkTime {
public:
    explicit BlinkTime(Phase phase) : phase_(phase), start_(StartMeasurement()) {}
    ~BlinkTime() { FinishMeasurement(phase_, start_); }

private:
    Phase phase_;
    base::TimeTicks start_;
};

}  // namespace yoko

#endif

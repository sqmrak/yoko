#include <assert.h>
#include <pthread.h>
#include <stddef.h>

void _tlv_atexit(void (*function)(void *), void *object);

struct trace {
    unsigned count;
    unsigned calls[3];
};

static void record(void *context, unsigned call) {
    struct trace *trace = context;
    assert(trace->count < 3);
    trace->calls[trace->count++] = call;
}

static void oldest(void *context) { record(context, 1); }
static void nested(void *context) { record(context, 3); }

static void newest(void *context) {
    record(context, 2);
    _tlv_atexit(nested, context);
}

static void *worker(void *context) {
    _tlv_atexit(oldest, context);
    _tlv_atexit(newest, context);
    return NULL;
}

int main(void) {
    struct trace traces[4] = {0};
    pthread_t threads[4];
    for (size_t i = 0; i < 4; ++i)
        assert(!pthread_create(&threads[i], NULL, worker, &traces[i]));
    for (size_t i = 0; i < 4; ++i) {
        assert(!pthread_join(threads[i], NULL));
        assert(traces[i].count == 3);
        assert(traces[i].calls[0] == 2);
        assert(traces[i].calls[1] == 3);
        assert(traces[i].calls[2] == 1);
    }
    return 0;
}

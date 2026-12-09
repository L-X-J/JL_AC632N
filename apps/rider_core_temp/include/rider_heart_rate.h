#ifndef RIDER_HEART_RATE_H
#define RIDER_HEART_RATE_H

#include <stdint.h>

/* Product freshness policy, in elapsed milliseconds since the last write. */
#ifndef RIDER_HEART_RATE_STALE_MS
#define RIDER_HEART_RATE_STALE_MS 10000u
#endif

enum rider_heart_rate_state {
    RIDER_HR_UNAVAILABLE = 0,
    RIDER_HR_FRESH,
    RIDER_HR_STALE,
};

enum rider_heart_rate_source {
    RIDER_HR_SOURCE_NONE = 0,
    RIDER_HR_SOURCE_DURA_FORWARDED,
};

typedef struct {
    uint32_t received_ms;       /* Device monotonic clock, not wall time. */
    uint32_t age_ms;            /* UINT32_MAX before the first valid input. */
    uint32_t interval_ms;       /* Zero if there is no prior continuous input. */
    uint32_t timeout_count;
    uint32_t stream_id;         /* New after a timeout, disable or disconnect. */
    uint8_t bpm;                /* Last accepted value; use only when FRESH. */
    uint8_t state;
    uint8_t source;
    uint8_t constant_over_15s;  /* See CORE Service Specification, Table 15. */
} rider_heart_rate_t;

/* One forwarder owns the live input. Other connected clients can still read
 * measurements and use the existing Rider services. */
int rider_heart_rate_update(uint16_t connection_handle, uint8_t bpm);
void rider_heart_rate_release(uint16_t connection_handle);
void rider_heart_rate_get(rider_heart_rate_t *sample);

#endif

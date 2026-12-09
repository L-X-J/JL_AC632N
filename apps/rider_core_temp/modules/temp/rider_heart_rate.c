#include "system/includes.h"
#include "app_config.h"
#include "rider_heart_rate.h"

#define LOG_TAG_CONST RIDER_ESTIMATOR
#define LOG_INFO_ENABLE
#include "debug.h"

#if CONFIG_APP_RIDER_CORE_TEMP

static rider_heart_rate_t current_hr;
static uint32_t unchanged_since_ms;
static uint16_t owner;

/* Called inside the short single-core critical section. Unsigned elapsed
 * time also handles a sample that straddles the SDK's 32-bit clock wrap. */
static int refresh(uint32_t now)
{
    current_hr.age_ms = current_hr.source == RIDER_HR_SOURCE_NONE
                            ? UINT32_MAX : now - current_hr.received_ms;
    if (current_hr.state != RIDER_HR_FRESH) {
        return 0;
    }
    if (current_hr.age_ms > RIDER_HEART_RATE_STALE_MS) {
        current_hr.state = RIDER_HR_STALE;
        current_hr.constant_over_15s = 0;
        ++current_hr.timeout_count;
        return 1;
    }
    if (now - unchanged_since_ms > 15000u) {
        current_hr.constant_over_15s = 1;
    }
    return 0;
}

int rider_heart_rate_update(uint16_t connection_handle, uint8_t bpm)
{
    rider_heart_rate_t accepted;
    uint32_t now;
    int continuous;

    if (!bpm) {
        return 0;
    }
    local_irq_disable();
    now = sys_timer_get_ms();
    refresh(now);
    continuous = current_hr.state == RIDER_HR_FRESH;
    if (continuous && connection_handle != owner) {
        local_irq_enable();
        return 0;
    }
    if (!continuous) {
        ++current_hr.stream_id;
        owner = connection_handle;
    }
    if (!continuous || current_hr.bpm != bpm) {
        unchanged_since_ms = now;
        current_hr.constant_over_15s = 0;
    }
    current_hr.interval_ms = continuous ? current_hr.age_ms : 0;
    current_hr.received_ms = now;
    current_hr.age_ms = 0;
    current_hr.bpm = bpm;
    current_hr.source = RIDER_HR_SOURCE_DURA_FORWARDED;
    current_hr.state = RIDER_HR_FRESH;
    accepted = current_hr;
    local_irq_enable();
    log_info("HR fresh source=dura_forwarded handle=%04x bpm=%u rx_ms=%u "
             "interval_ms=%u timeouts=%u\n", connection_handle, bpm,
             (unsigned)now, (unsigned)accepted.interval_ms,
             (unsigned)accepted.timeout_count);
    (void)accepted;
    return 1;
}

void rider_heart_rate_release(uint16_t connection_handle)
{
    int released = 0;

    local_irq_disable();
    if (owner == connection_handle && current_hr.state != RIDER_HR_UNAVAILABLE) {
        refresh(sys_timer_get_ms());
        current_hr.state = RIDER_HR_UNAVAILABLE;
        current_hr.constant_over_15s = 0;
        released = 1;
    }
    local_irq_enable();
    if (released) {
        log_info("HR unavailable source=dura_forwarded handle=%04x\n",
                 connection_handle);
    }
}

void rider_heart_rate_get(rider_heart_rate_t *sample)
{
    int expired;

    if (!sample) {
        return;
    }
    local_irq_disable();
    expired = refresh(sys_timer_get_ms());
    *sample = current_hr;
    local_irq_enable();
    if (expired) {
        log_info("HR stale source=dura_forwarded last_bpm=%u rx_ms=%u "
                 "age_ms=%u timeouts=%u\n", sample->bpm,
                 (unsigned)sample->received_ms, (unsigned)sample->age_ms,
                 (unsigned)sample->timeout_count);
    }
}

#endif

#include "system/includes.h"
#include "app_config.h"
#include "rider_core_temp.h"
#include "rider_heart_rate.h"

#define LOG_TAG_CONST       RIDER_ESTIMATOR
#define LOG_TAG             "[RIDER_ESTIMATOR]"
#define LOG_INFO_ENABLE
#include "debug.h"

#if CONFIG_APP_RIDER_CORE_TEMP

#define UNAVAILABLE_CENTI 0x7fff

/* An estimate is usable only in the segment that supplied its HR. The
 * posterior may survive a brief HR outage if skin contact stays trusted. */
static struct {
    float temperature;
    float variance;
    uint32_t last_sample_ms;
    uint32_t last_skin_ms;
    uint32_t stream_id;
    uint32_t observed_ms;
    uint32_t bpm_ms;
    uint32_t source_sequence;
    uint16_t segment_minutes;
    uint8_t last_bpm;
    uint8_t active;
    uint8_t have_skin;
    uint8_t warmed;
} model;

static rider_temperature_snapshot_t rider_snapshot;
static rider_temperature_snapshot_t published_snapshot;
static uint32_t published_stream_id;
static uint32_t last_tick_sequence;
static uint8_t missing_ticks;

static void publish(void)
{
    local_irq_disable();
    published_snapshot = rider_snapshot;
    published_stream_id = model.stream_id;
    local_irq_enable();
}

static void apply_heart_rate(rider_temperature_snapshot_t *snapshot,
                             const rider_heart_rate_t *hr)
{
    snapshot->heart_rate_valid = hr->state == RIDER_HR_FRESH &&
                                 hr->source == RIDER_HR_SOURCE_DURA_FORWARDED;
    snapshot->heart_rate = snapshot->heart_rate_valid ? hr->bpm : 0;
    snapshot->heart_rate_received_ms = hr->received_ms;
    snapshot->heart_rate_source = hr->source;
    snapshot->heart_rate_state = hr->state;
    snapshot->heart_rate_constant = hr->constant_over_15s;
}

static void clear_core(rider_temperature_snapshot_t *snapshot, uint8_t state)
{
    snapshot->valid = 0;
    snapshot->core_input_valid = 0;
    snapshot->core_estimate_valid = 0;
    snapshot->core_estimate_verified = 0;
    snapshot->heart_rate_used = 0;
    snapshot->core_temperature_centi = UNAVAILABLE_CENTI;
    snapshot->core_source_sequence = 0;
    snapshot->core_history_seconds = 0;
    snapshot->core_state = state;
    snapshot->model_mode = RIDER_CORE_MODEL_SKIN_ONLY; /* Legacy wire ID 0 (no HR model). */
}

static void begin_segment(uint32_t now, const rider_heart_rate_t *hr)
{
    if (!model.warmed ||
        now - model.last_sample_ms > RIDER_CORE_TEMP_RESUME_GRACE_MS) {
        /* Unknown baseline: Buller et al. (2015), Table 4 and Fig. 6,
         * doi:10.1080/00140139.2015.1036792. P is the variance in C².
         * The initial ten-minute publication delay is a product policy. */
        model.temperature = 37.1f;
        model.variance = 0.01f;
        model.warmed = 0;
    }
    model.stream_id = hr->stream_id;
    model.last_sample_ms = now;
    model.last_bpm = hr->bpm;
    model.observed_ms = 0;
    model.bpm_ms = 0;
    model.segment_minutes = 0;
    model.source_sequence = 0;
    model.active = 1;
}

/* Buller et al. (2013), doi:10.1088/0967-3334/34/7/781, equations 3-8.
 * HR is the mean over ONE minute. Never step these coefficients at 1 Hz. */
static int update_minute(float mean_bpm)
{
    float t = model.temperature;
    float p = model.variance + 0.022f * 0.022f;
    float expected = (-4.5714f * t + 384.4286f) * t - 7887.1f;
    float h = 384.4286f - 9.1428f * t;
    float gain = p * h / (h * h * p + 18.88f * 18.88f);

    t += gain * (mean_bpm - expected);
    if (!(t >= RIDER_CORE_TEMP_ESTIMATE_MIN_CENTI * 0.01f &&
          t <= RIDER_CORE_TEMP_ESTIMATE_MAX_CENTI * 0.01f)) {
        return 0; /* No plausible-looking clamped output. */
    }
    model.temperature = t;
    model.variance = (1.0f - gain * h) * p;
    return 1;
}

/* Integrate the most recent valid BPM in device time. A sample straddling
 * a minute boundary contributes only its covered time to each minute. */
static int add_elapsed(uint32_t elapsed, uint8_t bpm, uint32_t sequence)
{
    while (elapsed) {
        uint32_t remaining = RIDER_CORE_TEMP_MINUTE_MS - model.observed_ms;
        uint32_t step = elapsed < remaining ? elapsed : remaining;
        model.bpm_ms += bpm * step;
        model.observed_ms += step;
        elapsed -= step;
        if (model.observed_ms == RIDER_CORE_TEMP_MINUTE_MS) {
            if (!update_minute((float)model.bpm_ms / (float)RIDER_CORE_TEMP_MINUTE_MS)) {
                return 0;
            }
            if (model.segment_minutes < UINT16_MAX) {
                ++model.segment_minutes;
            }
            if (model.segment_minutes >= RIDER_CORE_TEMP_COLD_START_MINUTES) {
                model.warmed = 1;
            }
            model.source_sequence = sequence;
            model.observed_ms = 0;
            model.bpm_ms = 0;
        }
    }
    return 1;
}

static void consume_core(const rider_temperature_filter_output_t *skin,
                         const rider_heart_rate_t *hr, uint32_t now)
{
    uint32_t elapsed, old_ms, covered_seconds;

    if (!skin->core_input_valid || !skin->skin_trusted ||
        skin->freshness != RIDER_TEMP_FRESHNESS_FRESH ||
        skin->quality < RIDER_TEMP_QUALITY_FAIR) {
        memset(&model, 0, sizeof(model));
        return;
    }
    /* A delayed timer task may not run the separate stale watchdog. Only
     * bridge an HR gap when there is evidence of continued skin sampling. */
    if (model.have_skin && now - model.last_skin_ms > RIDER_TEMP_STALE_AFTER_TICKS * 1000u) {
        model.active = model.warmed = 0;
    }
    model.have_skin = 1;
    model.last_skin_ms = now;
    if (!rider_snapshot.heart_rate_valid) {
        model.active = 0;
        if (now - model.last_sample_ms > RIDER_CORE_TEMP_RESUME_GRACE_MS) {
            model.warmed = 0;
        }
        return;
    }
    rider_snapshot.core_state = RIDER_CORE_STATE_WARMUP;
    rider_snapshot.core_input_valid = 1;
    elapsed = now - model.last_sample_ms;
    if (!model.active || model.stream_id != hr->stream_id) {
        begin_segment(now, hr);
        return;
    }
    /* The sensor task polls HR around once per second. Split this interval at
     * the latest actual BLE receipt, including writes at the exact endpoint. */
    old_ms = hr->age_ms < elapsed ? elapsed - hr->age_ms : 0;
    if (!add_elapsed(old_ms, model.last_bpm, skin->sequence) ||
        !add_elapsed(elapsed - old_ms, hr->bpm, skin->sequence)) {
        memset(&model, 0, sizeof(model));
        clear_core(&rider_snapshot, RIDER_CORE_STATE_INVALID);
        return;
    }
    model.last_sample_ms = now;
    model.last_bpm = hr->bpm;
    covered_seconds = (uint32_t)model.segment_minutes * 60u + model.observed_ms / 1000u;
    rider_snapshot.core_history_seconds = covered_seconds < UINT16_MAX ?
                                         (uint16_t)covered_seconds : UINT16_MAX;
    if (!model.warmed || !model.segment_minutes) {
        return;
    }
    rider_snapshot.core_temperature_centi = (int16_t)(model.temperature * 100.0f + 0.5f);
    rider_snapshot.core_source_sequence = model.source_sequence;
    rider_snapshot.core_estimate_valid = 1;
    rider_snapshot.core_state = RIDER_CORE_STATE_READY;
    rider_snapshot.heart_rate_used = 1;
    rider_snapshot.model_mode = RIDER_CORE_MODEL_SKIN_AND_HR;
    /* No Rider paired-reference validation for V2. A legacy fitted header
     * cannot qualify it for strict publication. */
#if RIDER_CORE_TEMP_PUBLISH_MODE == RIDER_CORE_TEMP_PUBLISH_EXPERIMENTAL
    rider_snapshot.valid = 1;
#endif
}

void rider_estimator_init(void)
{
    memset(&rider_snapshot, 0, sizeof(rider_snapshot));
    memset(&model, 0, sizeof(model));
    clear_core(&rider_snapshot, RIDER_CORE_STATE_EMPTY);
    rider_snapshot.sensor_temperature_centi = UNAVAILABLE_CENTI;
    rider_snapshot.contact_temperature_centi = UNAVAILABLE_CENTI;
    rider_snapshot.skin_temperature_centi = UNAVAILABLE_CENTI;
    rider_snapshot.skin_baseline_centi = UNAVAILABLE_CENTI;
    rider_snapshot.skin_delta_1m_centi = UNAVAILABLE_CENTI;
    rider_snapshot.skin_delta_5m_centi = UNAVAILABLE_CENTI;
    rider_snapshot.heart_rate_delta_1m = UNAVAILABLE_CENTI;
    rider_snapshot.quality = RIDER_TEMP_QUALITY_NA;
    rider_snapshot.sensor_status = RIDER_TEMP_STATUS_NO_DEVICE;
    rider_snapshot.model_version = RIDER_CORE_TEMP_MODEL_VERSION;
    last_tick_sequence = 0;
    missing_ticks = 0;
    rider_temp_filter_init();
    publish();
    log_info("Estimator v%u: HR required, cold warmup=%u minutes, publish mode=%u\n",
             (unsigned)rider_snapshot.model_version,
             (unsigned)RIDER_CORE_TEMP_COLD_START_MINUTES,
             (unsigned)RIDER_CORE_TEMP_PUBLISH_MODE);
}

void rider_estimator_consume(const rider_temperature_sample_t *sample)
{
    rider_temperature_filter_output_t skin;
    rider_heart_rate_t hr;
    uint8_t state;
    uint32_t now;

    rider_heart_rate_get(&hr);
    apply_heart_rate(&rider_snapshot, &hr);
    now = hr.source == RIDER_HR_SOURCE_NONE ? sys_timer_get_ms() : hr.received_ms + hr.age_ms;
    rider_temp_filter_consume(sample, &skin);
    rider_snapshot.sequence = skin.sequence;
    rider_snapshot.sensor_valid = sample && sample->valid && sample->status == RIDER_TEMP_STATUS_OK;
    rider_snapshot.sensor_temperature_centi = rider_snapshot.sensor_valid ?
                                               sample->temperature_centi : UNAVAILABLE_CENTI;
    rider_snapshot.sensor_status = skin.status;
    rider_snapshot.temperature_state = skin.state;
    rider_snapshot.data_freshness = skin.freshness;
    rider_snapshot.contact_samples = skin.contact_samples;
    rider_snapshot.typical_samples = skin.typical_samples;
    rider_snapshot.slope_centi_per_min = skin.slope_centi_per_min;
    rider_snapshot.contact_valid = skin.valid;
    rider_snapshot.contact_temperature_centi = skin.valid ? skin.filtered_temperature_centi :
                                                            UNAVAILABLE_CENTI;
    rider_snapshot.skin_valid = skin.valid && skin.skin_trusted;
    rider_snapshot.skin_source_sequence = rider_snapshot.skin_valid ? skin.sequence : 0;
    rider_snapshot.skin_temperature_centi = rider_snapshot.skin_valid ?
                                           skin.filtered_temperature_centi : UNAVAILABLE_CENTI;
    rider_snapshot.quality = skin.valid ? skin.quality : RIDER_TEMP_QUALITY_NA;
    /* Legacy contact-readiness metadata only, not an accuracy percentage. */
    rider_snapshot.confidence = rider_snapshot.skin_valid ?
                    (skin.quality == RIDER_TEMP_QUALITY_GOOD ? 60 : 50) :
                    (skin.state == RIDER_TEMP_STATE_CONTACT_SETTLING ? 20 : 0);
    state = skin.state == RIDER_TEMP_STATE_DETACH_SUSPECTED ? RIDER_CORE_STATE_HOLD :
            (skin.valid ? RIDER_CORE_STATE_EMPTY : RIDER_CORE_STATE_INVALID);
    clear_core(&rider_snapshot, state);
    consume_core(&skin, &hr, now);
    publish();
    log_info("Estimator seq=%u skin=%d core=%d state=%u quality=%u bpm=%u "
             "hr_used=%u history_s=%u\n", (unsigned)skin.sequence,
             (int)rider_snapshot.skin_temperature_centi, (int)rider_snapshot.core_temperature_centi,
             (unsigned)rider_snapshot.core_state, (unsigned)rider_snapshot.quality,
             (unsigned)rider_snapshot.heart_rate, (unsigned)rider_snapshot.heart_rate_used,
             (unsigned)rider_snapshot.core_history_seconds);
}

void rider_estimator_copy_snapshot(rider_temperature_snapshot_t *snapshot)
{
    rider_heart_rate_t hr;
    uint32_t stream;
    if (!snapshot) {
        return;
    }
    local_irq_disable();
    *snapshot = published_snapshot;
    stream = published_stream_id;
    local_irq_enable();
    rider_heart_rate_get(&hr);
    apply_heart_rate(snapshot, &hr);
    /* A stop, timeout + resume or disconnect may fall between sensor samples. */
    if (snapshot->core_input_valid &&
        (!snapshot->heart_rate_valid || stream != hr.stream_id)) {
        clear_core(snapshot, snapshot->heart_rate_valid ? RIDER_CORE_STATE_WARMUP :
                                                         RIDER_CORE_STATE_EMPTY);
    }
}

void rider_estimator_tick(uint32_t latest_sequence)
{
    if (latest_sequence != last_tick_sequence) {
        last_tick_sequence = latest_sequence;
        missing_ticks = 0;
        return;
    }
    if (missing_ticks < 0xff) {
        ++missing_ticks;
    }
    if (missing_ticks >= RIDER_TEMP_STALE_AFTER_TICKS && rider_snapshot.contact_valid) {
        rider_temp_filter_init();
        memset(&model, 0, sizeof(model));
        clear_core(&rider_snapshot, RIDER_CORE_STATE_INVALID);
        rider_snapshot.sensor_valid = rider_snapshot.contact_valid = rider_snapshot.skin_valid = 0;
        rider_snapshot.sensor_temperature_centi = rider_snapshot.contact_temperature_centi =
            rider_snapshot.skin_temperature_centi = UNAVAILABLE_CENTI;
        rider_snapshot.skin_source_sequence = 0;
        rider_snapshot.slope_centi_per_min = 0;
        rider_snapshot.contact_samples = rider_snapshot.typical_samples = 0;
        rider_snapshot.quality = RIDER_TEMP_QUALITY_NA;
        rider_snapshot.confidence = 0;
        rider_snapshot.sensor_status = RIDER_TEMP_STATUS_NO_DEVICE;
        rider_snapshot.temperature_state = RIDER_TEMP_STATE_STALE;
        rider_snapshot.data_freshness = RIDER_TEMP_FRESHNESS_STALE;
        publish();
        log_info("Temperature sample stale: seq=%u\n", (unsigned)latest_sequence);
    }
}

#endif

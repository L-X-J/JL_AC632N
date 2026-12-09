#include <assert.h>
#include <stdint.h>
#include <stdio.h>

#include "rider_core_temp.h"
#include "rider_heart_rate.h"
#include "rider_temp_codec.h"

static uint32_t now_ms, sequence;

uint32_t sys_timer_get_ms(void)
{
    return now_ms;
}

void rider_temp_copy_m601_diag(rider_m601_diag_t *diag)
{
    *diag = (rider_m601_diag_t){0};
}

static void feed(int16_t centi, uint8_t bpm, uint32_t advance_ms)
{
    rider_temperature_sample_t sample = { ++sequence, centi, 1, RIDER_TEMP_STATUS_OK };

    now_ms += advance_ms;
    if (bpm) {
        assert(rider_heart_rate_update(1, bpm));
    }
    rider_estimator_consume(&sample);
}

static rider_temperature_snapshot_t read_snapshot(void)
{
    rider_temperature_snapshot_t snapshot;
    rider_estimator_copy_snapshot(&snapshot);
    return snapshot;
}

static void run(uint32_t seconds, uint8_t bpm)
{
    while (seconds--) {
        feed(3600, bpm, 1000);
    }
}

static void assert_no_core(rider_temperature_snapshot_t snapshot)
{
    assert(!snapshot.core_estimate_valid && !snapshot.valid && !snapshot.heart_rate_used);
    assert(snapshot.core_temperature_centi == 0x7fff);
    assert(snapshot.core_source_sequence == 0);
}

int main(void)
{
    uint8_t frame[RIDER_TEMP_CODEC_DEBUG_FRAME_SIZE];
    rider_temperature_snapshot_t s;
    uint32_t source;
    unsigned i;

    now_ms = UINT32_MAX - 360000u; /* The cold-start period crosses clock wrap. */
    rider_estimator_init();
    run(120, 0);
    s = read_snapshot();
    assert(s.skin_valid && s.skin_temperature_centi == 3600);
    assert_no_core(s);
    assert(rider_encode_core_temperature_frame(frame, sizeof(frame), s.core_temperature_centi, &s) == 6);
    assert(frame[0] == 0x05 && frame[1] == 0xff && frame[2] == 0x7f);

    feed(3600, 140, 0);
    /* More sample callbacks cannot replace one real minute of observations. */
    for (i = 0; i < 600; ++i) {
        feed(3600, 140, 0);
    }
    s = read_snapshot();
    assert(s.core_state == RIDER_CORE_STATE_WARMUP && s.core_history_seconds == 0);
    assert_no_core(s);
    run(599, 140);
    s = read_snapshot();
    assert_no_core(s);
    assert(s.heart_rate_valid && s.core_history_seconds == 599);
    /* Sustained 140 BPM, T0=37.1/P0=.01 -> 37.631384°C at minute ten. */
    feed(3600, 180, 1000);
    s = read_snapshot();
    assert(s.core_state == RIDER_CORE_STATE_READY && s.core_estimate_valid && s.valid);
    assert(s.heart_rate_used && !s.core_estimate_verified);
    assert(s.model_version == 2 && s.model_mode == RIDER_CORE_MODEL_SKIN_AND_HR);
    assert(s.core_temperature_centi == 3763 && s.core_history_seconds == 600);
    assert(s.core_source_sequence == sequence);
    assert(rider_encode_debug_snapshot_frame(frame, sizeof(frame), &s,
                                             s.core_temperature_centi) == 41);
    for (i = 18; i < 26; i += 2) {
        assert(frame[i] == 0xff && frame[i + 1] == 0x7f);
    }

    source = sequence;
    run(59, 180);
    s = read_snapshot();
    assert(s.core_temperature_centi == 3763 && s.core_source_sequence == source);
    feed(3600, 100, 1000);
    assert(read_snapshot().core_temperature_centi == 3771); /* 37.713263 @180 */
    run(60, 100);
    assert(read_snapshot().core_temperature_centi == 3770); /* 37.703361 @100 */

    /* An uninvolved central cannot stop the active writer. A genuine stop
     * followed by a write invalidates the old candidate even between ticks. */
    assert(!rider_heart_rate_update(2, 160));
    rider_heart_rate_release(2);
    assert(read_snapshot().heart_rate_used);
    rider_heart_rate_release(1);
    s = read_snapshot();
    assert_no_core(s);
    assert(s.skin_valid && s.heart_rate_state == RIDER_HR_UNAVAILABLE);
    assert(rider_heart_rate_update(1, 140));
    s = read_snapshot();
    assert_no_core(s);
    assert(s.heart_rate_valid);
    feed(3600, 140, 0);
    run(59, 140);
    assert_no_core(read_snapshot());
    run(1, 140);
    assert(read_snapshot().core_temperature_centi == 3774); /* posterior kept, new observation */

    /* At exactly 10 seconds the signal is fresh. One ms later even a GATT
     * read ahead of the sensor task must hide the core and preserve skin. */
    run(10, 0);
    assert(read_snapshot().core_estimate_valid);
    ++now_ms;
    s = read_snapshot();
    assert_no_core(s);
    assert(s.skin_valid && s.heart_rate_state == RIDER_HR_STALE);
    assert(rider_heart_rate_update(1, 140));
    assert_no_core(read_snapshot());
    feed(3600, 140, 0);
    run(60, 140);
    assert(read_snapshot().core_temperature_centi == 3777);

    /* Longer loss of HR with continuous trusted skin requires a cold start. */
    run(75, 0);
    feed(3600, 140, 0);
    run(60, 140);
    s = read_snapshot();
    assert_no_core(s);
    assert(s.skin_valid && s.core_history_seconds == 60);
    run(540, 140);
    assert(read_snapshot().core_temperature_centi == 3763);

    feed(2200, 140, 1000);
    s = read_snapshot();
    assert_no_core(s);
    assert(!s.skin_valid && s.heart_rate_valid);
    run(90, 140);
    assert_no_core(read_snapshot());
    rider_estimator_tick(sequence);
    for (i = 0; i < RIDER_TEMP_STALE_AFTER_TICKS; ++i) {
        rider_estimator_tick(sequence);
    }
    s = read_snapshot();
    assert(s.temperature_state == RIDER_TEMP_STATE_STALE && !s.skin_valid);
    assert_no_core(s);

    puts("rider_core_estimator host tests: OK");
    return 0;
}

#pragma once

#include <QtGlobal>

// Counts observed forward playback, bounded by monotonic elapsed time.
// Explicit seeks and playback-state changes must reset the sampling baseline.
// No wall-clock timestamps or track duration estimates enter this calculation.
class ListeningProgress {
public:
    void reset() { m_valid = false; }

    qint64 sample(qint64 positionMs, qint64 monotonicMs) {
        qint64 listened = 0;
        if (m_valid) {
            const qint64 elapsed = monotonicMs - m_time;
            const qint64 progress = positionMs - m_position;
            // Reject discontinuities, including implicit pipeline seeks. Small
            // timing jitter is allowed, but never credited beyond elapsed time.
            if (elapsed > 0 && progress > 0 && progress <= elapsed + 250)
                listened = qMin(progress, elapsed);
        }
        m_position = positionMs;
        m_time = monotonicMs;
        m_valid = true;
        return listened;
    }

private:
    bool m_valid = false;
    qint64 m_position = 0;
    qint64 m_time = 0;
};

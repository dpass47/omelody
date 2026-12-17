#pragma once

#include <QtGlobal>
#include <cmath>

inline bool qualifiesAsCompleted(qint64 listenedMs, double durationSeconds) {
    return listenedMs >= 0 && std::isfinite(durationSeconds) && durationSeconds > 0.0
        && static_cast<double>(listenedMs) >= qMin(durationSeconds * 500.0, 240000.0);
}

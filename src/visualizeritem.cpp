#include "visualizeritem.h"

#include <QLinearGradient>
#include <QPainter>
#include <QPainterPath>
#include <QRadialGradient>

#include <cmath>

namespace {
constexpr double kTwoPi = 6.28318530717958647692;
}

VisualizerItem::VisualizerItem(QQuickItem *parent) : QQuickPaintedItem(parent) {
    setAntialiasing(true);
    setOpaquePainting(true);
    m_timer.setInterval(16); // ~60 FPS only while active
    connect(&m_timer, &QTimer::timeout, this, &VisualizerItem::tick);
}

VisualizerItem::~VisualizerItem() {
    m_timer.stop();
    if (m_engine && m_active)
        m_engine->setAnalysisEnabled(false);
}

void VisualizerItem::setAccent(const QColor &color) {
    if (m_accent == color)
        return;
    m_accent = color;
    emit accentChanged();
    update();
}

void VisualizerItem::setBackground(const QColor &color) {
    if (m_background == color)
        return;
    m_background = color;
    emit backgroundChanged();
    update();
}

void VisualizerItem::setActive(bool active) {
    if (m_active == active)
        return;
    m_active = active;
    syncActiveState();
    emit activeChanged();
    update();
}

void VisualizerItem::setMode(int mode) {
    const int clamped = qBound(0, mode, 5);
    if (m_mode == clamped)
        return;
    m_mode = clamped;
    emit modeChanged();
    update();
}

void VisualizerItem::setReducedMotion(bool reduced) {
    if (m_reducedMotion == reduced)
        return;
    m_reducedMotion = reduced;
    m_timer.setInterval(m_reducedMotion ? 50 : 16);
    emit reducedMotionChanged();
}

void VisualizerItem::setEngine(QObject *engine) {
    auto *audio = qobject_cast<AudioEngine *>(engine);
    if (m_engine == audio)
        return;
    if (m_engine && m_active)
        m_engine->setAnalysisEnabled(false);
    m_engine = audio;
    syncActiveState();
    emit engineChanged();
}

void VisualizerItem::syncActiveState() {
    if (m_engine)
        m_engine->setAnalysisEnabled(m_active);
    if (m_active && m_engine) {
        if (!m_timer.isActive())
            m_timer.start();
    } else {
        m_timer.stop();
        m_history.clear();
        m_frame = AudioAnalysisFrame{};
        if (m_receivingAudio) {
            m_receivingAudio = false;
            emit telemetryChanged();
        }
    }
}

void VisualizerItem::tick() {
    if (!m_engine)
        return;

    m_frame = m_engine->sampleAnalysis();
    const qreal dt = m_reducedMotion ? 0.012 : 0.016;
    m_shaderTime += dt * (1.0 + static_cast<qreal>(m_frame.bass) * (m_reducedMotion ? 0.25 : 0.85));

    if (m_frame.active) {
        m_history.push_back(m_frame.waveform);
        while (m_history.size() > (m_reducedMotion ? 4 : kHistoryFrames))
            m_history.pop_front();
        ++m_frameCount;
    } else if (!m_history.empty()) {
        m_history.pop_front();
    }

    if (m_receivingAudio != m_frame.active || (m_frame.active && (m_frameCount % 6 == 0))) {
        m_receivingAudio = m_frame.active;
        emit telemetryChanged();
    }
    if (m_mode >= 4) {
        emit shaderUniformsChanged();
    } else {
        update();
    }
}

void VisualizerItem::paint(QPainter *painter) {
    const QRectF bounds(0.0, 0.0, width(), height());
    if (bounds.width() <= 1.0 || bounds.height() <= 1.0)
        return;

    painter->setRenderHint(QPainter::Antialiasing, true);

    // Subtle radial ambient glow tinted by the active accent.
    const QColor stageBg = m_background.lightness() > 140 ? m_background.darker(104) : m_background.darker(135);
    painter->fillRect(bounds, stageBg);

    QRadialGradient glow(bounds.width() * 0.5, bounds.height() * 0.15, bounds.width() * 0.72);
    QColor halo = m_accent;
    halo.setAlphaF(0.11 + static_cast<double>(m_frame.bass) * 0.14);
    glow.setColorAt(0.0, halo);
    halo.setAlphaF(0.0);
    glow.setColorAt(1.0, halo);
    painter->fillRect(bounds, glow);

    // Subtle horizontal reference grid lines.
    QColor grid = m_accent;
    grid.setAlphaF(0.08);
    painter->setPen(QPen(grid, 1.0));
    for (int i = 1; i <= 3; ++i) {
        const qreal y = bounds.height() * (i / 4.0);
        painter->drawLine(QPointF(16.0, y), QPointF(bounds.width() - 16.0, y));
    }

    const QRectF inner = bounds.adjusted(20.0, 20.0, -20.0, -20.0);
    switch (m_mode) {
    case 0:
        paintSpectrumBars(painter, inner, true);
        break;
    case 1:
        paintSpectrumBars(painter, inner, false);
        break;
    case 2:
        paintOscilloscope(painter, inner, true);
        break;
    case 3:
    default:
        paintRadialBloom(painter, inner);
        break;
    }
}

void VisualizerItem::paintSpectrumBars(QPainter *p, const QRectF &rect, bool withScope) {
    constexpr int kBars = AudioAnalysisFrame::kSpectrumBands;
    const qreal scopeReserve = withScope ? rect.height() * 0.30 : 0.0;
    const QRectF barRect(rect.left(), rect.top() + scopeReserve, rect.width(), rect.height() - scopeReserve);

    const qreal slot = barRect.width() / kBars;
    const qreal gap = qMax(1.5, slot * 0.22);
    const qreal barW = qMax(2.0, slot - gap);

    QLinearGradient barGrad(barRect.left(), barRect.bottom(), barRect.left(), barRect.top());
    QColor low = m_accent.darker(150);
    low.setAlphaF(0.75);
    QColor mid = m_accent;
    mid.setAlphaF(0.95);
    QColor high = m_accent.lighter(135);
    high.setAlphaF(1.0);
    barGrad.setColorAt(0.0, low);
    barGrad.setColorAt(0.65, mid);
    barGrad.setColorAt(1.0, high);

    QColor capColor = m_accent.lighter(155);
    capColor.setAlphaF(0.92);

    p->setPen(Qt::NoPen);
    for (int i = 0; i < kBars; ++i) {
        const qreal level = qBound(0.015, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(i)]), 1.0);
        const qreal h = level * barRect.height();
        const qreal x = barRect.left() + i * slot + gap * 0.5;
        const qreal y = barRect.bottom() - h;

        p->setBrush(barGrad);
        p->drawRoundedRect(QRectF(x, y, barW, h), qMin(3.0, barW * 0.4), qMin(3.0, barW * 0.4));

        const qreal peak = static_cast<qreal>(m_frame.peaks[static_cast<size_t>(i)]);
        if (peak > 0.03) {
            const qreal py = barRect.bottom() - qBound(0.02, peak, 1.0) * barRect.height() - 3.0;
            p->setBrush(capColor);
            p->drawRoundedRect(QRectF(x, qMax(barRect.top(), py), barW, 2.5), 1.0, 1.0);
        }
    }

    if (withScope) {
        const QRectF scopeRect(rect.left(), rect.top(), rect.width(), rect.height() * 0.28);
        paintOscilloscope(p, scopeRect, false);
    }
}

void VisualizerItem::paintOscilloscope(QPainter *p, const QRectF &rect, bool fullHeight) {
    constexpr int kPts = AudioAnalysisFrame::kWaveformPoints;
    const qreal midY = rect.center().y();
    const qreal amp = rect.height() * (fullHeight ? 0.42 : 0.44);

    // Subtle baseline.
    QColor base = m_accent;
    base.setAlphaF(0.18);
    p->setPen(QPen(base, 1.0));
    p->drawLine(QPointF(rect.left(), midY), QPointF(rect.right(), midY));

    auto drawTrace = [&](const std::array<float, kPts> &wave, qreal alpha, qreal widthPx, const QColor &col) {
        QPainterPath path;
        for (int i = 0; i < kPts; ++i) {
            const qreal x = rect.left() + (rect.width() * i) / (kPts - 1);
            const qreal y = midY - qBound(-1.0, static_cast<qreal>(wave[static_cast<size_t>(i)]), 1.0) * amp;
            if (i == 0)
                path.moveTo(x, y);
            else
                path.lineTo(x, y);
        }
        QColor c = col;
        c.setAlphaF(alpha);
        QPen pen(c, widthPx, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin);
        p->setPen(pen);
        p->setBrush(Qt::NoBrush);
        p->drawPath(path);
    };

    // Draw translucent phosphor trail from oldest to newest.
    const size_t total = m_history.size();
    for (size_t i = 0; i < total; ++i) {
        const bool newest = (i + 1 == total);
        const qreal age = static_cast<qreal>(i + 1) / static_cast<qreal>(qMax<size_t>(1, total));
        if (newest) {
            drawTrace(m_history[i], 0.28, fullHeight ? 6.0 : 4.5, m_accent);
            drawTrace(m_history[i], 0.96, fullHeight ? 2.4 : 1.9, m_accent.lighter(135));
        } else {
            drawTrace(m_history[i], age * 0.22, fullHeight ? 1.5 : 1.1, m_accent);
        }
    }

    // If idle/silent, show a calm flat trace so the stage feels intentional.
    if (m_history.empty())
        drawTrace(m_frame.waveform, 0.5, 1.6, m_accent);
}

void VisualizerItem::paintRadialBloom(QPainter *p, const QRectF &rect) {
    constexpr int kBars = AudioAnalysisFrame::kSpectrumBands;
    const QPointF center = rect.center();
    const qreal minDim = qMin(rect.width(), rect.height());
    const qreal baseR = minDim * (0.19 + static_cast<qreal>(m_frame.bass) * 0.06);
    const qreal maxReach = minDim * 0.26;

    // Inner bass pulse ring.
    QColor ringColor = m_accent;
    ringColor.setAlphaF(0.28 + static_cast<qreal>(m_frame.rms) * 0.4);
    p->setPen(QPen(ringColor, 2.0));
    p->setBrush(Qt::NoBrush);
    p->drawEllipse(center, baseR - 6.0, baseR - 6.0);

    // Radial frequency rays.
    for (int i = 0; i < kBars; ++i) {
        const double angle = (static_cast<double>(i) / kBars) * kTwoPi - kTwoPi * 0.25;
        const qreal level = qBound(0.04, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(i)]), 1.0);
        const qreal r0 = baseR;
        const qreal r1 = baseR + level * maxReach;
        const QPointF p0(center.x() + std::cos(angle) * r0, center.y() + std::sin(angle) * r0);
        const QPointF p1(center.x() + std::cos(angle) * r1, center.y() + std::sin(angle) * r1);

        QColor ray = m_accent.lighter(100 + static_cast<int>(level * 45));
        ray.setAlphaF(0.55 + level * 0.45);
        p->setPen(QPen(ray, qMax(2.2, minDim * 0.008), Qt::SolidLine, Qt::RoundCap));
        p->drawLine(p0, p1);
    }

    // Center live oscilloscope ring.
    constexpr int kPts = AudioAnalysisFrame::kWaveformPoints;
    QPainterPath loop;
    for (int i = 0; i <= kPts; ++i) {
        const int idx = i % kPts;
        const double angle = (static_cast<double>(idx) / kPts) * kTwoPi;
        const qreal r = baseR * 0.62 + static_cast<qreal>(m_frame.waveform[static_cast<size_t>(idx)]) * (baseR * 0.28);
        const QPointF pt(center.x() + std::cos(angle) * r, center.y() + std::sin(angle) * r);
        if (i == 0)
            loop.moveTo(pt);
        else
            loop.lineTo(pt);
    }
    QColor waveCol = m_accent.lighter(145);
    waveCol.setAlphaF(0.85);
    p->setPen(QPen(waveCol, 1.8));
    p->drawPath(loop);
}

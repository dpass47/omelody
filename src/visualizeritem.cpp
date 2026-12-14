#include "visualizeritem.h"

#include <QFontDatabase>
#include <QLinearGradient>
#include <QPainter>
#include <QPainterPath>
#include <QRadialGradient>

#include <cmath>

namespace {
constexpr double kTwoPi = 6.28318530717958647692;

QColor lerpColor(const QColor &a, const QColor &b, qreal t) {
    const qreal u = qBound<qreal>(0.0, t, 1.0);
    return QColor::fromRgbF(a.redF() + (b.redF() - a.redF()) * u,
                            a.greenF() + (b.greenF() - a.greenF()) * u,
                            a.blueF() + (b.blueF() - a.blueF()) * u,
                            a.alphaF() + (b.alphaF() - a.alphaF()) * u);
}

QColor threeStop(const QColor &c0, const QColor &c1, const QColor &c2, qreal t) {
    const qreal u = qBound<qreal>(0.0, t, 1.0);
    if (u < 0.5)
        return lerpColor(c0, c1, u * 2.0);
    return lerpColor(c1, c2, (u - 0.5) * 2.0);
}

quint32 fastHash(quint32 x) {
    x ^= x >> 16;
    x *= 0x7feb352du;
    x ^= x >> 15;
    x *= 0x846ca68bu;
    x ^= x >> 16;
    return x;
}

QChar matrixGlyph(quint32 seed) {
    static const QString kGlyphs = QStringLiteral(
        "0123456789ABCDEFabcdef░▒▓█┼┴┬┤├◇◆♪♫アイウエオカキクケコサシスセソタチツテトナニヌネノ");
    return kGlyphs.at(static_cast<int>(fastHash(seed) % static_cast<quint32>(kGlyphs.size())));
}

QChar waveGlyph(qreal level) {
    static const QString kRamp = QStringLiteral(" ·:-=+*#%@░▒▓█");
    const int idx = qBound(0, static_cast<int>(level * (kRamp.size() - 1)), static_cast<int>(kRamp.size()) - 1);
    return kRamp.at(idx);
}
} // namespace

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
    emit primaryColorChanged();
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
    const int clamped = qBound(0, mode, 8);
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

void VisualizerItem::setColorPalette(const QString &palette) {
    if (m_palette == palette)
        return;
    m_palette = palette;
    emit styleChanged();
    emit primaryColorChanged();
    update();
}

void VisualizerItem::setCustomColor(const QColor &color) {
    if (!color.isValid() || m_customColor == color)
        return;
    m_customColor = color;
    emit styleChanged();
    emit primaryColorChanged();
    update();
}

void VisualizerItem::setSensitivity(qreal sensitivity) {
    const qreal clamped = qBound<qreal>(0.4, sensitivity, 2.2);
    if (qFuzzyCompare(m_sensitivity, clamped))
        return;
    m_sensitivity = clamped;
    emit styleChanged();
    update();
}

void VisualizerItem::setBarStyle(const QString &style) {
    if (m_barStyle == style)
        return;
    m_barStyle = style;
    emit styleChanged();
    update();
}

void VisualizerItem::setPeakCaps(bool enabled) {
    if (m_peakCaps == enabled)
        return;
    m_peakCaps = enabled;
    emit styleChanged();
    update();
}

void VisualizerItem::setShowGrid(bool enabled) {
    if (m_showGrid == enabled)
        return;
    m_showGrid = enabled;
    emit styleChanged();
    update();
}

void VisualizerItem::setBloomSpin(bool enabled) {
    if (m_bloomSpin == enabled)
        return;
    m_bloomSpin = enabled;
    emit styleChanged();
    update();
}

void VisualizerItem::setTrackTitle(const QString &title) {
    if (m_trackTitle == title)
        return;
    m_trackTitle = title;
    emit trackInfoChanged();
    if (m_mode >= 6)
        update();
}

void VisualizerItem::setTrackArtist(const QString &artist) {
    if (m_trackArtist == artist)
        return;
    m_trackArtist = artist;
    emit trackInfoChanged();
    if (m_mode >= 6)
        update();
}

void VisualizerItem::setHideCenterBanner(bool hide) {
    if (m_hideCenterBanner == hide)
        return;
    m_hideCenterBanner = hide;
    emit styleChanged();
    if (m_mode >= 6)
        update();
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

QColor VisualizerItem::samplePalette(qreal t, qreal energy) const {
    const qreal u = qBound<qreal>(0.0, t, 1.0);
    QColor base;
    if (m_palette == QStringLiteral("neon")) {
        base = threeStop(QColor("#00f5d4"), QColor("#9b5de5"), QColor("#f15bb5"), u);
    } else if (m_palette == QStringLiteral("sunset")) {
        base = threeStop(QColor("#ff595e"), QColor("#ffca3a"), QColor("#c77dff"), u);
    } else if (m_palette == QStringLiteral("aurora")) {
        base = threeStop(QColor("#34d399"), QColor("#06b6d4"), QColor("#818cf8"), u);
    } else if (m_palette == QStringLiteral("fire")) {
        base = threeStop(QColor("#dc2626"), QColor("#f97316"), QColor("#fde047"), u);
    } else if (m_palette == QStringLiteral("ocean")) {
        base = threeStop(QColor("#2563eb"), QColor("#38bdf8"), QColor("#a5f3fc"), u);
    } else if (m_palette == QStringLiteral("rainbow")) {
        const qreal hue = std::fmod(u * 0.92 + m_shaderTime * 0.04, 1.0);
        base = QColor::fromHslF(hue < 0.0 ? hue + 1.0 : hue, 0.92, 0.58);
    } else if (m_palette == QStringLiteral("custom") && m_customColor.isValid()) {
        base = threeStop(m_customColor.darker(135), m_customColor, m_customColor.lighter(135), u);
    } else {
        // "auto" / "theme": accent-driven gradient with subtle brightness lift
        base = threeStop(m_accent.darker(135), m_accent, m_accent.lighter(135), u);
    }
    if (energy > 0.01)
        return base.lighter(100 + static_cast<int>(qBound<qreal>(0.0, energy, 1.0) * 32.0));
    return base;
}

QColor VisualizerItem::primaryColor() const {
    return samplePalette(0.45, 0.0);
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
    const qreal reactiveBass = bassLevel();
    m_shaderTime += dt * (1.0 + reactiveBass * (m_reducedMotion ? 0.25 : 0.85));
    if (m_bloomSpin && !m_reducedMotion)
        m_bloomAngle += dt * (0.18 + midLevel() * 0.55);

    // Advance TTE Matrix rain drops & Beams pulses when active in those modes.
    if (m_mode == 6) {
        constexpr int kDropCols = 64;
        if (m_matrixDrops.size() != kDropCols) {
            m_matrixDrops.resize(kDropCols);
            for (int i = 0; i < kDropCols; ++i) {
                const quint32 h = fastHash(static_cast<quint32>(i * 7919 + 17));
                m_matrixDrops[i].y = static_cast<qreal>(h % 100) / 100.0;
                m_matrixDrops[i].speed = 0.25 + static_cast<qreal>((h >> 8) % 100) / 220.0;
                m_matrixDrops[i].length = 6 + static_cast<int>((h >> 16) % 12);
                m_matrixDrops[i].seed = h;
            }
        }
        const qreal motionScale = m_reducedMotion ? 0.35 : 1.0;
        for (int i = 0; i < kDropCols; ++i) {
            const qreal band =
                qBound<qreal>(0.0, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(i)]) * m_sensitivity, 1.3);
            m_matrixDrops[i].y += dt * (m_matrixDrops[i].speed + band * 1.15) * motionScale;
            if (m_matrixDrops[i].y > 1.55) {
                m_matrixDrops[i].y = -0.15 - static_cast<qreal>(fastHash(m_matrixDrops[i].seed + m_frameCount) % 40) / 100.0;
                m_matrixDrops[i].seed = fastHash(m_matrixDrops[i].seed ^ static_cast<quint32>(m_frameCount + i));
            }
        }
    } else if (m_mode == 7) {
        const qreal motionScale = m_reducedMotion ? 0.45 : 1.0;
        const qreal b = bassLevel();
        const qreal tr = trebleLevel();
        const bool bassKick = (b > 0.28 && (b - m_prevBass) > 0.05) || (m_beams.size() < 3 && (m_frameCount % 22 == 0));
        const bool trebleKick = (tr > 0.22 && (tr - m_prevTreble) > 0.04) || (m_beams.size() < 4 && (m_frameCount % 31 == 0));
        if (bassKick && m_beams.size() < 16) {
            const quint32 h = fastHash(static_cast<quint32>(m_frameCount * 2654435761u + 3));
            BeamPulse p;
            p.horizontal = true;
            p.pos = 0.08 + static_cast<qreal>(h % 84) / 100.0;
            p.progress = 0.0;
            p.speed = 1.05 + b * 1.1;
            p.intensity = qBound<qreal>(0.55, 0.65 + b * 0.6, 1.3);
            p.hueT = static_cast<qreal>((h >> 10) % 100) / 100.0;
            m_beams.append(p);
        }
        if (trebleKick && m_beams.size() < 16) {
            const quint32 h = fastHash(static_cast<quint32>(m_frameCount * 2246822519u + 11));
            BeamPulse p;
            p.horizontal = false;
            p.pos = 0.06 + static_cast<qreal>(h % 88) / 100.0;
            p.progress = 0.0;
            p.speed = 1.2 + tr * 1.2;
            p.intensity = qBound<qreal>(0.5, 0.6 + tr * 0.6, 1.3);
            p.hueT = static_cast<qreal>((h >> 12) % 100) / 100.0;
            m_beams.append(p);
        }
        for (int i = m_beams.size() - 1; i >= 0; --i) {
            m_beams[i].progress += dt * m_beams[i].speed * motionScale;
            if (m_beams[i].progress > 1.65)
                m_beams.removeAt(i);
        }
        m_prevBass = b;
        m_prevTreble = tr;
    }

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
    if (m_palette == QStringLiteral("rainbow") && (m_frameCount % 3 == 0))
        emit primaryColorChanged();
    if (m_mode == 4 || m_mode == 5) {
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

    const QColor stageBg = m_background.lightness() > 140 ? m_background.darker(104) : m_background.darker(145);
    painter->fillRect(bounds, stageBg);

    const QColor leadColor = samplePalette(0.5, 0.0);
    if (m_showGrid) {
        QRadialGradient glow(bounds.width() * 0.5, bounds.height() * 0.18, bounds.width() * 0.72);
        QColor halo = leadColor;
        halo.setAlphaF(qBound<qreal>(0.08, 0.11 + bassLevel() * 0.14, 0.34));
        glow.setColorAt(0.0, halo);
        halo.setAlphaF(0.0);
        glow.setColorAt(1.0, halo);
        painter->fillRect(bounds, glow);

        QColor grid = leadColor;
        grid.setAlphaF(0.08);
        painter->setPen(QPen(grid, 1.0));
        for (int i = 1; i <= 3; ++i) {
            const qreal y = bounds.height() * (i / 4.0);
            painter->drawLine(QPointF(16.0, y), QPointF(bounds.width() - 16.0, y));
        }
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
        paintRadialBloom(painter, inner);
        break;
    case 6:
        paintTteMatrix(painter, inner);
        break;
    case 7:
        paintTteBeams(painter, inner);
        break;
    case 8:
        paintTteWaves(painter, inner);
        break;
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
    const bool isMirror = (m_barStyle == QStringLiteral("mirror"));
    const bool isLed = (m_barStyle == QStringLiteral("led"));
    const bool isGlow = (m_barStyle == QStringLiteral("glow"));

    p->setPen(Qt::NoPen);
    for (int i = 0; i < kBars; ++i) {
        const qreal freqT = static_cast<qreal>(i) / static_cast<qreal>(kBars - 1);
        const qreal raw = static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(i)]) * m_sensitivity;
        const qreal level = qBound<qreal>(0.015, raw, 1.0);
        const qreal x = barRect.left() + i * slot + gap * 0.5;
        const QColor barColor = samplePalette(freqT, level * 0.4);

        if (isMirror) {
            const qreal halfH = level * (barRect.height() * 0.48);
            const qreal midY = barRect.center().y();
            QLinearGradient g(x, midY - halfH, x, midY + halfH);
            g.setColorAt(0.0, barColor.lighter(135));
            g.setColorAt(0.5, barColor);
            g.setColorAt(1.0, barColor.darker(120));
            if (isGlow) {
                QColor halo = barColor;
                halo.setAlphaF(0.24);
                p->setBrush(halo);
                p->drawRoundedRect(QRectF(x - 2.0, midY - halfH - 2.0, barW + 4.0, halfH * 2.0 + 4.0), 4.0, 4.0);
            }
            p->setBrush(g);
            p->drawRoundedRect(QRectF(x, midY - halfH, barW, halfH * 2.0), qMin(3.0, barW * 0.4),
                               qMin(3.0, barW * 0.4));

            if (m_peakCaps) {
                const qreal peak = qBound<qreal>(0.02, static_cast<qreal>(m_frame.peaks[static_cast<size_t>(i)]) * m_sensitivity, 1.0);
                if (peak > 0.04) {
                    const qreal pOff = peak * (barRect.height() * 0.48);
                    QColor cap = barColor.lighter(160);
                    cap.setAlphaF(0.92);
                    p->setBrush(cap);
                    p->drawRoundedRect(QRectF(x, qMax(barRect.top(), midY - pOff - 3.0), barW, 2.5), 1.0, 1.0);
                    p->drawRoundedRect(QRectF(x, qMin(barRect.bottom() - 2.5, midY + pOff + 0.5), barW, 2.5), 1.0, 1.0);
                }
            }
            continue;
        }

        const qreal h = level * barRect.height();
        const qreal y = barRect.bottom() - h;

        if (isLed) {
            constexpr qreal kSegH = 5.0;
            constexpr qreal kSegGap = 2.5;
            const int litCount = qMax(1, static_cast<int>(h / (kSegH + kSegGap)));
            for (int seg = 0; seg < litCount; ++seg) {
                const qreal sy = barRect.bottom() - (seg + 1) * (kSegH + kSegGap) + kSegGap;
                if (sy < barRect.top())
                    break;
                const qreal heightRatio = qBound<qreal>(0.0, (barRect.bottom() - sy) / barRect.height(), 1.0);
                QColor segCol = samplePalette(freqT, heightRatio * 0.65);
                segCol.setAlphaF(0.75 + heightRatio * 0.25);
                p->setBrush(segCol);
                p->drawRoundedRect(QRectF(x, sy, barW, kSegH), 1.5, 1.5);
            }
        } else {
            QLinearGradient barGrad(x, barRect.bottom(), x, barRect.top());
            QColor low = barColor.darker(145);
            low.setAlphaF(0.78);
            QColor mid = barColor;
            mid.setAlphaF(0.96);
            QColor high = barColor.lighter(140);
            high.setAlphaF(1.0);
            barGrad.setColorAt(0.0, low);
            barGrad.setColorAt(0.65, mid);
            barGrad.setColorAt(1.0, high);

            if (isGlow) {
                QColor halo = barColor;
                halo.setAlphaF(0.26);
                p->setBrush(halo);
                p->drawRoundedRect(QRectF(x - 2.5, qMax(barRect.top(), y - 3.0), barW + 5.0, h + 3.0), 4.0, 4.0);
            }

            p->setBrush(barGrad);
            p->drawRoundedRect(QRectF(x, y, barW, h), qMin(3.0, barW * 0.4), qMin(3.0, barW * 0.4));
        }

        if (m_peakCaps) {
            const qreal peak = static_cast<qreal>(m_frame.peaks[static_cast<size_t>(i)]) * m_sensitivity;
            if (peak > 0.03) {
                const qreal py = barRect.bottom() - qBound<qreal>(0.02, peak, 1.0) * barRect.height() - 3.0;
                QColor capColor = barColor.lighter(160);
                capColor.setAlphaF(0.94);
                p->setBrush(capColor);
                p->drawRoundedRect(QRectF(x, qMax(barRect.top(), py), barW, 2.5), 1.0, 1.0);
            }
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
    const QColor lead = samplePalette(0.5, 0.0);

    // Subtle baseline.
    QColor base = lead;
    base.setAlphaF(0.18);
    p->setPen(QPen(base, 1.0));
    p->drawLine(QPointF(rect.left(), midY), QPointF(rect.right(), midY));

    QLinearGradient strokeGrad(rect.left(), midY, rect.right(), midY);
    strokeGrad.setColorAt(0.0, samplePalette(0.05, 0.2));
    strokeGrad.setColorAt(0.5, samplePalette(0.50, 0.3));
    strokeGrad.setColorAt(1.0, samplePalette(0.95, 0.2));

    auto drawTrace = [&](const std::array<float, kPts> &wave, qreal alpha, qreal widthPx, bool gradient) {
        QPainterPath path;
        for (int i = 0; i < kPts; ++i) {
            const qreal x = rect.left() + (rect.width() * i) / (kPts - 1);
            const qreal sample = qBound<qreal>(-1.0, static_cast<qreal>(wave[static_cast<size_t>(i)]) * m_sensitivity, 1.0);
            const qreal y = midY - sample * amp;
            if (i == 0)
                path.moveTo(x, y);
            else
                path.lineTo(x, y);
        }
        p->save();
        p->setOpacity(alpha);
        QPen pen(gradient ? QBrush(strokeGrad) : QBrush(lead), widthPx, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin);
        p->setPen(pen);
        p->setBrush(Qt::NoBrush);
        p->drawPath(path);
        p->restore();
    };

    const bool isGlow = (m_barStyle == QStringLiteral("glow"));
    const size_t total = m_history.size();
    for (size_t i = 0; i < total; ++i) {
        const bool newest = (i + 1 == total);
        const qreal age = static_cast<qreal>(i + 1) / static_cast<qreal>(qMax<size_t>(1, total));
        if (newest) {
            drawTrace(m_history[i], isGlow ? 0.42 : 0.28, fullHeight ? (isGlow ? 9.0 : 6.0) : 4.5, true);
            drawTrace(m_history[i], 0.98, fullHeight ? 2.6 : 2.0, true);
        } else {
            drawTrace(m_history[i], age * 0.22, fullHeight ? 1.5 : 1.1, false);
        }
    }

    if (m_history.empty())
        drawTrace(m_frame.waveform, 0.5, 1.6, true);
}

void VisualizerItem::paintRadialBloom(QPainter *p, const QRectF &rect) {
    constexpr int kBars = AudioAnalysisFrame::kSpectrumBands;
    const QPointF center = rect.center();
    const qreal minDim = qMin(rect.width(), rect.height());
    const qreal baseR = minDim * (0.19 + qMin<qreal>(0.10, bassLevel() * 0.065));
    const qreal maxReach = minDim * 0.27;
    const bool isGlow = (m_barStyle == QStringLiteral("glow"));
    const bool isMirror = (m_barStyle == QStringLiteral("mirror"));

    // Soft core aura halo pulsing on bass.
    if (m_showGrid || isGlow) {
        QRadialGradient coreGlow(center, baseR * 1.9);
        QColor c0 = samplePalette(0.5, rmsLevel() * 0.5);
        c0.setAlphaF(qBound<qreal>(0.10, (isGlow ? 0.28 : 0.16) + bassLevel() * 0.22, 0.52));
        coreGlow.setColorAt(0.0, c0);
        c0.setAlphaF(0.0);
        coreGlow.setColorAt(1.0, c0);
        p->setPen(Qt::NoPen);
        p->setBrush(coreGlow);
        p->drawEllipse(center, baseR * 1.9, baseR * 1.9);
    }

    // Inner bass pulse ring.
    QColor ringColor = samplePalette(0.35, rmsLevel() * 0.4);
    ringColor.setAlphaF(qBound<qreal>(0.25, 0.30 + rmsLevel() * 0.45, 0.90));
    p->setPen(QPen(ringColor, isGlow ? 3.0 : 2.0));
    p->setBrush(Qt::NoBrush);
    p->drawEllipse(center, baseR - 6.0, baseR - 6.0);

    // Radial frequency rays (with optional slow spin & mirror inward rays).
    for (int i = 0; i < kBars; ++i) {
        const qreal freqT = static_cast<qreal>(i) / static_cast<qreal>(kBars);
        const double angle = freqT * kTwoPi - kTwoPi * 0.25 + m_bloomAngle;
        const qreal level = qBound<qreal>(0.04, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(i)]) * m_sensitivity, 1.0);
        const qreal r0 = isMirror ? qMax<qreal>(baseR * 0.45, baseR - level * maxReach * 0.35) : baseR;
        const qreal r1 = baseR + level * maxReach;
        const QPointF p0(center.x() + std::cos(angle) * r0, center.y() + std::sin(angle) * r0);
        const QPointF p1(center.x() + std::cos(angle) * r1, center.y() + std::sin(angle) * r1);

        QColor ray = samplePalette(freqT, level * 0.55);
        const qreal rayW = qMax(2.2, minDim * 0.0085);
        if (isGlow) {
            QColor halo = ray;
            halo.setAlphaF(0.28);
            p->setPen(QPen(halo, rayW * 2.4, Qt::SolidLine, Qt::RoundCap));
            p->drawLine(p0, p1);
        }
        ray.setAlphaF(0.60 + level * 0.40);
        p->setPen(QPen(ray, rayW, Qt::SolidLine, Qt::RoundCap));
        p->drawLine(p0, p1);

        if (m_peakCaps) {
            const qreal peak = qBound<qreal>(0.04, static_cast<qreal>(m_frame.peaks[static_cast<size_t>(i)]) * m_sensitivity, 1.0);
            const qreal pr = baseR + peak * maxReach + 5.0;
            const QPointF dot(center.x() + std::cos(angle) * pr, center.y() + std::sin(angle) * pr);
            QColor cap = ray.lighter(155);
            cap.setAlphaF(0.9);
            p->setPen(Qt::NoPen);
            p->setBrush(cap);
            p->drawEllipse(dot, qMax(1.6, rayW * 0.45), qMax(1.6, rayW * 0.45));
        }
    }

    // Center live oscilloscope ring.
    constexpr int kPts = AudioAnalysisFrame::kWaveformPoints;
    QPainterPath loop;
    for (int i = 0; i <= kPts; ++i) {
        const int idx = i % kPts;
        const double angle = (static_cast<double>(idx) / kPts) * kTwoPi - m_bloomAngle * 0.5;
        const qreal sample = qBound<qreal>(-1.0, static_cast<qreal>(m_frame.waveform[static_cast<size_t>(idx)]) * m_sensitivity, 1.0);
        const qreal r = baseR * 0.62 + sample * (baseR * 0.28);
        const QPointF pt(center.x() + std::cos(angle) * r, center.y() + std::sin(angle) * r);
        if (i == 0)
            loop.moveTo(pt);
        else
            loop.lineTo(pt);
    }
    QColor waveCol = samplePalette(0.65, 0.55);
    waveCol.setAlphaF(0.88);
    p->setPen(QPen(waveCol, isGlow ? 2.4 : 1.8));
    p->setBrush(Qt::NoBrush);
    p->drawPath(loop);
}

void VisualizerItem::paintTteMatrix(QPainter *p, const QRectF &rect) {
    QFont mono = QFontDatabase::systemFont(QFontDatabase::FixedFont);
    mono.setPixelSize(14);
    mono.setBold(true);
    p->setFont(mono);

    const int cols = qBound(24, static_cast<int>(rect.width() / 16.0), 64);
    const int rows = qBound(12, static_cast<int>(rect.height() / 20.0), 34);
    const qreal cellW = rect.width() / cols;
    const qreal cellH = rect.height() / rows;
    const bool isGlow = (m_barStyle == QStringLiteral("glow"));

    // Ensure drops are initialized even before first audio tick (e.g. offscreen render / paused).
    if (m_matrixDrops.size() < 64) {
        m_matrixDrops.resize(64);
        for (int i = 0; i < 64; ++i) {
            const quint32 h = fastHash(static_cast<quint32>(i * 7919 + 17));
            m_matrixDrops[i].y = static_cast<qreal>(h % 100) / 100.0;
            m_matrixDrops[i].speed = 0.25 + static_cast<qreal>((h >> 8) % 100) / 220.0;
            m_matrixDrops[i].length = 6 + static_cast<int>((h >> 16) % 12);
            m_matrixDrops[i].seed = h;
        }
    }

    const qreal bass = bassLevel();
    for (int c = 0; c < cols; ++c) {
        const int bandIdx = qBound(0, (c * AudioAnalysisFrame::kSpectrumBands) / cols,
                                   AudioAnalysisFrame::kSpectrumBands - 1);
        const qreal band = qBound<qreal>(0.0, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(bandIdx)]) * m_sensitivity, 1.0);
        const MatrixDrop &drop = m_matrixDrops[bandIdx];
        const int headRow = static_cast<int>(drop.y * rows);
        const int trailLen = drop.length + static_cast<int>(band * 10.0);
        const qreal freqT = static_cast<qreal>(c) / static_cast<qreal>(qMax(1, cols - 1));
        const QColor colBase = samplePalette(freqT, band * 0.45);

        for (int k = 0; k < trailLen; ++k) {
            const int r = headRow - k;
            if (r < 0 || r >= rows)
                continue;
            const qreal fade = 1.0 - (static_cast<qreal>(k) / static_cast<qreal>(trailLen));
            const QRectF cell(rect.left() + c * cellW, rect.top() + r * cellH, cellW, cellH);
            const QChar ch = matrixGlyph(drop.seed + static_cast<quint32>(r * 131 + (m_frameCount / 4) * (k == 0 ? 7 : 1)));

            if (k == 0) {
                QColor headCol = lerpColor(colBase.lighter(155), QColor(Qt::white), 0.55 + qMin<qreal>(0.45, bass * 0.5));
                headCol.setAlphaF(0.95);
                if (isGlow) {
                    QColor halo = colBase;
                    halo.setAlphaF(0.35);
                    p->fillRect(cell.adjusted(-2, -1, 2, 1), halo);
                }
                p->setPen(headCol);
            } else {
                QColor trailCol = colBase;
                trailCol.setAlphaF(qBound<qreal>(0.08, fade * fade * (0.65 + band * 0.35), 0.92));
                p->setPen(trailCol);
            }
            p->drawText(cell, Qt::AlignCenter, QString(ch));
        }
    }

    // Signature TTE decrypted track banner floating in center (yields to live lyrics overlay when active).
    const QString headline = m_trackTitle.isEmpty() ? QStringLiteral("OMELODY") : m_trackTitle.toUpper();
    const QString subline = m_trackArtist;
    if (!m_hideCenterBanner && !headline.isEmpty()) {
        QFont bannerFont = mono;
        bannerFont.setPixelSize(qBound(18, static_cast<int>(rect.width() * 0.030), 30));
        bannerFont.setBold(true);
        bannerFont.setLetterSpacing(QFont::AbsoluteSpacing, 3.0);
        p->setFont(bannerFont);

        const QRectF plate(rect.center().x() - qMin(rect.width() * 0.42, 340.0),
                           rect.center().y() - 40.0,
                           qMin(rect.width() * 0.84, 680.0),
                           subline.isEmpty() ? 56.0 : 80.0);
        QColor plateBg = m_background;
        plateBg.setAlphaF(0.76);
        QColor borderCol = samplePalette(0.5, bass * 0.5);
        borderCol.setAlphaF(0.45 + qMin<qreal>(0.4, bass * 0.4));
        p->setPen(QPen(borderCol, 1.2));
        p->setBrush(plateBg);
        p->drawRoundedRect(plate, 10.0, 10.0);

        QColor titleCol = lerpColor(samplePalette(0.5, 0.6), QColor(Qt::white), 0.45);
        p->setPen(titleCol);
        const QFontMetrics fm(bannerFont);
        const QString elided = fm.elidedText(headline, Qt::ElideRight, static_cast<int>(plate.width() - 28));
        p->drawText(plate.adjusted(14, 10, -14, subline.isEmpty() ? -10 : -32), Qt::AlignCenter, elided);

        if (!subline.isEmpty()) {
            QFont subFont = mono;
            subFont.setPixelSize(12);
            subFont.setBold(false);
            subFont.setLetterSpacing(QFont::AbsoluteSpacing, 1.5);
            p->setFont(subFont);
            QColor subCol = samplePalette(0.75, 0.2);
            subCol.setAlphaF(0.85);
            p->setPen(subCol);
            const QFontMetrics sfm(subFont);
            p->drawText(plate.adjusted(14, 44, -14, -10), Qt::AlignCenter,
                        sfm.elidedText(subline, Qt::ElideRight, static_cast<int>(plate.width() - 28)));
        }
    }
}

void VisualizerItem::paintTteBeams(QPainter *p, const QRectF &rect) {
    QFont mono = QFontDatabase::systemFont(QFontDatabase::FixedFont);
    mono.setPixelSize(14);
    mono.setBold(true);
    p->setFont(mono);

    const int cols = qBound(28, static_cast<int>(rect.width() / 15.0), 70);
    const int rows = qBound(14, static_cast<int>(rect.height() / 20.0), 32);
    const qreal cellW = rect.width() / cols;
    const qreal cellH = rect.height() / rows;
    const bool isGlow = (m_barStyle == QStringLiteral("glow"));

    // Always maintain active criss-crossing beams so the stage stays vivid & unmistakably TTE Beams.
    QVector<BeamPulse> activeBeams = m_beams;
    if (activeBeams.size() < 4) {
        const qreal phase = std::fmod(m_shaderTime * 0.42, 1.4);
        activeBeams.append({true, 0.28, std::fmod(phase + 0.15, 1.4), 1.0, 1.0, 0.18});
        activeBeams.append({true, 0.50, std::fmod(phase + 0.55, 1.4), 1.0, 1.15, 0.50});
        activeBeams.append({true, 0.72, std::fmod(phase + 0.92, 1.4), 1.0, 0.95, 0.82});
        activeBeams.append({false, 0.24, std::fmod(phase + 0.35, 1.4), 1.0, 0.95, 0.32});
        activeBeams.append({false, 0.52, std::fmod(phase + 0.78, 1.4), 1.0, 1.10, 0.65});
        activeBeams.append({false, 0.78, std::fmod(phase + 1.10, 1.4), 1.0, 0.95, 0.90});
    }

    // Center text lines embedded directly into the character grid (yields to live lyrics overlay when active).
    const QString line1 = m_hideCenterBanner
                              ? QString()
                              : (m_trackTitle.isEmpty() ? QStringLiteral("OMELODY") : m_trackTitle.toUpper()).left(cols - 4);
    const QString line2 = m_hideCenterBanner ? QString() : m_trackArtist.left(cols - 4);
    const int row1 = rows / 2 - (line2.isEmpty() ? 0 : 1);
    const int row2 = row1 + 2;
    const int start1 = (cols - static_cast<int>(line1.size())) / 2;
    const int start2 = (cols - static_cast<int>(line2.size())) / 2;

    for (int r = 0; r < rows; ++r) {
        const qreal ny = (r + 0.5) / static_cast<qreal>(rows);
        for (int c = 0; c < cols; ++c) {
            const qreal nx = (c + 0.5) / static_cast<qreal>(cols);

            bool isTextCell = false;
            QChar textChar;
            if (r == row1 && c >= start1 && c < start1 + line1.size()) {
                textChar = line1.at(c - start1);
                isTextCell = !textChar.isSpace();
            } else if (!line2.isEmpty() && r == row2 && c >= start2 && c < start2 + line2.size()) {
                textChar = line2.at(c - start2);
                isTextCell = !textChar.isSpace();
            }

            qreal energy = 0.0;
            qreal bestHue = nx;
            bool hitH = false;
            bool hitV = false;
            bool isHead = false;

            for (const BeamPulse &b : activeBeams) {
                if (b.horizontal) {
                    const qreal dy = std::abs(ny - b.pos);
                    if (dy < 0.055) {
                        const qreal distBehindHead = b.progress - nx;
                        if (distBehindHead >= -0.05 && distBehindHead <= 0.62) {
                            const bool nearHead = (distBehindHead < 0.08);
                            const qreal headBoost = nearHead ? 1.15 : (1.0 - distBehindHead / 0.62);
                            const qreal contrib = headBoost * (1.0 - dy / 0.055) * b.intensity;
                            if (contrib > energy) {
                                energy = contrib;
                                bestHue = b.hueT;
                                isHead = nearHead && dy < 0.025;
                            }
                            hitH = true;
                        }
                    }
                } else {
                    const qreal dx = std::abs(nx - b.pos);
                    if (dx < 0.032) {
                        const qreal distBehindHead = b.progress - ny;
                        if (distBehindHead >= -0.05 && distBehindHead <= 0.68) {
                            const bool nearHead = (distBehindHead < 0.09);
                            const qreal headBoost = nearHead ? 1.15 : (1.0 - distBehindHead / 0.68);
                            const qreal contrib = headBoost * (1.0 - dx / 0.032) * b.intensity;
                            if (contrib > energy) {
                                energy = contrib;
                                bestHue = b.hueT;
                                isHead = nearHead && dx < 0.018;
                            }
                            hitV = true;
                        }
                    }
                }
            }

            const int bandIdx = qBound(0, (c * AudioAnalysisFrame::kSpectrumBands) / cols,
                                       AudioAnalysisFrame::kSpectrumBands - 1);
            const qreal spec = qBound<qreal>(0.0, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(bandIdx)]) * m_sensitivity, 1.0);
            const QRectF cell(rect.left() + c * cellW, rect.top() + r * cellH, cellW, cellH);

            if (!isTextCell && energy < 0.08) {
                if ((r % 2 == 0) && (c % 2 == 0)) {
                    QColor dim = samplePalette(nx, 0.0);
                    dim.setAlphaF(qBound<qreal>(0.07, 0.09 + spec * 0.25, 0.34));
                    p->setPen(dim);
                    p->drawText(cell, Qt::AlignCenter, QStringLiteral("·"));
                }
                continue;
            }

            const QColor palCol = samplePalette(bestHue, qMin<qreal>(1.0, energy * 0.75));

            if (isTextCell) {
                const qreal lit = qBound<qreal>(0.68, 0.72 + energy * 0.45 + spec * 0.25, 1.0);
                QColor col = lerpColor(palCol.lighter(135), QColor(Qt::white), qBound<qreal>(0.25, 0.35 + energy * 0.60, 0.95));
                col.setAlphaF(lit);
                if (energy > 0.25 || isGlow) {
                    QColor halo = palCol;
                    halo.setAlphaF(qBound<qreal>(0.16, energy * 0.38, 0.45));
                    p->fillRect(cell.adjusted(-2, -1, 2, 1), halo);
                }
                p->setPen(col);
                p->drawText(cell, Qt::AlignCenter, QString(textChar));
            } else {
                QChar glyph;
                if (isHead)
                    glyph = QChar(0x2593); // ▓
                else if (hitH && hitV)
                    glyph = QChar(0x254B); // ╋
                else if (hitH)
                    glyph = energy > 0.55 ? QChar(0x2501) : QChar(0x2500); // ━ / ─
                else
                    glyph = energy > 0.55 ? QChar(0x2503) : QChar(0x2502); // ┃ / │

                QColor col = (isHead || energy > 0.65) ? lerpColor(palCol, QColor(Qt::white), isHead ? 0.75 : 0.45) : palCol;
                col.setAlphaF(qBound<qreal>(0.22, energy * 0.95, 1.0));
                if (isHead || (isGlow && energy > 0.40)) {
                    QColor halo = palCol;
                    halo.setAlphaF(isHead ? 0.36 : 0.24);
                    p->fillRect(cell.adjusted(-2, -1, 2, 1), halo);
                }
                p->setPen(col);
                p->drawText(cell, Qt::AlignCenter, QString(glyph));
            }
        }
    }
}

void VisualizerItem::paintTteWaves(QPainter *p, const QRectF &rect) {
    QFont mono = QFontDatabase::systemFont(QFontDatabase::FixedFont);
    mono.setPixelSize(13);
    mono.setBold(true);
    p->setFont(mono);

    const int cols = qBound(28, static_cast<int>(rect.width() / 15.0), 64);
    const int rows = qBound(14, static_cast<int>(rect.height() / 19.0), 34);
    const qreal cellW = rect.width() / cols;
    const qreal cellH = rect.height() / rows;
    const bool isMirror = (m_barStyle == QStringLiteral("mirror"));
    const bool isGlow = (m_barStyle == QStringLiteral("glow"));

    const qreal t = m_shaderTime * 1.4;
    const qreal bass = bassLevel();
    const qreal mid = midLevel();

    for (int c = 0; c < cols; ++c) {
        const qreal nx = static_cast<qreal>(c) / static_cast<qreal>(qMax(1, cols - 1));
        const int bandIdx = qBound(0, (c * AudioAnalysisFrame::kSpectrumBands) / cols,
                                   AudioAnalysisFrame::kSpectrumBands - 1);
        const qreal spec = qBound<qreal>(0.0, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(bandIdx)]) * m_sensitivity, 1.0);

        const qreal w1 = 0.5 + 0.22 * std::sin(nx * 6.2 + t * 1.5) * (0.45 + bass * 0.95)
                       + 0.12 * std::cos(nx * 12.5 - t * 2.1) * (0.35 + mid * 0.85);
        const qreal crestHeight = qBound<qreal>(0.08, 0.14 + spec * 0.72 + (w1 - 0.5) * 0.38, 0.96);

        for (int r = 0; r < rows; ++r) {
            const qreal ny = static_cast<qreal>(r) / static_cast<qreal>(qMax(1, rows - 1));
            qreal depth = 0.0;
            if (isMirror) {
                const qreal distFromCenter = std::abs(ny - 0.5) * 2.0;
                depth = crestHeight - distFromCenter;
            } else {
                const qreal fromBottom = 1.0 - ny;
                depth = crestHeight - fromBottom;
            }
            if (depth < -0.06)
                continue;

            const qreal crestProximity = qBound<qreal>(0.0, 1.0 - std::abs(depth) * 3.8, 1.0);
            const qreal intensity = qBound<qreal>(0.12, 0.25 + crestProximity * 0.75 + spec * 0.25, 1.0);
            const QChar glyph = waveGlyph(intensity);
            if (glyph == QLatin1Char(' '))
                continue;

            const QRectF cell(rect.left() + c * cellW, rect.top() + r * cellH, cellW, cellH);
            QColor col = samplePalette(nx, crestProximity * 0.65);
            if (crestProximity > 0.72)
                col = lerpColor(col, QColor(Qt::white), 0.35);
            col.setAlphaF(qBound<qreal>(0.18, 0.28 + crestProximity * 0.70, 0.98));

            if (isGlow && crestProximity > 0.68) {
                QColor halo = col;
                halo.setAlphaF(0.24);
                p->fillRect(cell.adjusted(-1, -1, 1, 1), halo);
            }
            p->setPen(col);
            p->drawText(cell, Qt::AlignCenter, QString(glyph));
        }
    }
}

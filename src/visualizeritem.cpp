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

// High-resolution 2x4 Unicode Braille canvas (each character cell holds 8 sub-pixels).
// Standard Braille dot bit mapping:
//   (0,0)=0x01  (1,0)=0x08
//   (0,1)=0x02  (1,1)=0x10
//   (0,2)=0x04  (1,2)=0x20
//   (0,3)=0x40  (1,3)=0x80
struct BrailleCanvas {
    int cols = 0;
    int rows = 0;
    int pxW = 0;
    int pxH = 0;
    QVector<quint8> masks;
    QVector<float> heat;
    QVector<float> hue;

    void resize(int c, int r) {
        cols = qMax(1, c);
        rows = qMax(1, r);
        pxW = cols * 2;
        pxH = rows * 4;
        const int n = cols * rows;
        masks.fill(0, n);
        heat.fill(0.0f, n);
        hue.fill(0.5f, n);
    }

    void setPixel(int x, int y, float intensity, float hueT) {
        if (x < 0 || x >= pxW || y < 0 || y >= pxH)
            return;
        static constexpr quint8 kDotBit[2][4] = {
            {0x01, 0x02, 0x04, 0x40},
            {0x08, 0x10, 0x20, 0x80},
        };
        const int cx = x >> 1;
        const int cy = y >> 2;
        const int idx = cy * cols + cx;
        masks[idx] |= kDotBit[x & 1][y & 3];
        if (intensity > heat[idx]) {
            heat[idx] = intensity;
            hue[idx] = hueT;
        }
    }

    void drawLine(qreal x0, qreal y0, qreal x1, qreal y1, float intensity, float hueT) {
        const qreal dx = x1 - x0;
        const qreal dy = y1 - y0;
        const int steps = qMax(1, static_cast<int>(std::ceil(qMax(std::abs(dx), std::abs(dy)))));
        for (int i = 0; i <= steps; ++i) {
            const qreal u = static_cast<qreal>(i) / static_cast<qreal>(steps);
            setPixel(static_cast<int>(std::lround(x0 + dx * u)),
                     static_cast<int>(std::lround(y0 + dy * u)), intensity, hueT);
        }
    }
};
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
    const int clamped = qBound(0, mode, 9);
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

    // Advance cliamp-inspired Matrix rain & real-time Flames simulation when active.
    if (m_mode == 6) {
        constexpr int kDropCount = 128; // 2 overlapping parallax streams per 64 FFT bands
        if (m_matrixDrops.size() != kDropCount) {
            m_matrixDrops.resize(kDropCount);
            for (int i = 0; i < kDropCount; ++i) {
                const quint32 h = fastHash(static_cast<quint32>(i * 7919 + 17));
                const bool fg = (i < 64);
                m_matrixDrops[i].y = static_cast<qreal>(h % 120) / 100.0;
                m_matrixDrops[i].speed = (fg ? 0.34 : 0.18) + static_cast<qreal>((h >> 8) % 100) / (fg ? 180.0 : 280.0);
                m_matrixDrops[i].length = (fg ? 9 : 6) + static_cast<int>((h >> 16) % 12);
                m_matrixDrops[i].seed = h;
                m_matrixDrops[i].foreground = fg;
            }
        }
        const qreal motionScale = m_reducedMotion ? 0.35 : 1.0;
        for (int i = 0; i < kDropCount; ++i) {
            const int bandIdx = i % AudioAnalysisFrame::kSpectrumBands;
            const qreal band =
                qBound<qreal>(0.0, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(bandIdx)]) * m_sensitivity, 1.4);
            m_matrixDrops[i].y += dt * (m_matrixDrops[i].speed + band * (m_matrixDrops[i].foreground ? 1.35 : 0.75)) * motionScale;
            if (m_matrixDrops[i].y > 1.55) {
                m_matrixDrops[i].y = -0.10 - static_cast<qreal>(fastHash(m_matrixDrops[i].seed + m_frameCount) % 35) / 100.0;
                m_matrixDrops[i].seed = fastHash(m_matrixDrops[i].seed ^ static_cast<quint32>(m_frameCount + i * 31));
            }
        }
    } else if (m_mode == 7 && m_fireCols > 0 && m_fireRows > 0) {
        // Real-time Doom/cliamp cellular fire propagation fueled by 64-band FFT at the base row.
        const int cols = m_fireCols;
        const int rows = m_fireRows;
        if (m_fireHeat.size() == cols * rows) {
            const qreal bass = bassLevel();
            // Seed bottom row from live FFT bands + gentle smoldering floor when idle.
            for (int c = 0; c < cols; ++c) {
                const int bandIdx = qBound(0, (c * AudioAnalysisFrame::kSpectrumBands) / cols,
                                           AudioAnalysisFrame::kSpectrumBands - 1);
                const float spec = static_cast<float>(
                    qBound<qreal>(0.0, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(bandIdx)]) * m_sensitivity, 1.35));
                const quint32 rnd = fastHash(static_cast<quint32>(m_frameCount * 131 + c * 977));
                const float flicker = static_cast<float>(rnd % 100) / 280.0f;
                const float idleBed = 0.56f + 0.20f * static_cast<float>(std::sin(m_shaderTime * 2.8 + c * 0.28));
                const float fuel = qBound(0.0f, qMax(idleBed, 0.45f + spec * 1.15f + static_cast<float>(bass) * 0.35f) + flicker, 1.35f);
                m_fireHeat[(rows - 1) * cols + c] = fuel;
            }
            // Propagate heat upward with turbulent wind drift and cooling.
            const float coolBase = m_reducedMotion ? 0.040f : 0.025f;
            for (int r = 0; r < rows - 1; ++r) {
                for (int c = 0; c < cols; ++c) {
                    const quint32 rnd = fastHash(static_cast<quint32>(m_frameCount * 733 + r * 193 + c * 47));
                    const int drift = static_cast<int>(rnd % 3) - 1;
                    const int srcC = qBound(0, c + drift, cols - 1);
                    const int below1 = (r + 1) * cols + srcC;
                    const int below2 = qMin(rows - 1, r + 2) * cols + c;
                    const float avg = m_fireHeat[below1] * 0.68f + m_fireHeat[below2] * 0.32f;
                    const float decay = coolBase + static_cast<float>((rnd >> 6) % 100) / 1900.0f;
                    m_fireHeat[r * cols + c] = qMax(0.0f, avg - decay);
                }
            }
        }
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
        paintCliampFlames(painter, inner);
        break;
    case 8:
        paintCliampWormhole(painter, inner);
        break;
    case 9:
        paintCliampBrailleWaves(painter, inner);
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

    const int cols = qBound(28, static_cast<int>(rect.width() / 15.0), 64);
    const int rows = qBound(14, static_cast<int>(rect.height() / 19.0), 34);
    const qreal cellW = rect.width() / cols;
    const qreal cellH = rect.height() / rows;
    const bool isGlow = (m_barStyle == QStringLiteral("glow"));

    // Initialize 2 overlapping parallax streams per 64 FFT bands so the stage stays lush and dense.
    if (m_matrixDrops.size() < 128) {
        m_matrixDrops.resize(128);
        for (int i = 0; i < 128; ++i) {
            const quint32 h = fastHash(static_cast<quint32>(i * 7919 + 17));
            const bool fg = (i < 64);
            m_matrixDrops[i].y = static_cast<qreal>(h % 120) / 100.0;
            m_matrixDrops[i].speed = (fg ? 0.34 : 0.18) + static_cast<qreal>((h >> 8) % 100) / (fg ? 180.0 : 280.0);
            m_matrixDrops[i].length = (fg ? 9 : 6) + static_cast<int>((h >> 16) % 12);
            m_matrixDrops[i].seed = h;
            m_matrixDrops[i].foreground = fg;
        }
    }

    const qreal bass = bassLevel();
    for (int pass = 0; pass < 2; ++pass) {
        const bool fgPass = (pass == 1);
        for (int c = 0; c < cols; ++c) {
            const int bandIdx = qBound(0, (c * AudioAnalysisFrame::kSpectrumBands) / cols,
                                       AudioAnalysisFrame::kSpectrumBands - 1);
            const qreal band = qBound<qreal>(0.0, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(bandIdx)]) * m_sensitivity, 1.0);
            const MatrixDrop &drop = m_matrixDrops[fgPass ? bandIdx : (64 + bandIdx)];
            const int headRow = static_cast<int>(drop.y * rows);
            const int trailLen = drop.length + static_cast<int>(band * (fgPass ? 12.0 : 6.0));
            const qreal freqT = static_cast<qreal>(c) / static_cast<qreal>(qMax(1, cols - 1));
            const QColor colBase = samplePalette(freqT, band * 0.45);

            for (int k = 0; k < trailLen; ++k) {
                const int r = headRow - k;
                if (r < 0 || r >= rows)
                    continue;
                const qreal fade = 1.0 - (static_cast<qreal>(k) / static_cast<qreal>(trailLen));
                const QRectF cell(rect.left() + c * cellW, rect.top() + r * cellH, cellW, cellH);
                const QChar ch = matrixGlyph(drop.seed + static_cast<quint32>(r * 131 + (m_frameCount / 4) * (k == 0 ? 7 : 1)));

                if (k == 0 && fgPass) {
                    QColor headCol = lerpColor(colBase.lighter(155), QColor(Qt::white), 0.55 + qMin<qreal>(0.45, bass * 0.5));
                    headCol.setAlphaF(0.98);
                    if (isGlow) {
                        QColor halo = colBase;
                        halo.setAlphaF(0.35);
                        p->fillRect(cell.adjusted(-2, -1, 2, 1), halo);
                    }
                    p->setPen(headCol);
                } else {
                    QColor trailCol = colBase;
                    const qreal layerAlpha = fgPass ? (0.72 + band * 0.28) : 0.34;
                    trailCol.setAlphaF(qBound<qreal>(0.06, fade * fade * layerAlpha, 0.94));
                    p->setPen(trailCol);
                }
                p->drawText(cell, Qt::AlignCenter, QString(ch));
            }
        }
    }

    // Subtle rising FFT digital floor along the bottom row.
    for (int c = 0; c < cols; ++c) {
        const int bandIdx = qBound(0, (c * AudioAnalysisFrame::kSpectrumBands) / cols,
                                   AudioAnalysisFrame::kSpectrumBands - 1);
        const qreal band = qBound<qreal>(0.0, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(bandIdx)]) * m_sensitivity, 1.0);
        const int litRows = static_cast<int>(band * rows * 0.28);
        const qreal freqT = static_cast<qreal>(c) / static_cast<qreal>(qMax(1, cols - 1));
        for (int b = 0; b < litRows; ++b) {
            const int r = rows - 1 - b;
            const QRectF cell(rect.left() + c * cellW, rect.top() + r * cellH, cellW, cellH);
            QColor col = samplePalette(freqT, 0.6);
            col.setAlphaF(0.28 + 0.5 * (1.0 - static_cast<qreal>(b) / qMax(1, litRows)));
            p->setPen(col);
            p->drawText(cell, Qt::AlignCenter, b == litRows - 1 ? QStringLiteral("▓") : QStringLiteral("▒"));
        }
    }

    // Floating decrypted track plate (yields cleanly when synced lyrics overlay is active).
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

void VisualizerItem::paintCliampFlames(QPainter *p, const QRectF &rect) {
    QFont mono = QFontDatabase::systemFont(QFontDatabase::FixedFont);
    mono.setPixelSize(14);
    mono.setBold(true);
    p->setFont(mono);

    const int cols = qBound(32, static_cast<int>(rect.width() / 13.0), 76);
    const int rows = qBound(16, static_cast<int>(rect.height() / 17.0), 34);
    const qreal cellW = rect.width() / cols;
    const qreal cellH = rect.height() / rows;
    const bool isGlow = (m_barStyle == QStringLiteral("glow"));
    const bool isMirror = (m_barStyle == QStringLiteral("mirror"));

    if (m_fireCols != cols || m_fireRows != rows || m_fireHeat.size() != cols * rows) {
        m_fireCols = cols;
        m_fireRows = rows;
        m_fireHeat.fill(0.0f, cols * rows);
        // Pre-warm a realistic ember bed so Flames looks immediately alive even on frame 0.
        for (int r = rows - 1; r >= 0; --r) {
            const float heightFrac = static_cast<float>(rows - 1 - r) / static_cast<float>(qMax(1, rows - 1));
            for (int c = 0; c < cols; ++c) {
                const float wave = 0.5f + 0.5f * static_cast<float>(std::sin(c * 0.35 + r * 0.22));
                const float ember = qMax(0.0f, (0.72f + wave * 0.28f) - heightFrac * 1.45f);
                m_fireHeat[r * cols + c] = ember;
            }
        }
    }

    static const QString kFlameRamp = QStringLiteral(" ·.:░▒▓█");
    for (int r = 0; r < rows; ++r) {
        const qreal ny = static_cast<qreal>(r) / static_cast<qreal>(qMax(1, rows - 1));
        for (int c = 0; c < cols; ++c) {
            const int srcRow = isMirror ? (rows - 1 - std::abs(r - rows / 2) * 2) : r;
            const float heat = m_fireHeat[qBound(0, srcRow, rows - 1) * cols + c];
            if (heat < 0.06f)
                continue;

            const qreal h = qBound<qreal>(0.0, static_cast<qreal>(heat), 1.2);
            const int gIdx = qBound(1, static_cast<int>(qMin<qreal>(1.0, h) * (kFlameRamp.size() - 1)),
                                    static_cast<int>(kFlameRamp.size()) - 1);
            const QChar glyph = kFlameRamp.at(gIdx);
            const QRectF cell(rect.left() + c * cellW, rect.top() + r * cellH, cellW, cellH);

            // Map heat through active palette: low heat -> deep color 0, mid -> color 1, hot -> color 2 -> white core!
            QColor col = samplePalette(qMin<qreal>(1.0, h * 0.92), qMax<qreal>(0.0, h - 0.55));
            if (h > 0.88)
                col = lerpColor(col, QColor(Qt::white), qMin<qreal>(0.82, (h - 0.88) * 2.4));
            col.setAlphaF(qBound<qreal>(0.22, 0.25 + h * 0.78, 1.0));

            if (isGlow && h > 0.55) {
                QColor halo = col;
                halo.setAlphaF(qBound<qreal>(0.10, (h - 0.50) * 0.34, 0.32));
                p->fillRect(cell.adjusted(-1, -1, 1, 1), halo);
            }
            p->setPen(col);
            p->drawText(cell, Qt::AlignCenter, QString(glyph));
            Q_UNUSED(ny);
        }
    }
}

void VisualizerItem::paintCliampWormhole(QPainter *p, const QRectF &rect) {
    QFont mono = QFontDatabase::systemFont(QFontDatabase::FixedFont);
    mono.setPixelSize(15);
    mono.setBold(false);
    p->setFont(mono);

    const int cols = qBound(36, static_cast<int>(rect.width() / 11.5), 92);
    const int rows = qBound(16, static_cast<int>(rect.height() / 19.0), 34);
    const qreal cellW = rect.width() / cols;
    const qreal cellH = rect.height() / rows;
    const bool isGlow = (m_barStyle == QStringLiteral("glow"));
    const bool isMirror = (m_barStyle == QStringLiteral("mirror"));

    BrailleCanvas canvas;
    canvas.resize(cols, rows);

    const qreal cx = canvas.pxW * 0.5;
    const qreal cy = canvas.pxH * 0.5;
    const qreal scaleX = canvas.pxW * 0.44;
    const qreal scaleY = canvas.pxH * 0.46;
    const qreal t = m_shaderTime * (m_reducedMotion ? 0.55 : 1.15);
    const qreal bass = bassLevel();
    const qreal mid = midLevel();
    const qreal spin = m_bloomSpin ? (t * 0.48 + mid * 0.4) : 0.0;

    // 1. Flying concentric 3D perspective rings warped by live FFT spectrum!
    constexpr int kRings = 11;
    constexpr int kSegments = 28;
    for (int ring = 0; ring < kRings; ++ring) {
        const qreal zRaw = std::fmod(static_cast<qreal>(ring) / kRings - t * 0.28, 1.0);
        const qreal z = (zRaw < 0.0 ? zRaw + 1.0 : zRaw) * 0.92 + 0.08; // 0.08 (near) .. 1.0 (far)
        const qreal invZ = 0.24 / z;
        const qreal depthFade = qBound<qreal>(0.18, 1.0 - z * 0.85, 1.0);
        const qreal ringRot = spin + z * 1.4;
        const qreal hueT = std::fmod(z * 0.8 + t * 0.08, 1.0);

        qreal prevX = 0.0;
        qreal prevY = 0.0;
        for (int s = 0; s <= kSegments; ++s) {
            const int idx = s % kSegments;
            const double angle = (static_cast<double>(idx) / kSegments) * kTwoPi + ringRot;
            const int bandIdx = (idx * AudioAnalysisFrame::kSpectrumBands) / kSegments;
            const qreal spec = qBound<qreal>(0.0, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(bandIdx)]) * m_sensitivity, 1.0);
            const qreal wobble = 1.0 + spec * 0.42 + bass * 0.16 * std::sin(angle * 3.0 + t * 2.0);
            const qreal x = cx + std::cos(angle) * scaleX * invZ * wobble;
            const qreal y = cy + std::sin(angle) * scaleY * invZ * wobble;
            if (s > 0) {
                canvas.drawLine(prevX, prevY, x, y,
                                static_cast<float>(qBound<qreal>(0.25, depthFade + spec * 0.4, 1.15)),
                                static_cast<float>(hueT));
            }
            prevX = x;
            prevY = y;
        }
    }

    // 2. Radial tunnel wireframe rails converging to the vanishing core.
    constexpr int kSpokes = 12;
    for (int k = 0; k < kSpokes; ++k) {
        const double angle = (static_cast<double>(k) / kSpokes) * kTwoPi + spin * 0.65;
        const int bandIdx = (k * AudioAnalysisFrame::kSpectrumBands) / kSpokes;
        const qreal spec = qBound<qreal>(0.0, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(bandIdx)]) * m_sensitivity, 1.0);
        const qreal x0 = cx + std::cos(angle) * scaleX * 0.12;
        const qreal y0 = cy + std::sin(angle) * scaleY * 0.12;
        const qreal x1 = cx + std::cos(angle) * scaleX * (1.28 + spec * 0.25);
        const qreal y1 = cy + std::sin(angle) * scaleY * (1.28 + spec * 0.25);
        canvas.drawLine(x0, y0, x1, y1, static_cast<float>(0.38 + spec * 0.55),
                        static_cast<float>(static_cast<qreal>(k) / kSpokes));
    }

    // Optional counter-rotating inner prism in Mirror style.
    if (isMirror) {
        constexpr int kInner = 8;
        qreal px = 0.0, py = 0.0;
        for (int i = 0; i <= kInner; ++i) {
            const double angle = (static_cast<double>(i % kInner) / kInner) * kTwoPi - spin * 1.4;
            const qreal r = 0.26 + bass * 0.16;
            const qreal x = cx + std::cos(angle) * scaleX * r;
            const qreal y = cy + std::sin(angle) * scaleY * r;
            if (i > 0)
                canvas.drawLine(px, py, x, y, 1.0f, 0.15f);
            px = x;
            py = y;
        }
    }

    // Flush Braille framebuffer cells to screen.
    for (int r = 0; r < rows; ++r) {
        for (int c = 0; c < cols; ++c) {
            const int idx = r * cols + c;
            const quint8 mask = canvas.masks[idx];
            if (mask == 0)
                continue;
            const QRectF cell(rect.left() + c * cellW, rect.top() + r * cellH, cellW, cellH);
            const qreal h = qBound<qreal>(0.0, static_cast<qreal>(canvas.heat[idx]), 1.2);
            QColor col = samplePalette(static_cast<qreal>(canvas.hue[idx]), qMax<qreal>(0.0, h - 0.5));
            if (h > 0.9)
                col = lerpColor(col, QColor(Qt::white), 0.45);
            col.setAlphaF(qBound<qreal>(0.25, 0.30 + h * 0.70, 1.0));
            if (isGlow && h > 0.65) {
                QColor halo = col;
                halo.setAlphaF(0.22);
                p->fillRect(cell.adjusted(-1, -1, 1, 1), halo);
            }
            p->setPen(col);
            p->drawText(cell, Qt::AlignCenter, QString(QChar(0x2800 + mask)));
        }
    }
}

void VisualizerItem::paintCliampBrailleWaves(QPainter *p, const QRectF &rect) {
    QFont mono = QFontDatabase::systemFont(QFontDatabase::FixedFont);
    mono.setPixelSize(15);
    mono.setBold(false);
    p->setFont(mono);

    const int cols = qBound(36, static_cast<int>(rect.width() / 11.5), 92);
    const int rows = qBound(16, static_cast<int>(rect.height() / 19.0), 34);
    const qreal cellW = rect.width() / cols;
    const qreal cellH = rect.height() / rows;
    const bool isMirror = (m_barStyle == QStringLiteral("mirror"));
    const bool isGlow = (m_barStyle == QStringLiteral("glow"));

    BrailleCanvas canvas;
    canvas.resize(cols, rows);

    const qreal t = m_shaderTime * 1.45;
    const qreal bass = bassLevel();
    const qreal mid = midLevel();

    // Draw 3 layered high-resolution Braille audio wave ribbons + vertical Braille spectrum fill.
    for (int x = 0; x < canvas.pxW; ++x) {
        const qreal nx = static_cast<qreal>(x) / static_cast<qreal>(qMax(1, canvas.pxW - 1));
        const int bandIdx = qBound(0, static_cast<int>(nx * AudioAnalysisFrame::kSpectrumBands),
                                   AudioAnalysisFrame::kSpectrumBands - 1);
        const qreal spec = qBound<qreal>(0.0, static_cast<qreal>(m_frame.spectrum[static_cast<size_t>(bandIdx)]) * m_sensitivity, 1.0);

        const qreal w1 = 0.22 * std::sin(nx * 6.5 + t * 1.6) * (0.45 + bass * 0.95)
                       + 0.10 * std::cos(nx * 14.0 - t * 2.2) * (0.35 + mid * 0.85);
        const qreal amp = qBound<qreal>(0.08, 0.16 + spec * 0.68 + w1 * 0.55, 0.92);

        if (isMirror) {
            const int midY = canvas.pxH / 2;
            const int span = static_cast<int>(amp * (canvas.pxH * 0.45));
            for (int y = midY - span; y <= midY + span; y += 2) {
                const qreal edge = 1.0 - std::abs(y - midY) / static_cast<qreal>(qMax(1, span));
                canvas.setPixel(x, y, static_cast<float>(0.35 + (1.0 - edge) * 0.70), static_cast<float>(nx));
            }
            canvas.setPixel(x, midY - span, 1.15f, static_cast<float>(nx));
            canvas.setPixel(x, midY + span, 1.15f, static_cast<float>(nx));
        } else {
            const int crestY = canvas.pxH - 1 - static_cast<int>(amp * (canvas.pxH * 0.82));
            for (int y = crestY; y < canvas.pxH; y += 2) {
                const qreal nearCrest = qBound<qreal>(0.0, 1.0 - (y - crestY) / static_cast<qreal>(qMax(6, canvas.pxH / 3)), 1.0);
                canvas.setPixel(x, y, static_cast<float>(0.28 + nearCrest * 0.78), static_cast<float>(nx));
            }
            canvas.setPixel(x, crestY, 1.18f, static_cast<float>(nx));
        }
    }

    // Overlay crisp live Braille PCM oscilloscope curve across the upper-mid stage.
    constexpr int kPts = AudioAnalysisFrame::kWaveformPoints;
    qreal prevX = 0.0;
    qreal prevY = canvas.pxH * 0.42;
    for (int i = 0; i < kPts; ++i) {
        const qreal nx = static_cast<qreal>(i) / static_cast<qreal>(kPts - 1);
        const qreal sample = qBound<qreal>(-1.0, static_cast<qreal>(m_frame.waveform[static_cast<size_t>(i)]) * m_sensitivity, 1.0);
        const qreal x = nx * (canvas.pxW - 1);
        const qreal y = canvas.pxH * (isMirror ? 0.5 : 0.36) - sample * (canvas.pxH * 0.24);
        if (i > 0)
            canvas.drawLine(prevX, prevY, x, y, 1.15f, static_cast<float>(std::fmod(nx + 0.35, 1.0)));
        prevX = x;
        prevY = y;
    }

    for (int r = 0; r < rows; ++r) {
        for (int c = 0; c < cols; ++c) {
            const int idx = r * cols + c;
            const quint8 mask = canvas.masks[idx];
            if (mask == 0)
                continue;
            const QRectF cell(rect.left() + c * cellW, rect.top() + r * cellH, cellW, cellH);
            const qreal h = qBound<qreal>(0.0, static_cast<qreal>(canvas.heat[idx]), 1.2);
            QColor col = samplePalette(static_cast<qreal>(canvas.hue[idx]), qMax<qreal>(0.0, h - 0.55));
            if (h > 1.0)
                col = lerpColor(col, QColor(Qt::white), 0.45);
            col.setAlphaF(qBound<qreal>(0.25, 0.32 + h * 0.68, 1.0));
            if (isGlow && h > 0.72) {
                QColor halo = col;
                halo.setAlphaF(0.22);
                p->fillRect(cell.adjusted(-1, -1, 1, 1), halo);
            }
            p->setPen(col);
            p->drawText(cell, Qt::AlignCenter, QString(QChar(0x2800 + mask)));
        }
    }
}

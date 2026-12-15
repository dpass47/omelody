#pragma once

#include <QColor>
#include <QPointer>
#include <QQuickItem>
#include <QSGGeometry>
#include <QTimer>

#include <array>
#include <atomic>
#include <deque>
#include <vector>

#include "audioengine.h"

class QQuickWindow;
class QSGNode;

// Hardware-accelerated Qt Quick SceneGraph visualizer (zero per-frame QPainter
// rasterization or texture uploads). Supports all 11 studio modes + subtle
// bottom-bar / mini-player ribbon, with Wayland frame-swap backpressure and
// automatic idle sleep when paused or unexposed.
class VisualizerItem : public QQuickItem {
    Q_OBJECT
    Q_PROPERTY(QColor accent READ accent WRITE setAccent NOTIFY accentChanged)
    Q_PROPERTY(QColor background READ background WRITE setBackground NOTIFY backgroundChanged)
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(int mode READ mode WRITE setMode NOTIFY modeChanged)
    Q_PROPERTY(bool reducedMotion READ reducedMotion WRITE setReducedMotion NOTIFY reducedMotionChanged)
    Q_PROPERTY(QString colorPalette READ colorPalette WRITE setColorPalette NOTIFY styleChanged)
    Q_PROPERTY(QColor customColor READ customColor WRITE setCustomColor NOTIFY styleChanged)
    Q_PROPERTY(qreal sensitivity READ sensitivity WRITE setSensitivity NOTIFY styleChanged)
    Q_PROPERTY(QString barStyle READ barStyle WRITE setBarStyle NOTIFY styleChanged)
    Q_PROPERTY(bool peakCaps READ peakCaps WRITE setPeakCaps NOTIFY styleChanged)
    Q_PROPERTY(bool showGrid READ showGrid WRITE setShowGrid NOTIFY styleChanged)
    Q_PROPERTY(bool bloomSpin READ bloomSpin WRITE setBloomSpin NOTIFY styleChanged)
    Q_PROPERTY(QString trackTitle READ trackTitle WRITE setTrackTitle NOTIFY trackInfoChanged)
    Q_PROPERTY(QString trackArtist READ trackArtist WRITE setTrackArtist NOTIFY trackInfoChanged)
    Q_PROPERTY(bool hideCenterBanner READ hideCenterBanner WRITE setHideCenterBanner NOTIFY styleChanged)
    Q_PROPERTY(bool miniMode READ miniMode WRITE setMiniMode NOTIFY styleChanged)
    Q_PROPERTY(QColor primaryColor READ primaryColor NOTIFY primaryColorChanged)
    Q_PROPERTY(bool receivingAudio READ receivingAudio NOTIFY telemetryChanged)
    Q_PROPERTY(int frameCount READ frameCount NOTIFY telemetryChanged)
    Q_PROPERTY(qreal bassLevel READ bassLevel NOTIFY shaderUniformsChanged)
    Q_PROPERTY(qreal midLevel READ midLevel NOTIFY shaderUniformsChanged)
    Q_PROPERTY(qreal trebleLevel READ trebleLevel NOTIFY shaderUniformsChanged)
    Q_PROPERTY(qreal rmsLevel READ rmsLevel NOTIFY shaderUniformsChanged)
    Q_PROPERTY(qreal shaderTime READ shaderTime NOTIFY shaderUniformsChanged)
    Q_PROPERTY(QObject *engine READ engine WRITE setEngine NOTIFY engineChanged)

public:
    explicit VisualizerItem(QQuickItem *parent = nullptr);
    ~VisualizerItem() override;

    QColor accent() const { return m_accent; }
    void setAccent(const QColor &color);

    QColor background() const { return m_background; }
    void setBackground(const QColor &color);

    bool active() const { return m_active; }
    void setActive(bool active);

    int mode() const { return m_mode; }
    void setMode(int mode);

    bool reducedMotion() const { return m_reducedMotion; }
    void setReducedMotion(bool reduced);

    QString colorPalette() const { return m_palette; }
    void setColorPalette(const QString &palette);

    QColor customColor() const { return m_customColor; }
    void setCustomColor(const QColor &color);

    qreal sensitivity() const { return m_sensitivity; }
    void setSensitivity(qreal sensitivity);

    QString barStyle() const { return m_barStyle; }
    void setBarStyle(const QString &style);

    bool peakCaps() const { return m_peakCaps; }
    void setPeakCaps(bool enabled);

    bool showGrid() const { return m_showGrid; }
    void setShowGrid(bool enabled);

    bool bloomSpin() const { return m_bloomSpin; }
    void setBloomSpin(bool enabled);

    QString trackTitle() const { return m_trackTitle; }
    void setTrackTitle(const QString &title);

    QString trackArtist() const { return m_trackArtist; }
    void setTrackArtist(const QString &artist);

    bool hideCenterBanner() const { return m_hideCenterBanner; }
    void setHideCenterBanner(bool hide);

    bool miniMode() const { return m_miniMode; }
    void setMiniMode(bool mini);

    QColor primaryColor() const;

    bool receivingAudio() const { return m_receivingAudio; }
    int frameCount() const { return m_frameCount; }
    qreal bassLevel() const { return qMin<qreal>(1.5, static_cast<qreal>(m_frame.bass) * m_sensitivity); }
    qreal midLevel() const { return qMin<qreal>(1.5, static_cast<qreal>(m_frame.mid) * m_sensitivity); }
    qreal trebleLevel() const { return qMin<qreal>(1.5, static_cast<qreal>(m_frame.treble) * m_sensitivity); }
    qreal rmsLevel() const { return qMin<qreal>(1.5, static_cast<qreal>(m_frame.rms) * m_sensitivity); }
    qreal shaderTime() const { return m_shaderTime; }

    QObject *engine() const { return m_engine.data(); }
    void setEngine(QObject *engine);

signals:
    void accentChanged();
    void backgroundChanged();
    void activeChanged();
    void modeChanged();
    void reducedMotionChanged();
    void styleChanged();
    void trackInfoChanged();
    void primaryColorChanged();
    void telemetryChanged();
    void shaderUniformsChanged();
    void engineChanged();

protected:
    void itemChange(ItemChange change, const ItemChangeData &value) override;
    QSGNode *updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *data) override;

private:
    struct PaletteCache {
        QColor c0;
        QColor c1;
        QColor c2;
        bool rainbow = false;
    };

    void updateTimerInterval();
    void syncActiveState();
    void attachWindow(QQuickWindow *win);
    void rebuildPaletteCache();
    void requestRedraw();
    void tick();
    bool hasIdleAnimation() const;
    void computeTenBands(std::array<qreal, 10> &outBands) const;
    QColor samplePalette(qreal t, qreal energy = 0.0) const;

    // GPU geometry builders (100% batched QSGGeometry::ColoredPoint2D triangles)
    void buildMiniRibbonGeometry(const QRectF &rect);
    void buildSpectrumBarsGeometry(const QRectF &rect, bool withScope); // 0: Hybrid, 1: Spectrum
    void buildOscilloscopeGeometry(const QRectF &rect, bool fullHeight); // 2: Scope
    void buildRadialBloomGeometry(const QRectF &rect);                   // 3: Bloom
    void buildCliampBricksGeometry(const QRectF &rect);                  // 6: Bricks
    void buildCliampNovaGeometry(const QRectF &rect);                    // 7: Nova (GPU Braille dots)
    void buildCliampTubeAmpGeometry(const QRectF &rect);                 // 8: TubeAmp
    void buildCliampNightriderGeometry(const QRectF &rect);              // 9: Nightrider
    void buildCliampLedBurstGeometry(const QRectF &rect);                // 10: LED Burst

    static constexpr size_t kHistoryFrames = 14;

    QPointer<AudioEngine> m_engine;
    QPointer<QQuickWindow> m_connectedWindow;
    QMetaObject::Connection m_frameSwappedConn;
    QMetaObject::Connection m_visibilityConn;
    QMetaObject::Connection m_engineStatusConn;

    QColor m_accent = QColor("#FFD60A");
    QColor m_background = QColor("#101010");
    bool m_active = false;
    int m_mode = 0;
    bool m_reducedMotion = false;
    QString m_palette = QStringLiteral("auto");
    QColor m_customColor = QColor("#00f5d4");
    qreal m_sensitivity = 1.0;
    QString m_barStyle = QStringLiteral("bars");
    bool m_peakCaps = true;
    bool m_showGrid = true;
    bool m_bloomSpin = true;
    QString m_trackTitle;
    QString m_trackArtist;
    bool m_hideCenterBanner = false;
    bool m_miniMode = false;
    bool m_analysisAcquired = false;
    bool m_receivingAudio = false;
    int m_frameCount = 0;
    int m_idleSettledFrames = 0;
    qreal m_shaderTime = 0.0;
    qreal m_bloomAngle = 0.0;

    PaletteCache m_paletteCache;

    // Frame-swap backpressure: avoids queuing CPU ticks when Wayland/Hyprland
    // stops presenting an occluded or inactive-workspace window.
    std::atomic<bool> m_framePending{false};

    // Nova (nova.lua) per-band phosphor & transient kick flare state
    std::array<qreal, 10> m_novaSmoothed{};
    std::array<qreal, 10> m_novaEffective{};
    std::array<qreal, 10> m_novaBloom{};
    std::array<qreal, 10> m_novaBleed{};
    std::array<qreal, 2> m_novaHeat{};
    std::array<qreal, 2> m_novaBassBase{};

    // TubeAmp (tubeamp.lua) & LED Burst (led-burst.lua) 10-band smooth/peak state
    std::array<qreal, 10> m_tenSmoothed{};
    std::array<qreal, 10> m_tenPeaks{};
    std::array<int, 10> m_tenPeakAge{};

    // Nightrider (nightrider.lua) idle sweep state
    int m_silentFrames = 0;
    qreal m_nightriderPhase = 0.0;

    QTimer m_timer;
    AudioAnalysisFrame m_frame;
    std::deque<std::array<float, AudioAnalysisFrame::kWaveformPoints>> m_history;

    // Reusable scratch vertex buffer (zero per-frame heap allocations)
    std::vector<QSGGeometry::ColoredPoint2D> m_verts;
};

#pragma once

#include <QColor>
#include <QPointer>
#include <QQuickPaintedItem>
#include <QTimer>

#include <deque>

#include "audioengine.h"

class VisualizerItem : public QQuickPaintedItem {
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

    void paint(QPainter *painter) override;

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

private:
    void syncActiveState();
    void tick();
    QColor samplePalette(qreal t, qreal energy = 0.0) const;
    void paintSpectrumBars(QPainter *p, const QRectF &rect, bool withScope);
    void paintOscilloscope(QPainter *p, const QRectF &rect, bool fullHeight);
    void paintRadialBloom(QPainter *p, const QRectF &rect);
    void paintTteMatrix(QPainter *p, const QRectF &rect);
    void paintTteBeams(QPainter *p, const QRectF &rect);
    void paintTteWaves(QPainter *p, const QRectF &rect);

    struct MatrixDrop {
        qreal y = 0.0;
        qreal speed = 1.0;
        int length = 10;
        quint32 seed = 1;
    };
    struct BeamPulse {
        bool horizontal = true;
        qreal pos = 0.0;      // 0..1 across axis
        qreal progress = 0.0; // 0..1 travel across screen
        qreal speed = 1.0;
        qreal intensity = 1.0;
        qreal hueT = 0.5;
    };

    static constexpr size_t kHistoryFrames = 14;

    QPointer<AudioEngine> m_engine;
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
    bool m_receivingAudio = false;
    int m_frameCount = 0;
    qreal m_shaderTime = 0.0;
    qreal m_bloomAngle = 0.0;
    qreal m_prevBass = 0.0;
    qreal m_prevTreble = 0.0;
    QVector<MatrixDrop> m_matrixDrops;
    QVector<BeamPulse> m_beams;
    QTimer m_timer;
    AudioAnalysisFrame m_frame;
    std::deque<std::array<float, AudioAnalysisFrame::kWaveformPoints>> m_history;
};

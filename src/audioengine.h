#pragma once

#include <QMutex>
#include <QObject>
#include <QString>
#include <QTimer>

#include <array>
#include <atomic>

struct _GstElement;
struct _GstPad;

struct AudioAnalysisFrame {
    static constexpr int kSpectrumBands = 64;
    static constexpr int kWaveformPoints = 128;

    std::array<float, kSpectrumBands> spectrum{};
    std::array<float, kSpectrumBands> peaks{};
    std::array<float, kWaveformPoints> waveform{};
    float rms = 0.0f;
    float peak = 0.0f;
    float leftRms = 0.0f;
    float rightRms = 0.0f;
    float bass = 0.0f;
    float mid = 0.0f;
    float treble = 0.0f;
    bool active = false;
};

class AudioEngine : public QObject {
    Q_OBJECT

public:
    enum class Status {
        Stopped,
        Playing,
        Paused,
        Buffering,
    };
    Q_ENUM(Status)

    explicit AudioEngine(bool useFakeSink = false, QObject *parent = nullptr);
    ~AudioEngine() override;

    Status status() const { return m_status; }
    QString statusString() const;
    double positionSeconds() const { return m_positionSeconds; }
    double durationSeconds() const { return m_durationSeconds; }
    double volume() const { return m_volume; }
    bool muted() const { return m_muted; }
    bool analysisEnabled() const { return m_analysisEnabled.load(std::memory_order_relaxed); }

    bool playFile(const QString &filePath, int fallbackDurationSeconds, QString *error = nullptr);
    bool pause(QString *error = nullptr);
    bool resume(QString *error = nullptr);
    void stop();
    bool seek(double positionSeconds, QString *error = nullptr);
    void setVolume(double volume);
    void setMuted(bool muted);
    void setAnalysisEnabled(bool enabled);

    // Computes a fresh smoothed spectrum + zero-crossing-stabilized PCM
    // waveform from the lock-free audio tap. Safe to call at 60 FPS on GUI thread.
    AudioAnalysisFrame sampleAnalysis();

    // Pure FFT helper exposed for deterministic unit tests.
    static void computeLogSpectrum(const float *pcm, int count, int sampleRate,
                                   std::array<float, AudioAnalysisFrame::kSpectrumBands> &outBands);

    // Called from GStreamer pad probe / bus sync handler (internal).
    void ingestPcm(const void *data, size_t size, int formatCode, int channels, int sampleRate);
    void onBusEos();
    void onBusError(const QString &message);
    void onBusBuffering(int percent);
    void onBusDurationChanged();

Q_SIGNALS:
    void statusChanged();
    void positionChanged();
    void durationChanged();
    void endOfStream();
    void playbackError(const QString &message);

private:
    bool ensurePipeline(QString *error);
    void refreshTiming();
    void resetAnalysisBuffers();

    static constexpr int kFftSize = 1024;

    bool m_useFakeSink = false;
    _GstElement *m_playbin = nullptr;
    Status m_status = Status::Stopped;
    double m_positionSeconds = 0.0;
    double m_durationSeconds = 0.0;
    double m_volume = 1.0;
    bool m_muted = false;
    QTimer m_positionTimer;

    std::atomic<bool> m_analysisEnabled{false};
    QMutex m_pcmMutex;
    std::array<float, kFftSize> m_pcmRing{};
    int m_pcmWritePos = 0;
    int m_sampleRate = 44100;
    float m_latestLeftRms = 0.0f;
    float m_latestRightRms = 0.0f;
    bool m_hasNewAudio = false;
    AudioAnalysisFrame m_smoothed;
};

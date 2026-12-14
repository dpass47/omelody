#include "audioengine.h"

#include <QFileInfo>
#include <QUrl>

#include <algorithm>
#include <cmath>
#include <complex>
#include <cstring>

// Keep GLib/GStreamer headers strictly inside this .cpp file so GLib's
// `#define signals` macro never collides with Qt headers.
#undef signals
#include <gst/audio/audio.h>
#include <gst/gst.h>

namespace {

constexpr double kPi = 3.14159265358979323846;

enum SampleFmt {
    FmtUnsupported = 0,
    FmtF32LE = 1,
    FmtS16LE = 2,
    FmtS32LE = 3,
    FmtF64LE = 4,
};

struct ProbeContext {
    AudioEngine *engine = nullptr;
    std::atomic<int> format{FmtUnsupported};
    std::atomic<int> channels{2};
    std::atomic<int> sampleRate{44100};
};

GstPadProbeReturn onAudioTap(GstPad *, GstPadProbeInfo *info, gpointer userData) {
    auto *ctx = static_cast<ProbeContext *>(userData);
    const GstPadProbeType type = GST_PAD_PROBE_INFO_TYPE(info);

    if (type & GST_PAD_PROBE_TYPE_EVENT_DOWNSTREAM) {
        GstEvent *event = GST_PAD_PROBE_INFO_EVENT(info);
        if (event && GST_EVENT_TYPE(event) == GST_EVENT_CAPS) {
            GstCaps *caps = nullptr;
            gst_event_parse_caps(event, &caps);
            if (caps) {
                GstAudioInfo audioInfo;
                if (gst_audio_info_from_caps(&audioInfo, caps)) {
                    int code = FmtUnsupported;
                    switch (GST_AUDIO_INFO_FORMAT(&audioInfo)) {
                    case GST_AUDIO_FORMAT_F32LE:
                        code = FmtF32LE;
                        break;
                    case GST_AUDIO_FORMAT_S16LE:
                        code = FmtS16LE;
                        break;
                    case GST_AUDIO_FORMAT_S32LE:
                        code = FmtS32LE;
                        break;
                    case GST_AUDIO_FORMAT_F64LE:
                        code = FmtF64LE;
                        break;
                    default:
                        code = FmtUnsupported;
                        break;
                    }
                    ctx->format.store(code, std::memory_order_relaxed);
                    ctx->channels.store(qMax(1, GST_AUDIO_INFO_CHANNELS(&audioInfo)), std::memory_order_relaxed);
                    ctx->sampleRate.store(qMax(8000, GST_AUDIO_INFO_RATE(&audioInfo)), std::memory_order_relaxed);
                }
            }
        }
        return GST_PAD_PROBE_OK;
    }

    if (!(type & GST_PAD_PROBE_TYPE_BUFFER) || !ctx->engine->analysisEnabled())
        return GST_PAD_PROBE_OK;

    const int fmt = ctx->format.load(std::memory_order_relaxed);
    if (fmt == FmtUnsupported)
        return GST_PAD_PROBE_OK;

    GstBuffer *buffer = GST_PAD_PROBE_INFO_BUFFER(info);
    if (!buffer)
        return GST_PAD_PROBE_OK;

    GstMapInfo map;
    if (gst_buffer_map(buffer, &map, GST_MAP_READ)) {
        ctx->engine->ingestPcm(map.data, map.size, fmt, ctx->channels.load(std::memory_order_relaxed),
                               ctx->sampleRate.load(std::memory_order_relaxed));
        gst_buffer_unmap(buffer, &map);
    }
    return GST_PAD_PROBE_OK;
}

GstBusSyncReply onBusSyncMessage(GstBus *, GstMessage *message, gpointer userData) {
    auto *engine = static_cast<AudioEngine *>(userData);
    switch (GST_MESSAGE_TYPE(message)) {
    case GST_MESSAGE_EOS:
        QMetaObject::invokeMethod(engine, &AudioEngine::onBusEos, Qt::QueuedConnection);
        break;
    case GST_MESSAGE_ERROR: {
        GError *err = nullptr;
        gst_message_parse_error(message, &err, nullptr);
        const QString text = err && err->message ? QString::fromUtf8(err->message) : QStringLiteral("Playback error");
        if (err)
            g_error_free(err);
        QMetaObject::invokeMethod(
            engine, [engine, text] { engine->onBusError(text); }, Qt::QueuedConnection);
        break;
    }
    case GST_MESSAGE_BUFFERING: {
        gint percent = 100;
        gst_message_parse_buffering(message, &percent);
        QMetaObject::invokeMethod(
            engine, [engine, percent] { engine->onBusBuffering(percent); }, Qt::QueuedConnection);
        break;
    }
    case GST_MESSAGE_DURATION_CHANGED:
        QMetaObject::invokeMethod(engine, &AudioEngine::onBusDurationChanged, Qt::QueuedConnection);
        break;
    default:
        break;
    }
    gst_message_unref(message);
    return GST_BUS_DROP;
}

// In-place radix-2 Cooley-Tukey FFT on a power-of-two array.
void fftInPlace(std::vector<std::complex<float>> &data) {
    const size_t n = data.size();
    for (size_t i = 1, j = 0; i < n; ++i) {
        size_t bit = n >> 1;
        for (; j & bit; bit >>= 1)
            j ^= bit;
        j ^= bit;
        if (i < j)
            std::swap(data[i], data[j]);
    }
    for (size_t len = 2; len <= n; len <<= 1) {
        const float angle = static_cast<float>(-2.0 * kPi / static_cast<double>(len));
        const std::complex<float> wlen(std::cos(angle), std::sin(angle));
        for (size_t i = 0; i < n; i += len) {
            std::complex<float> w(1.0f, 0.0f);
            for (size_t j = 0; j < len / 2; ++j) {
                const auto u = data[i + j];
                const auto v = data[i + j + len / 2] * w;
                data[i + j] = u + v;
                data[i + j + len / 2] = u - v;
                w *= wlen;
            }
        }
    }
}

void destroyProbeContext(gpointer data) {
    delete static_cast<ProbeContext *>(data);
}

} // namespace

AudioEngine::AudioEngine(bool useFakeSink, QObject *parent) : QObject(parent), m_useFakeSink(useFakeSink) {
    m_positionTimer.setInterval(250);
    connect(&m_positionTimer, &QTimer::timeout, this, &AudioEngine::refreshTiming);
}

AudioEngine::~AudioEngine() {
    m_positionTimer.stop();
    m_analysisEnabled.store(false, std::memory_order_relaxed);
    if (m_playbin) {
        if (GstBus *bus = gst_element_get_bus(m_playbin)) {
            gst_bus_set_sync_handler(bus, nullptr, nullptr, nullptr);
            gst_object_unref(bus);
        }
        gst_element_set_state(m_playbin, GST_STATE_NULL);
        gst_object_unref(m_playbin);
        m_playbin = nullptr;
    }
}

QString AudioEngine::statusString() const {
    switch (m_status) {
    case Status::Playing:
        return QStringLiteral("playing");
    case Status::Paused:
        return QStringLiteral("paused");
    case Status::Buffering:
        return QStringLiteral("buffering");
    case Status::Stopped:
    default:
        return QStringLiteral("stopped");
    }
}

bool AudioEngine::ensurePipeline(QString *error) {
    if (m_playbin)
        return true;

    static std::atomic<bool> gstReady{false};
    if (!gstReady.exchange(true))
        gst_init(nullptr, nullptr);

    m_playbin = gst_element_factory_make("playbin", "omelody-playbin");
    if (!m_playbin) {
        if (error)
            *error = QStringLiteral("GStreamer playbin is not available. Install gst-plugins-base.");
        return false;
    }

    // Audio-only playback flags (GST_PLAY_FLAG_AUDIO | GST_PLAY_FLAG_SOFT_VOLUME = 0x12).
    g_object_set(m_playbin, "flags", 0x00000012, nullptr);

    if (m_useFakeSink) {
        if (GstElement *sink = gst_element_factory_make("fakesink", "omelody-fakesink")) {
            g_object_set(sink, "sync", TRUE, nullptr);
            g_object_set(m_playbin, "audio-sink", sink, nullptr);
        }
    }

    // Pass-through identity element as audio-filter: never resamples or alters
    // bit-depth, and returns immediately when the visualizer is hidden.
    if (GstElement *tap = gst_element_factory_make("identity", "omelody-tap")) {
        g_object_set(tap, "signal-handoffs", FALSE, nullptr);
        if (GstPad *srcPad = gst_element_get_static_pad(tap, "src")) {
            auto *ctx = new ProbeContext;
            ctx->engine = this;
            gst_pad_add_probe(
                srcPad,
                static_cast<GstPadProbeType>(GST_PAD_PROBE_TYPE_BUFFER | GST_PAD_PROBE_TYPE_EVENT_DOWNSTREAM),
                onAudioTap, ctx, destroyProbeContext);
            gst_object_unref(srcPad);
        }
        g_object_set(m_playbin, "audio-filter", tap, nullptr);
    }

    if (GstBus *bus = gst_element_get_bus(m_playbin)) {
        gst_bus_set_sync_handler(bus, onBusSyncMessage, this, nullptr);
        gst_object_unref(bus);
    }

    g_object_set(m_playbin, "volume", m_volume, "mute", m_muted ? TRUE : FALSE, nullptr);
    return true;
}

bool AudioEngine::playFile(const QString &filePath, int fallbackDurationSeconds, QString *error) {
    if (!QFileInfo::exists(filePath) || !QFileInfo(filePath).isFile()) {
        if (error)
            *error = QStringLiteral("File is unavailable: %1").arg(filePath);
        return false;
    }
    if (!ensurePipeline(error))
        return false;

    const QByteArray uri = QUrl::fromLocalFile(filePath).toEncoded();
    gst_element_set_state(m_playbin, GST_STATE_READY);
    g_object_set(m_playbin, "uri", uri.constData(), nullptr);
    const GstStateChangeReturn ret = gst_element_set_state(m_playbin, GST_STATE_PLAYING);
    if (ret == GST_STATE_CHANGE_FAILURE) {
        if (error)
            *error = QStringLiteral("GStreamer could not start playback.");
        return false;
    }

    resetAnalysisBuffers();
    m_status = Status::Playing;
    m_positionSeconds = 0.0;
    m_durationSeconds = fallbackDurationSeconds > 0 ? static_cast<double>(fallbackDurationSeconds) : 0.0;
    m_positionTimer.start();

    Q_EMIT statusChanged();
    Q_EMIT positionChanged();
    Q_EMIT durationChanged();
    return true;
}

bool AudioEngine::pause(QString *error) {
    if (!m_playbin || m_status == Status::Stopped)
        return true;
    if (gst_element_set_state(m_playbin, GST_STATE_PAUSED) == GST_STATE_CHANGE_FAILURE) {
        if (error)
            *error = QStringLiteral("Could not pause playback.");
        return false;
    }
    m_positionTimer.stop();
    m_status = Status::Paused;
    Q_EMIT statusChanged();
    return true;
}

bool AudioEngine::resume(QString *error) {
    if (!m_playbin)
        return false;
    if (gst_element_set_state(m_playbin, GST_STATE_PLAYING) == GST_STATE_CHANGE_FAILURE) {
        if (error)
            *error = QStringLiteral("Could not resume playback.");
        return false;
    }
    m_status = Status::Playing;
    m_positionTimer.start();
    Q_EMIT statusChanged();
    return true;
}

void AudioEngine::stop() {
    m_positionTimer.stop();
    if (m_playbin)
        gst_element_set_state(m_playbin, GST_STATE_NULL);
    resetAnalysisBuffers();
    m_status = Status::Stopped;
    m_positionSeconds = 0.0;
    Q_EMIT statusChanged();
    Q_EMIT positionChanged();
}

bool AudioEngine::seek(double positionSeconds, QString *error) {
    if (!m_playbin || m_status == Status::Stopped)
        return false;
    const double clamped = m_durationSeconds > 0.0 ? qBound(0.0, positionSeconds, m_durationSeconds)
                                                   : qMax(0.0, positionSeconds);
    const gint64 ns = static_cast<gint64>(clamped * 1e9);
    if (!gst_element_seek_simple(m_playbin, GST_FORMAT_TIME,
                                 static_cast<GstSeekFlags>(GST_SEEK_FLAG_FLUSH | GST_SEEK_FLAG_KEY_UNIT), ns)) {
        if (error)
            *error = QStringLiteral("GStreamer could not seek in this track.");
        return false;
    }
    resetAnalysisBuffers();
    m_positionSeconds = clamped;
    Q_EMIT positionChanged();
    return true;
}

void AudioEngine::setVolume(double volume) {
    m_volume = qBound(0.0, volume, 1.0);
    if (m_playbin)
        g_object_set(m_playbin, "volume", m_volume, nullptr);
}

void AudioEngine::setMuted(bool muted) {
    m_muted = muted;
    if (m_playbin)
        g_object_set(m_playbin, "mute", m_muted ? TRUE : FALSE, nullptr);
}

void AudioEngine::setAnalysisEnabled(bool enabled) {
    m_analysisEnabled.store(enabled, std::memory_order_relaxed);
    if (!enabled)
        resetAnalysisBuffers();
}

void AudioEngine::refreshTiming() {
    if (!m_playbin || m_status != Status::Playing)
        return;

    gint64 pos = 0;
    if (gst_element_query_position(m_playbin, GST_FORMAT_TIME, &pos) && pos >= 0) {
        const double seconds = static_cast<double>(pos) / 1e9;
        if (std::abs(seconds - m_positionSeconds) >= 0.05) {
            m_positionSeconds = seconds;
            Q_EMIT positionChanged();
        }
    }

    gint64 dur = 0;
    if (gst_element_query_duration(m_playbin, GST_FORMAT_TIME, &dur) && dur > 0) {
        const double seconds = static_cast<double>(dur) / 1e9;
        if (std::abs(seconds - m_durationSeconds) >= 0.2) {
            m_durationSeconds = seconds;
            Q_EMIT durationChanged();
        }
    }
}

void AudioEngine::onBusEos() {
    m_positionTimer.stop();
    Q_EMIT endOfStream();
}

void AudioEngine::onBusError(const QString &message) {
    m_positionTimer.stop();
    Q_EMIT playbackError(message);
}

void AudioEngine::onBusBuffering(int percent) {
    const Status next = percent < 100 ? Status::Buffering : Status::Playing;
    if (next != m_status) {
        m_status = next;
        if (m_status == Status::Playing)
            m_positionTimer.start();
        else
            m_positionTimer.stop();
        Q_EMIT statusChanged();
    }
}

void AudioEngine::onBusDurationChanged() {
    refreshTiming();
}

void AudioEngine::resetAnalysisBuffers() {
    QMutexLocker lock(&m_pcmMutex);
    m_pcmRing.fill(0.0f);
    m_pcmWritePos = 0;
    m_latestLeftRms = 0.0f;
    m_latestRightRms = 0.0f;
    m_hasNewAudio = false;
    m_smoothed = AudioAnalysisFrame{};
}

void AudioEngine::ingestPcm(const void *data, size_t size, int formatCode, int channels, int sampleRate) {
    // Never block the GStreamer audio streaming thread!
    if (!m_pcmMutex.tryLock())
        return;

    const int ch = qMax(1, channels);
    m_sampleRate = qMax(8000, sampleRate);

    auto sampleAt = [&](size_t idx) -> float {
        switch (formatCode) {
        case FmtF32LE: {
            float v = 0.0f;
            std::memcpy(&v, static_cast<const char *>(data) + idx * sizeof(float), sizeof(float));
            return std::isfinite(v) ? qBound(-1.0f, v, 1.0f) : 0.0f;
        }
        case FmtS16LE: {
            int16_t v = 0;
            std::memcpy(&v, static_cast<const char *>(data) + idx * sizeof(int16_t), sizeof(int16_t));
            return static_cast<float>(v) / 32768.0f;
        }
        case FmtS32LE: {
            int32_t v = 0;
            std::memcpy(&v, static_cast<const char *>(data) + idx * sizeof(int32_t), sizeof(int32_t));
            return static_cast<float>(v) / 2147483648.0f;
        }
        case FmtF64LE: {
            double v = 0.0;
            std::memcpy(&v, static_cast<const char *>(data) + idx * sizeof(double), sizeof(double));
            return std::isfinite(v) ? qBound(-1.0f, static_cast<float>(v), 1.0f) : 0.0f;
        }
        default:
            return 0.0f;
        }
    };

    size_t bytesPerSample = 0;
    switch (formatCode) {
    case FmtF32LE:
    case FmtS32LE:
        bytesPerSample = 4;
        break;
    case FmtS16LE:
        bytesPerSample = 2;
        break;
    case FmtF64LE:
        bytesPerSample = 8;
        break;
    default:
        m_pcmMutex.unlock();
        return;
    }

    const size_t totalFrames = size / (bytesPerSample * static_cast<size_t>(ch));
    if (totalFrames == 0) {
        m_pcmMutex.unlock();
        return;
    }

    // Keep only the tail up to kFftSize frames from very large buffers.
    const size_t startFrame = totalFrames > static_cast<size_t>(kFftSize)
                                  ? (totalFrames - static_cast<size_t>(kFftSize))
                                  : 0;

    double sumL = 0.0;
    double sumR = 0.0;
    size_t counted = 0;
    for (size_t f = startFrame; f < totalFrames; ++f) {
        const float left = sampleAt(f * static_cast<size_t>(ch));
        const float right = ch >= 2 ? sampleAt(f * static_cast<size_t>(ch) + 1) : left;
        const float mono = 0.5f * (left + right);
        m_pcmRing[m_pcmWritePos] = mono;
        m_pcmWritePos = (m_pcmWritePos + 1) & (kFftSize - 1);
        sumL += static_cast<double>(left) * left;
        sumR += static_cast<double>(right) * right;
        ++counted;
    }

    if (counted > 0) {
        m_latestLeftRms = static_cast<float>(std::sqrt(sumL / static_cast<double>(counted)));
        m_latestRightRms = static_cast<float>(std::sqrt(sumR / static_cast<double>(counted)));
        m_hasNewAudio = true;
    }
    m_pcmMutex.unlock();
}

void AudioEngine::computeLogSpectrum(const float *pcm, int count, int sampleRate,
                                     std::array<float, AudioAnalysisFrame::kSpectrumBands> &outBands) {
    outBands.fill(0.0f);
    if (!pcm || count < 64)
        return;

    const int n = kFftSize;
    std::vector<std::complex<float>> fft(static_cast<size_t>(n), {0.0f, 0.0f});
    const int useCount = qMin(count, n);
    for (int i = 0; i < useCount; ++i) {
        const float hann = 0.5f * (1.0f - std::cos(static_cast<float>(2.0 * kPi * i / (useCount - 1))));
        fft[static_cast<size_t>(i)] = {pcm[i] * hann, 0.0f};
    }

    fftInPlace(fft);

    const int nyquistBin = n / 2;
    const double sr = static_cast<double>(qMax(8000, sampleRate));
    const double minFreq = 32.0;
    const double maxFreq = qMin(16500.0, sr * 0.48);
    const double ratio = maxFreq / minFreq;

    for (int band = 0; band < AudioAnalysisFrame::kSpectrumBands; ++band) {
        const double f0 = minFreq * std::pow(ratio, static_cast<double>(band) / AudioAnalysisFrame::kSpectrumBands);
        const double f1 =
            minFreq * std::pow(ratio, static_cast<double>(band + 1) / AudioAnalysisFrame::kSpectrumBands);

        int b0 = qBound(1, static_cast<int>(std::floor(f0 * n / sr)), nyquistBin - 1);
        int b1 = qBound(b0 + 1, static_cast<int>(std::ceil(f1 * n / sr)), nyquistBin);

        float mag = 0.0f;
        for (int b = b0; b < b1; ++b) {
            const float m = std::abs(fft[static_cast<size_t>(b)]) / (static_cast<float>(n) * 0.25f);
            mag = qMax(mag, m);
        }

        // Convert amplitude to dB on a musical [-66 dB, 0 dB] curve with slight high-frequency tilt.
        const float db = 20.0f * std::log10(qMax(mag, 1e-6f));
        const float tilt = static_cast<float>(band) / AudioAnalysisFrame::kSpectrumBands * 6.0f;
        outBands[static_cast<size_t>(band)] = qBound(0.0f, (db + 66.0f + tilt) / 66.0f, 1.0f);
    }
}

AudioAnalysisFrame AudioEngine::sampleAnalysis() {
    if (m_status != Status::Playing || !m_analysisEnabled.load(std::memory_order_relaxed)) {
        // Decay smoothly toward silence when paused or stopped.
        for (int i = 0; i < AudioAnalysisFrame::kSpectrumBands; ++i) {
            m_smoothed.spectrum[static_cast<size_t>(i)] *= 0.80f;
            m_smoothed.peaks[static_cast<size_t>(i)] =
                qMax(0.0f, m_smoothed.peaks[static_cast<size_t>(i)] - 0.015f);
        }
        for (float &s : m_smoothed.waveform)
            s *= 0.78f;
        m_smoothed.rms *= 0.80f;
        m_smoothed.peak *= 0.80f;
        m_smoothed.leftRms *= 0.80f;
        m_smoothed.rightRms *= 0.80f;
        m_smoothed.bass *= 0.80f;
        m_smoothed.mid *= 0.80f;
        m_smoothed.treble *= 0.80f;
        m_smoothed.active = false;
        return m_smoothed;
    }

    std::array<float, kFftSize> linear{};
    int sampleRate = 44100;
    float leftRms = 0.0f;
    float rightRms = 0.0f;
    bool hasAudio = false;
    {
        QMutexLocker lock(&m_pcmMutex);
        const int tail = kFftSize - m_pcmWritePos;
        std::memcpy(linear.data(), m_pcmRing.data() + m_pcmWritePos, static_cast<size_t>(tail) * sizeof(float));
        std::memcpy(linear.data() + tail, m_pcmRing.data(), static_cast<size_t>(m_pcmWritePos) * sizeof(float));
        sampleRate = m_sampleRate;
        leftRms = m_latestLeftRms;
        rightRms = m_latestRightRms;
        hasAudio = m_hasNewAudio;
    }

    if (!hasAudio) {
        m_smoothed.active = false;
        return m_smoothed;
    }

    std::array<float, AudioAnalysisFrame::kSpectrumBands> rawBands{};
    computeLogSpectrum(linear.data(), kFftSize, sampleRate, rawBands);

    constexpr float kAttack = 0.58f;
    constexpr float kRelease = 0.18f;
    constexpr float kPeakFall = 0.012f;

    float peakVal = 0.0f;
    float bass = 0.0f, mid = 0.0f, treble = 0.0f;
    for (int i = 0; i < AudioAnalysisFrame::kSpectrumBands; ++i) {
        const size_t idx = static_cast<size_t>(i);
        const float old = m_smoothed.spectrum[idx];
        const float next = rawBands[idx];
        const float smoothed = old + (next - old) * (next > old ? kAttack : kRelease);
        m_smoothed.spectrum[idx] = smoothed;
        m_smoothed.peaks[idx] = qMax(smoothed, qMax(0.0f, m_smoothed.peaks[idx] - kPeakFall));
        peakVal = qMax(peakVal, smoothed);
        if (i < 16)
            bass += smoothed;
        else if (i < 44)
            mid += smoothed;
        else
            treble += smoothed;
    }

    // Real PCM oscilloscope: locate a rising zero-crossing in the first half
    // so the displayed waveform locks cleanly instead of jittering.
    constexpr int kWaveSpan = 512;
    int trigger = 0;
    for (int i = 1; i < kFftSize - kWaveSpan; ++i) {
        if (linear[static_cast<size_t>(i - 1)] <= 0.0f && linear[static_cast<size_t>(i)] > 0.0f) {
            trigger = i;
            break;
        }
    }
    for (int i = 0; i < AudioAnalysisFrame::kWaveformPoints; ++i) {
        const int src = trigger + (i * kWaveSpan) / AudioAnalysisFrame::kWaveformPoints;
        m_smoothed.waveform[static_cast<size_t>(i)] = linear[static_cast<size_t>(src)];
    }

    const float rms = 0.5f * (leftRms + rightRms);
    m_smoothed.rms = m_smoothed.rms + (rms - m_smoothed.rms) * 0.35f;
    m_smoothed.leftRms = m_smoothed.leftRms + (leftRms - m_smoothed.leftRms) * 0.35f;
    m_smoothed.rightRms = m_smoothed.rightRms + (rightRms - m_smoothed.rightRms) * 0.35f;
    m_smoothed.peak = peakVal;
    m_smoothed.bass = bass / 16.0f;
    m_smoothed.mid = mid / 28.0f;
    m_smoothed.treble = treble / 20.0f;
    m_smoothed.active = rms > 0.001f || peakVal > 0.02f;
    return m_smoothed;
}

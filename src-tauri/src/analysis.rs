//! Bounded, best-effort audio analysis for the visualizer.
//!
//! Compact visualizer snapshots derived from GStreamer's native spectrum
//! messages. No raw PCM leaves the media pipeline.

use serde::Serialize;

pub const AUDIO_ANALYSIS_EVENT: &str = "audio-analysis";
const BINS: usize = 64;
const WAVEFORM_SAMPLES: usize = 128;

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct AudioAnalysis {
    /// Logarithmically distributed, normalized FFT magnitudes (0.0–1.0).
    pub spectrum: Vec<f32>,
    /// Recent normalized PCM samples, reduced to a fixed, compact snapshot.
    pub waveform: Vec<f32>,
    pub rms: f32,
    pub peak: f32,
    pub bass: f32,
    pub mid: f32,
    pub treble: f32,
    pub transient: f32,
    pub left_rms: f32,
    pub right_rms: f32,
}

impl AudioAnalysis {
    pub fn silent() -> Self {
        Self {
            spectrum: vec![0.0; BINS],
            waveform: vec![0.0; WAVEFORM_SAMPLES],
            rms: 0.0,
            peak: 0.0,
            bass: 0.0,
            mid: 0.0,
            treble: 0.0,
            transient: 0.0,
            left_rms: 0.0,
            right_rms: 0.0,
        }
    }
}

pub fn smooth(target: &mut AudioAnalysis, raw: AudioAnalysis) {
    const ATTACK: f32 = 0.55;
    const RELEASE: f32 = 0.18;
    let blend = |old: f32, new: f32| old + (new - old) * if new > old { ATTACK } else { RELEASE };
    for (old, new) in target.spectrum.iter_mut().zip(raw.spectrum) {
        *old = blend(*old, new);
    }
    target.waveform = raw.waveform;
    target.rms = blend(target.rms, raw.rms);
    target.peak = blend(target.peak, raw.peak);
    target.bass = blend(target.bass, raw.bass);
    target.mid = blend(target.mid, raw.mid);
    target.treble = blend(target.treble, raw.treble);
    target.transient = raw.transient;
    target.left_rms = blend(target.left_rms, raw.left_rms);
    target.right_rms = blend(target.right_rms, raw.right_rms);
}

/// Convert the `spectrum` GStreamer element's fixed-band decibel output into
/// the compact frontend snapshot. The analyzer itself runs in GStreamer, so no
/// decoded PCM crosses a Rust channel or Tauri event boundary.
pub fn from_spectrum_db(magnitudes: &[f32], previous_rms: f32) -> Option<AudioAnalysis> {
    if magnitudes.len() < BINS || magnitudes[..BINS].iter().any(|value| !value.is_finite()) {
        return None;
    }
    let spectrum: Vec<f32> = magnitudes[..BINS]
        .iter()
        .map(|value| ((value + 72.0) / 72.0).clamp(0.0, 1.0))
        .collect();
    let rms = (spectrum.iter().map(|value| value * value).sum::<f32>() / BINS as f32).sqrt();
    let peak = spectrum.iter().copied().fold(0.0_f32, f32::max);
    let bass = spectrum[0..18].iter().sum::<f32>() / 18.0;
    let mid = spectrum[18..46].iter().sum::<f32>() / 28.0;
    let treble = spectrum[46..BINS].iter().sum::<f32>() / (BINS - 46) as f32;
    // A visual spectral contour: it is deliberately derived from FFT bands,
    // rather than being presented as raw PCM.
    let waveform = (0..WAVEFORM_SAMPLES)
        .map(|index| spectrum[index * BINS / WAVEFORM_SAMPLES] * 2.0 - 1.0)
        .collect();
    Some(AudioAnalysis {
        spectrum,
        waveform,
        rms,
        peak,
        bass,
        mid,
        treble,
        transient: ((rms - previous_rms) * 9.0).clamp(0.0, 1.0),
        left_rms: rms,
        right_rms: rms,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn visualizer_payload_has_strict_fixed_bounds() {
        let silent = AudioAnalysis::silent();
        assert_eq!(silent.spectrum.len(), BINS);
        assert_eq!(silent.waveform.len(), WAVEFORM_SAMPLES);
        assert!(silent.spectrum.iter().all(|value| value.is_finite()));
        assert!(silent.waveform.iter().all(|value| value.is_finite()));
    }

    #[test]
    fn native_spectrum_messages_produce_a_compact_visual_snapshot() {
        let input = (0..BINS)
            .map(|index| -72.0 + index as f32 / BINS as f32 * 72.0)
            .collect::<Vec<_>>();
        let analysis = from_spectrum_db(&input, 0.0).expect("valid spectrum message");
        assert_eq!(analysis.spectrum.len(), BINS);
        assert_eq!(analysis.waveform.len(), WAVEFORM_SAMPLES);
        assert!(analysis.treble > analysis.bass);
        assert!(from_spectrum_db(&input[..BINS - 1], 0.0).is_none());
        assert!(from_spectrum_db(&vec![f32::NAN; BINS], 0.0).is_none());
    }
}

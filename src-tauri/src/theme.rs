use std::{env, fs, path::PathBuf};

use serde::Serialize;

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ThemeAccent {
    pub accent: Option<String>,
    pub foreground: Option<String>,
}

/// Reads Omarchy's documented active-theme state when present. Other desktops
/// simply receive `None` and keep Omelody's built-in accent.
pub fn active_accent() -> ThemeAccent {
    let state_home = env::var_os("XDG_STATE_HOME")
        .map(PathBuf::from)
        .or_else(|| env::var_os("HOME").map(|home| PathBuf::from(home).join(".local/state")));
    let path = state_home.map(|path| path.join("omarchy/current/theme/colors.toml"));
    let accent = path
        .and_then(|path| fs::read_to_string(path).ok())
        .and_then(|contents| {
            contents.lines().find_map(|line| {
                line.trim()
                    .strip_prefix("accent = ")
                    .map(|value| value.trim().trim_matches('"').to_owned())
            })
        })
        .filter(|value| is_safe_hex(value));
    let foreground = accent.as_deref().map(contrast_foreground);
    ThemeAccent { accent, foreground }
}

fn is_safe_hex(value: &str) -> bool {
    value.len() == 7
        && value.starts_with('#')
        && value[1..].bytes().all(|byte| byte.is_ascii_hexdigit())
}

fn contrast_foreground(value: &str) -> String {
    let red = u8::from_str_radix(&value[1..3], 16).unwrap_or_default() as f32 / 255.0;
    let green = u8::from_str_radix(&value[3..5], 16).unwrap_or_default() as f32 / 255.0;
    let blue = u8::from_str_radix(&value[5..7], 16).unwrap_or_default() as f32 / 255.0;
    let linear = |channel: f32| {
        if channel <= 0.04045 {
            channel / 12.92
        } else {
            ((channel + 0.055) / 1.055).powf(2.4)
        }
    };
    let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue);
    if luminance > 0.179 {
        "#171717".into()
    } else {
        "#ffffff".into()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn accepts_only_css_safe_theme_accents() {
        assert!(is_safe_hex("#cf8094"));
        assert!(!is_safe_hex("red"));
        assert!(!is_safe_hex("#12345"));
        assert_eq!(contrast_foreground("#cf8094"), "#171717");
    }
}

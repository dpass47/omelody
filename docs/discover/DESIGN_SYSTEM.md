# Discover design-system and UX audit

This is a code audit, not a visual or accessibility certification. Screenshots,
assistive-technology testing and contrast measurements remain to be performed.

## Current baseline

`Main.qml` resolves theme colors, surface colors, breakpoints and animation
duration; `Theme` watches the Omarchy palette and Hyprland rounding. Reusable
components include `SleekButton`, `SleekIconButton`, `SleekSlider`, `Icon`,
`CoverArt`, `TrackListView`, `TrackContextMenu`, `SmoothWheelScroll`,
`LibraryScrollBar`, `ImportProgressCard`, `PlaylistCollage` and `HomeView`.
Appearance modes, accent customization, artwork glow and reduced motion exist.
The application has a persistent playback bar, keyboard shortcuts, and lazy
loaded views. Much navigation and presentation remains in `Main.qml` (currently
6,688 lines); extraction should be incremental, not a wholesale rewrite.

The sidebar is responsive to window width and can be collapsed to an icon rail
for the current session, but is not currently user-resizable. Current
navigation uses numeric view state and separate detail/search state; design
route history to preserve context without changing playback.

## Design direction

- Album-first hierarchy, quiet surfaces, meaningful controls and progressive
  disclosure; avoid card nesting, decorative clutter and copying other apps.
- Define semantic tokens for background, surfaces, text, accent, focus,
  selection, hover, disabled, warning and error; derive from the existing live
  theme. Add spacing, type, radius, icon and motion scales after an inventory.
- Consolidate repeated cards, headings, search, empty/loading states, dialogs,
  toasts, settings and tables only when their actual use is understood. Keep
  existing reusable controls rather than replacing them wholesale.
- Verify readable contrast across desktop, dark, AMOLED, light and custom
  accents, including artwork-derived colors. Account for actual compositing;
  simple RGB brightness is not an accessibility contrast measurement.
- Provide visible keyboard focus, accessible names and roles, sensible tab
  order, clear disabled/error states, scalable text and reduced-motion behavior.
  Validate using real assistive technology as well as automated checks.
- Exercise minimum and large window sizes, live theme changes, EN/DA strings,
  long labels, empty libraries and populated libraries. Record before/after
  screenshots and interaction findings before declaring the audit complete.

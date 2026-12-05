---
name: "PEeK"
description: "Private desktop cinema design system combining deep-navy theater darkness with crystal-clear Liquid Glass."
colors:
  spotlight-gold: "#E2BD72"
  spotlight-gold-light: "#FFD27D"
  on-spotlight: "#19140B"
  projector-sky: "#7DD3FC"
  accent-blue: "#60A5FA"
  glow-blue: "#4A90E2"
  midnight-canvas: "#0A0F1D"
  canvas-lift: "#16223C"
  search-panel-surface: "#121A2E"
  surface-low: "rgba(255, 255, 255, 0.12)"
  surface: "rgba(255, 255, 255, 0.16)"
  surface-high: "rgba(255, 255, 255, 0.22)"
  outline: "rgba(255, 255, 255, 0.28)"
  text-primary: "#FFFFFF"
  text-secondary: "rgba(255, 255, 255, 0.85)"
  text-tertiary: "rgba(255, 255, 255, 0.65)"
  rating-gold: "#FFB800"
  warning-amber: "#F59E0B"
  success-mint: "#34D399"
  error-rose: "#FB7185"
typography:
  display:
    fontFamily: "Segoe UI Variable Display, Microsoft YaHei UI, sans-serif"
    fontSize: "48px"
    fontWeight: 700
    lineHeight: 1.08
    letterSpacing: "-0.03em"
  headline:
    fontFamily: "Segoe UI Variable Display, Microsoft YaHei UI, sans-serif"
    fontSize: "28px"
    fontWeight: 700
    lineHeight: 1.2
    letterSpacing: "-0.02em"
  title:
    fontFamily: "Segoe UI Variable Text, Microsoft YaHei UI, sans-serif"
    fontSize: "18px"
    fontWeight: 700
    lineHeight: 1.3
    letterSpacing: "-0.015em"
  body:
    fontFamily: "Segoe UI Variable Text, Microsoft YaHei UI, sans-serif"
    fontSize: "16px"
    fontWeight: 400
    lineHeight: 1.58
    letterSpacing: "0em"
  body-compact:
    fontFamily: "Segoe UI Variable Text, Microsoft YaHei UI, sans-serif"
    fontSize: "14px"
    fontWeight: 400
    lineHeight: 1.5
    letterSpacing: "0em"
  label:
    fontFamily: "Cascadia Mono, Consolas, monospace"
    fontSize: "11px"
    fontWeight: 600
    lineHeight: 1.3
    letterSpacing: "0.1em"
rounded:
  micro: "6px"
  badge: "8px"
  button: "10px"
  input: "12px"
  menu: "14px"
  card: "16px"
  mini-player: "18px"
  stage: "24px"
  capsule: "28px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  xl: "24px"
  2xl: "32px"
  3xl: "48px"
  4xl: "64px"
components:
  button-primary:
    backgroundColor: "{colors.spotlight-gold}"
    textColor: "{colors.on-spotlight}"
    rounded: "{rounded.button}"
    padding: "15px 24px"
    height: "48px"
  button-primary-hover:
    backgroundColor: "{colors.spotlight-gold-light}"
    textColor: "{colors.on-spotlight}"
  button-glass-pill:
    backgroundColor: "{colors.surface-low}"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.capsule}"
    padding: "8px 14px"
    height: "36px"
  button-glass-pill-hover:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.spotlight-gold-light}"
  button-glass-destructive:
    backgroundColor: "rgba(251, 113, 133, 0.14)"
    textColor: "{colors.error-rose}"
    rounded: "{rounded.capsule}"
    padding: "7px 13px"
    height: "36px"
  input-field:
    backgroundColor: "{colors.surface-low}"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.input}"
    padding: "16px 18px"
  chip-glass:
    backgroundColor: "{colors.surface-low}"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.badge}"
    padding: "4px 10px"
  card-glass:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.card}"
    padding: "16px"
  island-liquid-glass:
    backgroundColor: "rgba(10, 15, 29, 0.14)"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.capsule}"
    padding: "9px 14px"
  nav-rail:
    backgroundColor: "rgba(10, 15, 29, 0.14)"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.capsule}"
    padding: "8px"
    width: "224px"
---

# Design System: PEeK

## Overview

**Creative North Star: "The Private Screening Room"**

PEeK treats the desktop media client like an intimate, acoustically quiet private screening room: deep midnight-navy architecture recedes behind movie artwork, so posters, stills, and ambient palette light own the room while floating controls catch crisp optical light. Rather than competing with cinema photography through loud ornamentation, every surface earns attention by restraint—quiet resting cards sit flush in darkness, and only genuinely elevated navigation rails, bars, dialogs, and action islands rise in crystal-clear Liquid Glass.

Floating glass in PEeK is optically alive rather than coated in dead grey plastic. Backdrop blur pairs with subtle chromatic vibrancy (`1.35x` saturation lift and luminance clarity), a sheer smoked core (`10%–14%` canvas tint), a curved upper meniscus crown, a directional Fresnel specular rim (`LiquidGlassRim`), and zero-interior-bleed drop shadows (`LiquidGlassShadow`). Everything strictly rejects flat muddy acrylic fog, dark interior shadow fills that choke backdrop light, harsh pure-black voids, and garish neon clutter.

**Key Characteristics:**
- Poster artwork and living ambient color wash lead every viewport; UI chrome recedes quietly.
- Optical Liquid Glass (`BackdropFilter` + chromatic vibrancy + directional Fresnel rim) is reserved strictly for elevated floating layers.
- Zero-interior-bleed outer shadows keep refracted glass crisp, luminous, and free of dark muddy centers.
- Tactile, restrained motion anchored to tapped media cards (`60 FPS` priority with automatic blur suspension during route flights).
- Token discipline enforced mechanically in CI (`tool/lint_design_tokens.dart`) with `lib/src/core/presentation/app_theme.dart` and `app_glass.dart` as the runtime source of truth.

## Colors

The palette anchors dark-room cinema legibility on deep navy glass washes, saving warm champagne gold for a single decisive call to action and crisp sky blue for quiet instrumentation.

### Primary
- **Spotlight Gold** (`colors.spotlight-gold`, `#E2BD72`): The sole primary CTA and active playback accent, guiding eye focus on hero play buttons, active timeline sliders, selected highlights, and primary queue actions.
- **Spotlight Gold Light** (`colors.spotlight-gold-light`, `#FFD27D`): Hover lift and specular rim highlight for active Spotlight Gold interactive pills and rail affordances.
- **On Spotlight** (`colors.on-spotlight`, `#19140B`): High-contrast deep espresso ink placed exclusively atop solid Spotlight Gold buttons and controls.

### Secondary
- **Projector Sky** (`colors.projector-sky`, `#7DD3FC`): Secondary cool optical accent for active settings indicators, diagnostics badges, keyboard focus rings, and hardware telemetry cues.
- **Accent Blue** (`colors.accent-blue`, `#60A5FA`): Cool gradient highlight and onboarding icon inflection supporting dark-navy chrome without competing against Spotlight Gold.
- **Glow Blue** (`colors.glow-blue`, `#4A90E2`): Fallback ambient backlight aura behind posters and stage cards prior to dynamic `AmbientPaletteExtractor` extraction.

### Neutral
- **Midnight Cinema Canvas** (`colors.midnight-canvas`, `#0A0F1D`): Full-window theater dark-navy ground chosen to eliminate pure-black OLED smearing while letting ambient poster light breathe.
- **Canvas Lift** (`colors.canvas-lift`, `#16223C`): Elevated opaque stage backdrop for recessed containers and nested surfaces that sit one plane above the canvas.
- **Search Panel Surface** (`colors.search-panel-surface`, `#121A2E`): Deep translucent marine tint underlying modal sheets and global search popovers so legibility holds over bright backdrops.
- **Surface Low / Surface / Surface High** (`colors.surface-low`, `colors.surface`, `colors.surface-high`): Translucent white glass washes (`12%`, `16%`, `22%` white) separating resting controls, standard Bento panels, and hovered/selected states.
- **Outline** (`colors.outline`, `28%` white): Hairline neutral stroke for resting glass cards, inputs, and secondary dividers.
- **Text Primary / Secondary / Tertiary** (`colors.text-primary`, `colors.text-secondary`, `colors.text-tertiary`): Pure crisp white (`100%`) for titles, softened alabaster (`85%`) for readable overview prose, and muted frost (`65%`) for metadata, eyebrow codes, and disabled captions.
- **Semantic Accents — Rating Gold / Warning Amber / Success Mint / Error Rose** (`colors.rating-gold`, `colors.warning-amber`, `colors.success-mint`, `colors.error-rose`): Reserved strictly for star ratings, offline storage warnings, watched/completed state (always paired with an icon), and destructive actions or errors with recovery context.

### Named Rules
**The Single Spotlight Rule.** At most one solid Spotlight Gold (`colors.spotlight-gold`) primary CTA may appear in a viewport; competing secondary actions stay in translucent Liquid Glass.
**The Token-Only Gate Rule.** Raw hex color literals (`Color(0x...)`) are forbidden inside `lib/src/app` and `lib/src/features`; every hue must resolve through `AppColors` and pass `tool/lint_design_tokens.dart`.

## Typography

**Display Font:** `Segoe UI Variable Display` (with `Microsoft YaHei UI, sans-serif` fallback)
**Body Font:** `Segoe UI Variable Text` (with `Microsoft YaHei UI, sans-serif` fallback)
**Label/Mono Font:** `Cascadia Mono` (with `Consolas, monospace` fallback)

**Character:** Clean Windows-native humanist geometry keeps Chinese and Latin cinema metadata calm and editorial at scale, while tightly tracked monospace eyebrows and tabular numerals anchor timecodes and counts without jitter.

### Hierarchy
- **Display** (`700`, `48px` / line-height `1.08` / tracking `-0.03em`): Hero cinema titles and featured stage headlines only.
- **Headline** (`700`, `28px` / line-height `1.2` / tracking `-0.02em`): Primary view headings and modal stage titles.
- **Title** (`700`, `18px` / line-height `1.3` / tracking `-0.015em`): Home rail section headers (`继续观看`, `最近添加`), Bento group headers, and medium card titles.
- **Body** (`400`, `16px` / line-height `1.58`): Primary narrative copy, movie synopses, and comfort reading blocks capped around desktop scannability limits (`65–75ch`).
- **Body Compact** (`400`, `14px` / line-height `1.5`): Secondary form copy, settings descriptions, and dense inspector rows.
- **Label** (`600`, `11px` / line-height `1.3` / tracking `+0.1em`): Monospace section eyebrows, hardware badges (`4K`, `HDR`), and timecode captions.

### Named Rules
**The Tabular Figures Rule.** Every dynamic counter, duration, bitrate, frame metric, and selection count must apply `AppTextStyles.tabular` (`FontFeature.tabularFigures`) so numbers never jitter horizontally on updates.

## Layout

Content lives on a disciplined `4px`/`8px` rhythm (`4px`, `8px`, `12px`, `16px`, `24px`, `32px`, `48px`, `64px`) inside a `1440px` maximum desktop container centered on ultrawide monitors. Horizontal page gutters resolve uniformly through `PeekPageSpacing.horizontal`: `32px` on desktop/tablet (`>=720px`) and `20px` on compact widths (`<720px`), with no ad-hoc per-page margins.

Navigation adapts smoothly across three viewport classes: at `>=1040px`, a collapsible Liquid Glass rail (`224px` expanded, `80px` collapsed via `240ms` continuous width animation with persistent tooltips); from `720px` to `1039px`, the `80px` compact rail; and below `720px`, a compact bottom navigation bar limited to five destinations. Switching top-level tabs preserves scroll position and widget state via GlobalKey-anchored views (`PeekIndexedTransitionStack`) with a `"stage lights first"` horizontal parallax transition (`14px` outgoing / `32px` incoming after a `100ms` beat). Windows frames enter frameless before the first frame (`DragToResizeArea` + floating `_WindowControls`), every interactive hit target meets at least `48x48px` (`8px` minimum gap), and poster cards share a unified `0.62` aspect baseline (`0.60 / 0.62 / 0.64` across library densities).

## Elevation & Depth

Depth follows a **Layered & Optically Lifted** hierarchy. Beneath everything sits a single root `AmbientBackdrop` tinted by the active poster (`AmbientPaletteExtractor` 48px decode into 12 hue buckets, LRU-cached, cross-fading over `420ms`). Static Bento cards, analytics tiles, and settings panels sit flat on this cinema plane via `AppGlass.decoration` with zero backdrop blur; only genuinely floating chrome—sidebar rail, top command bar, subpage glass bar, search dropdown, bulk selection dock, player control island, Home media rails, dialogs, and modal sheets—rises optically using `BackdropFilter`.

### Shadow Vocabulary
- **Liquid Contact Shadow (`0 4px 12px rgba(0, 0, 0, 0.34)`, outer-only):** Anchors floating capsules tightly to the plane immediately beneath them without darkening the glass center.
- **Liquid Float Shadow (`0 16px 34px rgba(0, 0, 0, 0.42)`, outer-only):** Deep atmospheric elevation underneath `VisionGlassCapsuleIsland`, dialogs, rails, and top bars, clipped strictly outside the silhouette via `LiquidGlassShadow` (`PathFillType.evenOdd`).
- **Selected Spotlight Halo (`0 0 18px rgba(226, 189, 114, 0.16)`, outer-only):** Subtle warm rim bloom reserved for highlighted Spotlight actions and active selection capsules.
- **Poster Ambient Glow (`0 12px 38px 2px` palette-matched hue + `0 16px 28px rgba(0, 0, 0, 0.40)`):** Cinema backlight projected behind featured posters via `PosterAmbientGlow`, synced to the active poster's dominant palette.
- **Semantic Blur Tiers (`AppGlass`):** Four mandatory blur tokens—`blurVeil` (`10px`, playback status feedback), `blurMini` (`12px`, mini-player hover veil), `blurPanel` (`24px`, dialogs, sheets, Home rails, subpage top bar), and `blurImmersive` (`38px`, top bar, window controls, navigation rail, search panel, bulk action island). `AppGlass.liquidFilter` scales the physical kernel to `(blur * 0.48).clamp(8.0, 18.0)` composed under the `1.35x` chromatic vibrancy matrix so text and posters remain fluidly refracted instead of turning into flat grey mud.

### Named Rules
**The Glass Means Floating Rule.** Static cards and inline grid items must never attach `BackdropFilter`; optical blur is an exclusive spatial signal that a surface floats above scrolling content.
**The Clear-Interior Shadow Rule.** Never paint a standard `BlurStyle.normal` `BoxShadow` behind a `BackdropFilter`; always wrap floating glass in `LiquidGlassShadow` (or `BlurStyle.outer`) so zero shadow fill darkens the optical core.
**The Transition Pause Rule.** Heavy chrome `BackdropFilter` layers subscribe to `PeekSharedFlight.routeTransitionActive` and pause backdrop readbacks during active `340ms–440ms` route morphs, keeping desktop transitions locked at `60 FPS`.

## Shapes

Every container maps to a strict 7-tier radius hierarchy in `AppRadius` so nested cards and controls stay concentric: `10px` (`button`), `12px` (`input`), `14px` (`menu` & tooltips), `16px` (`card`), `18px` (`mini-player`), `24px` (`stage` & centered dialogs), and `28px` / stadium (`capsule` islands, floating bars, and action pills), plus `6px` (`micro`) and `8px` (`badge`) micro tags. Only five narrow structural radii (`2`, `3`, `4`, `5.5` keycaps, `22` sidebar liquid indicator, `99` stadium match) are CI-whitelisted outside the hierarchy.

Floating Liquid Glass surfaces replace uniform solid borders with `LiquidGlassRim`: an angled directional Fresnel stroke (`1.25px`, peaking top-left `62%` white, tapering to `6%` on sides, and exiting bottom-right at `34%` caustic sheen or `45%` blended accent hue) paired with a `0.85px` inset top optical bevel (`22%` white fading cleanly into the body). Root window rounding yields to native Windows 11 square corners automatically when maximized, snapped, or full-screen (`WindowsWindowFrame`).

## Components

Every component pairs quiet resting precision with crisp physical micro-feedback: soft luminous hover transitions, `0.97` subtle press compression on glass pills (`0.965` on `Peek3DCard`), and unobstructed keyboard focus rings.

### Buttons
- **Shape:** `10px` (`rounded.button`) for inline form/toolbar actions; `28px` stadium capsules (`rounded.capsule`) for floating bar pills.
- **Primary:** Solid `Spotlight Gold` (`colors.spotlight-gold`) fill with dark `On Spotlight` (`colors.on-spotlight`) label, `15px 24px` padding, minimum `48px` height, brightening to `Spotlight Gold Light` on hover.
- **Hover / Focus:** Translucent pills step wash alpha cleanly while intensifying `LiquidGlassRim` from `0.72` to `0.95`, scaling `1.0 -> 0.97` on press (`180ms` `easeOutCubic`), and displaying a `2px` Spotlight Gold / Sky focus indicator for keyboard traversal.
- **Secondary / Ghost / Destructive:** Liquid Glass pills (`colors.surface-low` top-sheen meniscus + `LiquidGlassRim`) carry everyday actions (`查看媒体库`, `全选已加载`, `收藏`, `标为已观看`); destructive batch actions (`批量删除`) use a sheer `14%` rose wash tinted with `colors.error-rose` rim and text, always guarded by explicit confirmation dialogs.

### Chips
- **Style:** `VisionGlassBadge` renders compact `8px`-radius badges (`4px 10px` padding) with subtle `12%` white fill (or `16%` accent tint with `45%` accent hairline when highlighted) and crisp `11.5px` uppercase/tabular labels (`4K`, `HDR`, `Atmos`).
- **State:** Unselected filter/tag chips use `12%` white surface with `1px` outline; selected chips rise to `30%` white fill with bolder `700` label weight and icon confirmation.

### Cards / Containers
- **Corner Style:** `16px` (`rounded.card`) for media posters/stills, `24px` (`rounded.stage`) for elevated modal stages.
- **Background:** Media cards paint full-bleed `0.62`-aspect artwork directly without wrapping an outer `AppGlass.decoration` box; static info cards use `AppGlass.decoration` smoked meniscus gradients.
- **Shadow Strategy:** Featured posters project `PosterAmbientGlow` aligned with `AmbientPaletteExtractor`; scrolling grid cards stay shadow-free until hover tilt (`Peek3DCard`) or staggered wave entry (`PeekStaggeredGridItem`).
- **Border:** `1px` subtle `Outline` hairline on static Bento panels; hover highlights sweep dynamic specular sheen across the card plane.
- **Internal Padding:** `16px–24px` inside static containers, zero edge bleed around poster artwork.

### Inputs / Fields
- **Style:** `12px` radius (`rounded.input`), `12%` translucent fill (`colors.surface-low`), `1.1px` `Outline` stroke, and `16px 18px` comfortable padding with clear persistent labels and muted hint text (`colors.text-tertiary`).
- **Focus:** Smooth `1.6px` `Spotlight Gold` border transition (`colors.spotlight-gold`) with preserved selection/caret clarity for mouse and keyboard use.
- **Error / Disabled:** Inline `1.5px` `Error Rose` stroke paired with actionable text explanations and recovery steps directly adjacent to the field.

### Navigation
- **Desktop & Compact Chrome:** Collapsible Liquid Glass sidebar (`224px` -> `80px`) driven by an asymmetric fluid stretch indicator (`_LiquidRailIndicator`: fast leading edge `Interval(0.0, 0.62)`, trailing edge `Interval(0.14, 1.0)`), paired with floating top command bar (`top-command-bar`), global search capsule, and frameless `_WindowControls` (hidden automatically inside full immersion playback).
- **Subpages & Mobile:** Secondary pages render a transparent top bar (`PeekSubpageTopBar`) that seamlessly materializes into a blurred Liquid Glass capsule (`blurPanel`) once scrolled; viewports `<720px` switch to a bottom bar of up to 5 top-level destinations.

### Liquid Glass Floating Island
`VisionGlassCapsuleIsland` (used in `LibraryBulkActionBar`, `HomeMediaTrack` rails, and playback control islands) stacks: `LiquidGlassShadow` -> `ClipRRect(28px)` -> `BackdropFilter(liquidFilter)` (automatically gated by `PeekSharedFlight.routeTransitionActive` and active visibility flags) -> sheer meniscus optical gradient (`10%–14%` base tint) -> hairline-separated pill clusters -> `LiquidGlassRim` top specular bevel. Detail navigation transitions morph directly from the tapped card's screen rectangle (`PeekSpatialPageRoute`: `440ms` expand / `340ms` retract) into the settled poster slot without remounting page state.

## Do's and Don'ts

### Do:
- **Do** isolate all Liquid Glass blur, shadow, rim, and vibrancy tokens inside `AppGlass` / `AppColors` / `AppRadius` (`app_theme.dart` & `app_glass.dart`) and enforce with `tool/lint_design_tokens.dart`.
- **Do** pair `BackdropFilter` floating islands with `LiquidGlassShadow` (or `BlurStyle.outer`) and low canvas alpha (`0.10–0.14`) so underlying posters and text clearly refract through the glass.
- **Do** suspend heavy floating `BackdropFilter` passes during active `340ms–440ms` route transitions (`PeekSharedFlight.routeTransitionActive`) and while offscreen docks (`LibraryBulkActionBar`) are inactive.
- **Do** use `AppTextStyles.tabular` on every counter, timer, selection badge, and diagnostic metric.
- **Do** pair semantic status colors (`Success Mint`, `Error Rose`, `Warning Amber`) with explicit icons or explanatory labels, and enforce native Windows 11 square corners when maximized.

### Don't:
- **Don't** place `BackdropFilter` inside static grid cards, analytics tiles, or opaque containers—keep blur strictly on genuinely floating layers (**The Glass Means Floating Rule**).
- **Don't** paint `BlurStyle.normal` `BoxShadow` behind a `BackdropFilter` or write `color:` alongside `gradient:` on the same `BoxDecoration`—that creates dark muddy black-brown slabs.
- **Don't** write raw `Color(0x...)` literals, un-tokenized `BorderRadius.circular(N)`, or bare numeric `sigmaX`/`sigmaY` literals inside `lib/src/app` or `lib/src/features`.
- **Don't** place more than one solid `Spotlight Gold` primary CTA per screen or nest extra glass shells around `Peek3DCard` posters (no double borders or mismatched concentric radii).
- **Don't** run full-page Gaussian blur during top-level tab switches or re-parent `GlobalKey`-anchored tab subtrees mid-transition.

# Project: EmbyPlayer (PEeK) UI Style Consistency Audit & Unification Plan

> 历史审计快照，色值与 Token 现行规范以 `design-system/default/MASTER.md` 及 `lib/src/core/presentation/app_theme.dart` 为准。

## Architecture & Design System Baseline
- **Design Philosophy**: Stagecraft Cinema (舞台式暗场影院) + Liquid VisionOS (流体空间玻璃拟态), defined authoritatively in `design-system/default/MASTER.md` and supported by canonical presentation components in `lib/src/core/presentation/`.
- **Canvas & Surface Palette (Synced to Runtime Tokens)**:
  - Canvas: `#0A0F1D`
  - Surface Low: `#1FFFFFFF` (玻璃拟态半透明白，12% white)
  - Surface: `#29FFFFFF` (玻璃拟态半透明白，16% white)
  - Surface High: `#38FFFFFF` (玻璃拟态半透明白，22% white)
  - Outline: `#47FFFFFF` (玻璃拟态高光描边，28% white)
  - Surface Frosted Glass: `AppGlass` 四档语义模糊（`blurVeil: 10`, `blurMini: 12`, `blurPanel: 24`, `blurImmersive: 38`）
- **Brand & Accent Colors**:
  - Spotlight Gold: `#E2BD72` / `#FFD27D` (primary CTA, active playback rail, key focus indicators)
  - Sky Accent: `#7DD3FC` (secondary indicators, settings & diagnostics badge state)
  - Defect Found: `lib/src/app/theme.dart` assigns `spotlight = Color(0xFFFFFFFF)` (pure white), causing gold accent to be missing system-wide!
- **Strict Radius Hierarchy**:
  - Buttons: `10.0`
  - Input fields: `12.0`
  - Menus / Tooltips: `14.0`
  - Cards: `16.0`
  - Mini-Player Island: `18.0`
  - Stage / Dialogs: `24.0`
  - Action Capsules & Floating Islands: `28.0` / Stadium
  - Defect Found: `theme.dart` blanket assignment `kAppCornerRadius = 28.0` indiscriminately applied to all Material widgets, causing 187+ ad-hoc overrides.
- **Specular Rim Light & Borders**:
  - Standard rim: `1.2px` gradient stroke `Colors.white.withValues(alpha: 0.28-0.34)`
  - Defect Found: Ad-hoc usage of `Border.all(color: Colors.white10, width: 1.0)`.

---

## Feature & Component Audit Inventory
| # | Feature / Component | File Location | Observed Style & Defect | Documented Specification | Unified Solution | Status |
|---|---------------------|---------------|-------------------------|--------------------------|------------------|--------|
| 1 | Navigation Rail Indicators (User Image Issue) | `lib/src/features/home/presentation/home_shell.dart:1116, 1311, 1393, 1563, 1834` | In collapsed mode, 48x52 pill with r=28 renders as a circular badge with 1.2px border around Home, while adjacent hover/expanded items render as stadium pills. Compounded by `_TopDestinationHeading` 34x34 circle. | Unified pill capsule with consistent geometric proportion: collapsed 44x44 circular plate (r=22); expanded 192x44 stadium capsule (r=22). | Unify collapsed/expanded geometry constraints; align hover/active indicator shapes with r=22 circular/stadium plates. | RESOLVED |
| 2 | Window Frame Maximization | `lib/src/app/app.dart:49-65` | `ClipRRect(borderRadius: AppRadius.borderRadius)` wraps entire root window without checking `windowManager.isMaximized()`, creating black curved corners on maximized Win11. | `MASTER.md:52`: Windows 11 maximized/snapped windows must stay square without simulated Flutter corner clipping. | Wrap `ClipRRect` in conditional check on `windowManager.isMaximized()` / full screen. | RESOLVED |
| 3 | Brand Accent Color Token | `lib/src/app/theme.dart:55-58` | `AppColors.spotlight` is hardcoded as pure white (`0xFFFFFFFF`). All primary CTAs, active sliders, and play buttons lack gold. | `MASTER.md:25`: Spotlight Gold `#E2BD72` / `#FFD27D` is the sole primary accent and active state highlight. | Update `AppColors.spotlight = Color(0xFFE2BD72)` and add `onSpotlight = Color(0xFF19140B)`. | RESOLVED |
| 4 | Global Radius Hierarchy Fragmentation | `lib/src/app/theme.dart:31-48, 249-419` | `kAppCornerRadius = 28.0` applied to all Material widgets (buttons, inputs, cards, dialogs, chips, tooltips), causing 187+ ad-hoc overrides. | `MASTER.md:54`: Button 10px, Input 12px, Menu 14px, Card 16px, Mini-Player 18px, Stage 24px, Capsule 28px. | Refactor `AppRadius` in `theme.dart` into hierarchical tokens (`radiusButton`, `radiusInput`, `radiusCard`, etc.). | RESOLVED |
| 5 | Modal Sheets Missing Frosted Glass Blur | `batch_download_sheet.dart`, `danmaku_settings_sheet.dart`, `bangumi_binding_sheet.dart`, `audio_enhancement_sheet.dart`, `playback_quality_sheet.dart` | Use `AppGlass.decoration(radius: 24)` directly on `Container` without `BackdropFilter`, rendering flat semi-transparent boxes. | `MASTER.md:62`: Translucent surfaces require `BackdropFilter(sigmaX: 20-28, sigmaY: 20-28)`. | Wrap sheet content in `GlassSheet` with `BackdropFilter(sigmaX: 24-28, sigmaY: 24-28)`. | RESOLVED |
| 6 | Media Library Card Concentric Distortion | `lib/src/features/library/presentation/media_library_page.dart:2240-2244`, `favorites_page.dart:591-594`, `authenticated_home_page.dart:2118-2144` | Redundant outer `Container(decoration: AppGlass.decoration)` around `Peek3DCard` (padding 8, outer r=28 vs inner r=28), distorting concentricity. | `home.md:41`: Media cards have no permanent glass container; poster/still serves as visual layer. | Remove redundant outer glass container from library, favorites, and home cards, aligning `Peek3DCard` to independent `AppRadius.card` (16px) curvature. | RESOLVED |
| 7 | Player Bottom Control Island Blur & CTA | `lib/src/features/player/presentation/playback_controls.dart:696-705` | Ad-hoc container with `sigmaX: 12, sigmaY: 12`; play/pause button is a white circle instead of Spotlight Gold stadium capsule. | `player.md:9`: Floating capsule island `radius: 28px, blur: 24px`; primary playback CTA is Spotlight Gold. | Adopt `VisionGlassCapsuleIsland(blur: 24)` and use Spotlight Gold for primary play/pause CTA. | RESOLVED |
| 8 | Floating Mini-Player Radius Mismatch | `lib/src/features/player/presentation/floating_mini_player.dart:88` | Uses `radius: AppRadius.value` (28.0px); hover overlay lacks 12px blur. | `player.md:17, 20`: Mini-player `radius: 18px` with 12px blur hover veil. | Change corner radius from 28px to 18px and add `BackdropFilter(sigmaX: 12)` to hover veil. | RESOLVED |
| 9 | Dedupe Page Poster & Button Radius Jump | `lib/src/features/dedupe/presentation/media_dedupe_page.dart:366-419, 755-768` | Comparison cards clip posters to radius 10 while `Peek3DCard` defaults to 28; action buttons jump across 5 different radii; hardcoded colors (`redAccent`). | Unified card radius 16px, button radius 10px, semantic status badges. | Standardize dedupe cards to `radiusCard` (16px), buttons to `radiusButton` (10px), use `AppColors.error`. | RESOLVED |
| 10 | Server Accounts Active Source Indicator | `lib/src/features/servers/presentation/server_accounts_page.dart:517-649, 810-815` | Missing 4px Spotlight Gold accent light rail on active source stage; radii jump from 6 to 99; lacks frosted blur. | `settings.md:17`: Active playback source uses 4px Spotlight Gold left accent rail. | Implement 4px Spotlight Gold left accent bar; standardize card radii to 16px. | RESOLVED |
| 11 | Settings Option Cards Selection Disparity | `lib/src/features/settings/presentation/playback_settings_section.dart:289-756` | Hardware decoding option uses Indigo (`#7DD3FC`), while Bitrate/Speed options use White (`#FFFFFF`); hardcoded `#58C99A` and `amber`. | Unified selection style across all settings sections: Spotlight Gold or Projector Indigo with consistent opacity. | Unify selection state indicator tokens across all settings sections. | RESOLVED |
| 12 | System Dialogs & Connection Popups | `lib/src/features/home/presentation/connection_dialogs.dart:57, 224` | `AddServerDialog` & `LoginDialog` use `AlertDialog` with semi-opaque background `#E6151F36` and no `BackdropFilter`. | `MASTER.md:54, 62`: Dialogs must have 24px continuous curvature and 24px frosted glass blur. | Wrap dialogs in `GlassSurface(radius: 24, blur: 24)`. | RESOLVED |
| 13 | Context Menus & Tooltips Geometry Clash | `lib/src/core/presentation/peek_context_menu.dart:46-50`, `theme.dart:397` | Context menus and Tooltips use `AppRadius.borderRadius` (28px bubble corners) with blue shadow `#4D4A90E2`, clashing with `PeekKeycapTooltip` (8px). | Menus and tooltips: radius 14px (or 8px for keycaps), neutral shadow `#000000`. | Update menu radius to 14px, tooltip radius to 8-14px, remove hardcoded blue shadow. | RESOLVED |
| 14 | Ad-hoc Spec Chips vs Canonical VisionGlassBadge | `lib/src/features/media/presentation/media_detail_page.dart:1754` | Re-implements private `_SpecChip` with ad-hoc padding/opacity instead of using canonical `VisionGlassBadge`. | Reuse canonical presentation components from `lib/src/core/presentation/`. | Replace private `_SpecChip` with canonical `VisionGlassBadge`. | RESOLVED |

---

## Root Cause Analysis Summary
1. **Indicator Inconsistency Root Cause**: In `home_shell.dart`, `_LiquidRailIndicator` computes width dynamically as $48 + 144 \times \text{progress}$. At $\text{progress}=0$, the $48 \times 52$ box with $r=28$ becomes a circle. Adjacent expanded items or command bar buttons (`_TopDestinationHeading` 34x34 circle) create visual dissonance where one item has a circular border indicator while another has a stadium pill background.
2. **Missing Token Root Cause**: `MASTER.md` defines Spotlight Gold (`#E2BD72`), but `AppColors.spotlight` in `theme.dart` was defined as `0xFFFFFFFF` (pure white).
3. **Radius Fragmentation Root Cause**: Blanket `kAppCornerRadius = 28.0` in `theme.dart` forced developers to bypass the theme and hardcode `BorderRadius.circular(N)` in over 187 locations.
4. **Missing Blur Root Cause**: `AppGlass.decoration` is merely a `BoxDecoration` without `BackdropFilter`. Developers applying it directly to `Container` produced transparent flat surfaces lacking optical refraction.

---

## Proposed Remediation Architecture
1. **Design Token Harmonization (`lib/src/app/theme.dart`)**:
   - Restore Spotlight Gold (`#E2BD72` / `#FFD27D`) and `onSpotlight` (`#19140B`).
   - Introduce hierarchical radius tokens:
     * `AppRadius.button = 10.0`
     * `AppRadius.input = 12.0`
     * `AppRadius.menu = 14.0`
     * `AppRadius.card = 16.0`
     * `AppRadius.miniPlayer = 18.0`
     * `AppRadius.stage = 24.0`
     * `AppRadius.capsule = 28.0` (Stadium)
2. **Navigation Rail Geometry Unification (`home_shell.dart`)**:
   - Enforce uniform indicator geometry:
     * Collapsed mode: fixed $48 \times 48\text{px}$ with $r=14\text{px}$ rounded square or true uniform pill.
     * Expanded mode: $208 \times 48\text{px}$ with $r=24\text{px}$.
     * Harmonize hover highlight shape and active indicator shape.
3. **Window Frame Rectification (`app.dart`)**:
   - Check `windowManager.isMaximized()` before applying `ClipRRect(borderRadius: 28)`.
4. **Frosted Glass Elevation (`lib/src/app/glass.dart` & feature sheets)**:
   - Provide a turnkey `GlassSheet` / `GlassSurface` widget that couples `BackdropFilter(sigma: 20-28)` with `AppGlass.decoration`.
5. **Feature Screen Adoption**:
   - Media Library & Favorites: eliminate redundant outer glass container.
   - Player OSD: upgrade blur to 24px; style play/pause button in Spotlight Gold.
   - Server Accounts & Settings: add 4px Spotlight Gold active rail; unify selection styling.

---

## 第二轮审计修复记录（2026-11 规范 ↔ 代码一致性收敛与 CI 门禁）

| 审计维度 | 发现问题 | 修复措施 | 自动化门禁 | 状态 |
|---|---|---|---|---|
| 色彩 Token 单一事实源 | `MASTER.md` 仍记录旧款不透明 `#08090D`/`#0E1118` 色板及 `#58C99A`/`#FF8585`；`AppColors.indigo` 名为靛蓝实为天蓝 `#7DD3FC` | 以运行时代码为准同步更新 `MASTER.md` 与 `PROJECT.md` 色彩表并声明代码单一事实源；将 `AppColors.indigo` 重命名为 `AppColors.sky` 并全局更新引用；补充 `warningAmber`、`warningAmberLight`、`ratingGold`、`glowBlue`、`accentBlue` 等语义 Token 替换组件内硬编码十六进制颜色 | `tool/lint_design_tokens.dart` 禁止 `lib/src/app/` 与 `lib/src/features/` 出现未加 `// dart-define-allow-color` 豁免注释的 `Color(0x` 字面量；`test/theme_and_window_frame_test.dart` 守护核心色彩 Token | RESOLVED |
| 圆角层级收敛 | 个别页面与播放浮层仍残留 `13px`、`20px`、`8px` 等偏离 7 级圆角层级的裸写 `BorderRadius.circular` | 将 `connection_home_page` / `playback_diagnostics_panel` 的 `13px` 归入 `AppRadius.borderMenu`、`8px` 卡片容器误用归入 `AppRadius.borderCard`、播放反馈胶囊 `20px` 归入 `AppRadius.borderCapsule`，其余 `6/8/10/12/14/16px` 字面量全部改用对应 `AppRadius.border*` 令牌，并在 `MASTER.md` 明确合法微件例外清单（`2/3/4/5.5/22/99`） | `tool/lint_design_tokens.dart` 禁止白名单 `{2, 3, 4, 5.5, 22, 99}` 之外的 `BorderRadius.circular(<数字>)`；`test/home_shell_interaction_test.dart` 保留 `r=22` 断言 | RESOLVED |
| 模糊档位语义化 | `MASTER.md` 仅标注 `20-28`，实际代码分散存在 `10/12/18/20/24/26/28/30/32/34/38` 多档裸写 `sigma` | 在 `AppGlass` 定义四档语义模糊常数（`blurVeil=10`、`blurMini=12`、`blurPanel=24`、`blurImmersive=38`），全量替换 `lib/` 中组件模糊数值并同步更新 `MASTER.md` | `tool/lint_design_tokens.dart` 禁止 `lib/src/app/` 与 `lib/src/features/` 直接书写 `ImageFilter.blur(sigmaX/Y: <数字>)`（允许 `// dart-define-allow-blur` 注释特例），已接入 `.github/workflows/windows-release.yml` CI 流程 | RESOLVED |

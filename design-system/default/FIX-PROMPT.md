# PEeK UI 一致性修复提示词（Consistency Remediation Prompt）

> 用途：将下文整段交给编码 Agent（或作为 PR 任务描述）执行。目标是消除 2026-11 审计发现的"规范文档 ↔ 代码实现"漂移，并把审计结论固化为自动化门禁，防止再次漂移。
> 前置阅读：`design-system/default/MASTER.md`、`PROJECT.md`（上一轮审计）、`lib/src/core/presentation/app_theme.dart`、`lib/src/core/presentation/app_glass.dart`。
> 验收基线：`dart format --output=none --set-exit-if-changed lib test tool`、`flutter analyze`、`flutter test` 全部通过。

---

## 任务一：Token 单一事实源对齐（Doc ↔ Code Sync）

**背景**：`MASTER.md` 与 `app_theme.dart` 对同一 Token 给出了不同数值，规范自称唯一事实源但已失效。

**执行步骤**：

1. 以 **代码实现为准** 更新 `design-system/default/MASTER.md` 色彩 Token 表（代码是用户实际看到的，且已被 `test/theme_and_window_frame_test.dart` 钉住）：
   - Canvas：`#08090D` → `#0A0F1D`（对齐 `AppColors.canvas`）
   - Surface Low / Surface / Surface High / Outline：改为"玻璃拟态半透明白"语义描述（`#1FFFFFFF` / `#29FFFFFF` / `#38FFFFFF` / `#47FFFFFF`），不再使用不透明的 `#0E1118` 系列旧值
   - Success：`#58C99A` → `#34D399`；Error：`#FF8585` → `#FB7185`
2. 修复名实不符的 Token：`AppColors.indigo = #7DD3FC` 实际是天蓝色，与"Projector Indigo `#767BEA`"的语义矛盾。二选一：
   - **方案 A（推荐）**：将 `indigo` 重命名为 `sky`（值不变 `#7DD3FC`），全局更新引用；如需真正的靛蓝焦点环再新增 `indigo = #767BEA` 并接入焦点环。
   - 方案 B：值改为 `#767BEA` 并目视回归所有引用点。**禁止**保留"名字叫 indigo 但渲染天蓝"的现状。
3. `PROJECT.md` 第 5-14 行的 Canvas/Surface 色值同步更新，并在文件顶部标注"历史审计快照，色值以 MASTER.md 为准"。
4. 在 `MASTER.md` 色彩表下方补一句权威声明："色彩数值以 `lib/src/core/presentation/app_theme.dart` 的 `AppColors` 为运行时实现，本表为其文档镜像；两者不一致时以代码为准并修正本表。"

---

## 任务二：硬编码颜色清扫 + CI 门禁

**背景**：MASTER.md 第 31 行明文禁止组件内临时十六进制颜色，但无强制机制，以下硬编码为审计后重新长出的：

- `lib/src/app/shell/home_shell_overlays.dart`：`#F59E0B` × 3、`#FBBF24` × 3（琥珀色警示）、`#60A5FA`
- `lib/src/app/shell/home_shell_rail.dart`：`#BAE6FD`、`#60A5FA`、`#0A0F1D`
- `lib/src/features/details/presentation/`：`#FFB800`（hero 高亮 ×2）、`#224A90E2` / `#334A90E2` / `#454A90E2`（辉光）
- `lib/src/features/search/presentation/top_search_bar.dart`：`#8A121A2E`、`#FFB800`
- `lib/src/features/player/presentation/`：`audio_enhancement_sheet.dart` `#FF9800`；`floating_mini_player.dart` / `playback_controls.dart` / `media_library_controls.dart` / `skip_intro_overlay.dart` 的 `#**4A90E2` 辉光系列

**执行步骤**：

1. 在 `AppColors` 补充语义 Token（命名按用途而非颜色）：
   - `warningAmber = #F59E0B`、`warningAmberLight = #FBBF24`（下载/存储警示）
   - `ratingGold = #FFB800`（评分/高亮，注意与 spotlight 区分语义）
   - `glowBlue = #4A90E2`（海报背光溢出，替换全部 `#**4A90E2` 变体，alpha 内联保留）
   - 一次性使用色（如 `#E81123` 关闭按钮红、`#581C87` 启动紫）评估是否值得入 Token；值得则命名入列，不值得则在代码处加 `// dart-define-allow-color: <理由>` 注释白名单。
2. 全局替换上述文件中的字面量为新 Token。
3. **新增 CI 门禁**：创建 `tool/lint_design_tokens.dart`（接入 CI 的 analyze 阶段之后），规则：
   - 扫描 `lib/src/features/` 与 `lib/src/app/`，禁止出现 `Color(0x` 字面量
   - 白名单：含 `// dart-define-allow-color` 的行、`lib/src/core/presentation/app_theme.dart` 与 `app_glass.dart` 本身
   - 违规时非零退出并打印文件:行号
4. 在 `MASTER.md` 第 31 行禁令后追加："本规则由 `tool/lint_design_tokens.dart` 在 CI 强制执行。"

---

## 任务三：圆角层级收敛

**背景**：7 级圆角 Token 已有测试守护，但偏离值仍在增长。

**执行步骤**：

1. 逐项处理以下偏离（判断语义后归入最近层级，**不要**机械四舍五入）：
   - `13px`：`connection_home_page.dart:633`、`playback_diagnostics_panel.dart:195` → 面板类归 `AppRadius.borderMenu`(14) 或 `borderCard`(16)，按容器语义选择
   - `20px`：`playback_status_overlays.dart:93/100/155`、`playback_controls.dart:1362/1369/1442` → 浮层胶囊归 `borderStage`(24) 或 `borderMiniPlayer`(18)；若为 Stadium 药丸应改 `borderCapsule`(28) 或 `StadiumBorder`
   - `8px`：`connection_home_page.dart:398`（卡片级容器误用 badge 半径）→ 归 `borderCard`(16)
2. 以下值判定为**合法**，不改：2/3/4px（进度条、指示条微件）、5.5px（keycap）、22px（侧栏 r=22 已在 PROJECT.md 审计中确认为有意设计）、99px（药丸等价 Stadium）。
3. 将"合法例外清单"写进 `MASTER.md` 圆角一节，注明微件级半径（≤4px 指示条、5.5px keycap、22px 侧栏板）不属于 7 级层级。
4. 扩展 `tool/lint_design_tokens.dart`：禁止 `lib/src/features/` 与 `lib/src/app/` 中出现白名单数值之外的 `BorderRadius.circular(<数字>)`；白名单 = {2, 3, 4, 5.5, 22, 99}。

---

## 任务四：模糊档位语义化

**背景**：MASTER.md 规定 `sigma 20–28`，实际代码存在 10/12/20/24/28/32/34/38 共 8 档，超档位的 32/34/38 无文档豁免。

**执行步骤**：

1. 在 `AppGlass`（`app_glass.dart`）定义 4 个语义模糊常量：
   ```dart
   static const double blurVeil = 10;      // 轻纱：状态浮层、按压反馈
   static const double blurMini = 12;      // 迷你播放器悬停（player.md 既定）
   static const double blurPanel = 24;     // 标准：控制岛、对话框、面板
   static const double blurImmersive = 38; // 沉浸：侧栏、顶栏、全局搜索
   ```
2. 全局替换字面量：`10→blurVeil`、`12→blurMini`、`20/24/28→blurPanel`（20 与 28 并入 24，目视回归确认无突变感）、`32/34/38→blurImmersive`。
3. 更新 `MASTER.md` 模糊条目：删除"20-28"区间描述，改为 4 档语义表，并注明"禁止在组件内直接书写 sigma 数值"。
4. 扩展 lint：禁止 `lib/src/features/` 与 `lib/src/app/` 中 `ImageFilter.blur(sigmaX: <数字>` 字面量。

---

## 任务五：回归验证与文档收尾

1. `dart format lib test tool`
2. `flutter analyze` —— 零告警
3. `flutter test` —— 426 个测试全绿；重点关注：
   - `test/theme_and_window_frame_test.dart`（Token 断言，任务一改值时同步更新）
   - `test/home_shell_interaction_test.dart:426`（r=22 断言，任务三不得破坏）
4. 手动目视回归（`flutter run -d windows`）：首页轮播环境光、侧栏指示器、播放控制岛、详情页 hero、全局搜索栏，确认颜色/圆角/模糊无感知突变。
5. 更新 `docs/ARCHITECTURE.md` 的 `core/presentation` 描述，提及 `tool/lint_design_tokens.dart` 门禁。
6. 在 `PROJECT.md` 追加第二轮审计记录：问题 → 修复 → 门禁，状态 RESOLVED。

---

## 约束（写入 Agent 指令）

- **不改行为**：本批次纯样式 Token 收敛，禁止顺手重构组件逻辑、调整布局尺寸或改动动效参数。
- **不改测试语义**：除任务一明确要求同步的 Token 断言外，不得修改任何测试的期望值。
- **分层不破**：`core/presentation` 不得 import `features/` 或 `app/`；新 lint 工具只放 `tool/`，不进 `lib/`。
- **中文文档**：MASTER.md、PROJECT.md 的更新使用中文，代码注释维持英文。

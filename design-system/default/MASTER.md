# PEeK 设计系统

> 页面实现先读取 `design-system/default/pages/[page].md`；页面规则覆盖本文件，其余规则继承本文件。

## 产品方向

- 产品：Jellyfin / Emby 桌面家庭影音播放器
- 风格：Stagecraft Cinema（舞台式暗场影院）+ Liquid VisionOS（流体空间玻璃拟态）
- 关键词：内容优先、沉浸深色、悬浮胶囊岛、氛围微光（Ambient Glow）、镜面高光边缘、聚光金、克制高级
- 设计参数：视觉变化 7/10、动效 4/10、密度 6/10
- 原则：海报和影片信息是主角，悬浮玻璃质感与空间氛围光负责建立现代影院沉浸感

## 色彩 Token

| Token | Hex / ARGB | 语义与用途 |
|---|---:|---|
| Canvas | `#0A0F1D` | 深海暗蓝底色（`AppColors.canvas`），避免纯黑拖影 |
| Surface Low | `#1FFFFFFF` | 玻璃拟态半透明白（12% 白），用于侧栏低层与轻容器 |
| Surface | `#29FFFFFF` | 玻璃拟态半透明白（16% 白），用于标准面板与对话框 |
| Surface High | `#38FFFFFF` | 玻璃拟态半透明白（22% 白），用于悬停、选中与强调浮层 |
| Outline | `#47FFFFFF` | 玻璃拟态高光描边（28% 白），用于卡片边框与分隔 |
| Text Primary | `#FFFFFF` | 标题与主要信息（`AppColors.textPrimary`） |
| Text Secondary | `#D9FFFFFF` | 正文与辅助信息（85% 白，`AppColors.textSecondary`） |
| Text Tertiary | `#A6FFFFFF` | 标签与次要提示（65% 白，`AppColors.textTertiary`） |
| Spotlight Gold | `#E2BD72` / `#FFD27D` | 唯一主操作、当前播放高亮（`AppColors.spotlight` / `spotlightLight`） |
| On Gold | `#19140B` | 金色表面上的文本与图标（`AppColors.onSpotlight`） |
| Sky Accent | `#7DD3FC` | 诊断/设置激活态、冷光点缀与次级状态（`AppColors.sky`） |
| Accent Blue | `#60A5FA` | 品牌微光梯度与快捷引导图标点缀（`AppColors.accentBlue`） |
| Glow Blue | `#4A90E2` | 海报背光溢出与浮空岛氛围光（`AppColors.glowBlue`，按需配透明度） |
| Rating Gold | `#FFB800` | 评分星标高亮（`AppColors.ratingGold`，区别于操作主色聚光金） |
| Warning Amber | `#F59E0B` / `#FBBF24` | 离线缓存/下载与存储警示（`AppColors.warningAmber` / `warningAmberLight`） |
| Success | `#34D399` | 已连接、已观看、已完成（`AppColors.success`），同时配图标/文字 |
| Error | `#FB7185` | 错误与不可用状态（`AppColors.error`），同时配图标/说明 |

> 色彩数值以 `lib/src/core/presentation/app_theme.dart` 的 `AppColors` 为运行时实现，本表为其文档镜像；两者不一致时以代码为准并修正本表。

禁止在组件内增加临时十六进制颜色；先补充语义 Token。主操作每屏最多一个金色 CTA。本规则由 `tool/lint_design_tokens.dart` 在 CI 强制执行。

## 字体

- 展示标题：`Segoe UI Variable Display`，中文回退 `Microsoft YaHei UI`
- 正文：`Segoe UI Variable Text`，中文回退 `Microsoft YaHei UI`
- 数据/时间：`Cascadia Mono`，回退 `Consolas`
- 字阶：12 / 14 / 16 / 18 / 24 / 32 / 48
- 正文最小 14px，常规正文 16px，行高 1.5–1.65
- 大标题 600–700，正文 400，标签 500–600

## 布局与间距

- 使用 4/8pt 网格：4、8、12、16、24、32、48、64（网格间距只允许取这些档位）
- 桌面内容最大宽度 1440px（超出后内容居中，两侧留白）
- 页面水平边距统一走 `PeekPageSpacing.horizontal`：桌面（≥720px）32px、紧凑（<720px）20px，各页面不得手写其他值
- ≥1040px：224px 带文字侧栏
- 720–1039px：80px 紧凑侧栏，但保留 Tooltip 与语义标签
- <720px：底部导航，最多五项
- 一级导航切换必须保留各页滚动位置与操作现场；重复选择当前首页或媒体库时回到顶部
- ≥1040px 的文字侧栏允许用户主动收起为 80px 图标栏；收起态保留 Tooltip、语义标签和激活光轨，切换使用 240ms 空间连续动画
- Windows 原生窗口在首帧显示前进入 frameless，不保留隐藏标题栏的缩放框、白边或整宽自绘窗框；最小化/最大化/关闭按钮悬浮整合进页面栏，播放器沉浸时全部退出画面
- Windows 11 窗口态使用系统标准圆角；最大化、贴靠和全屏由系统保持直角，不在 Flutter 内容层伪造四角
- 可点击区域最小 48×48px，交互项间距至少 8px
- 圆角：按钮 10px（`borderButton`）、输入框 12px（`borderInput`）、菜单 14px（`borderMenu`）、卡片 16px（`borderCard`）、迷你播放器 18px（`borderMiniPlayer`）、主舞台与对话框 24px（`borderStage`）、操作胶囊与浮空控制岛 28px（`borderCapsule`）/ Stadium。
  - 合法例外清单（微件级与特定结构圆角，不属于 7 级层级，由 `tool/lint_design_tokens.dart` 白名单放行）：`2` / `3` / `4`px（进度条、轨道刻度指示条微件）、`5.5`px（键帽微件 `PeekKeycapBadge`）、`22`px（侧栏液态激活板与启动预热对应板）、`99`px（全圆药丸等价 `StadiumBorder`）。

## 层级与效果

- 采用 VisionOS 空间流体玻璃拟态（Spatial Glass）：悬浮胶囊岛、物理级折射微边框与双层空间投影。
- 全局动态环境光（`AmbientBackdrop` + `SpatialAmbientController`）：由顶层 `HomeShell` 统一承载电影氛围光。氛围光色优先由当前海报/背景图经 `AmbientPaletteExtractor`（48px 解码、12 色相桶投票、影院级压暗保饱和调色，32 条 LRU 缓存）实时提取，提取完成前回退到固定三档主题（暖金、赛博紫、深空蓝）；随首页轮播或详情页切换以 420ms 交叉淡入平滑流转；子级一级页面（如媒体库、收藏、演员页）必须保持透明画布（`Colors.transparent`），严禁嵌套重复的 `AmbientBackdrop` 或不透明浅色 `SliverAppBar` 顶栏遮挡环境光。
- 普通卡片：1px Outline，海报卡片支持背光溢出（`PosterAmbientGlow`）与 3D 视差倾斜高光（`Peek3DCard`）。背光颜色优先取自同一海报的 `AmbientPalette.primary`（与全局环境光同源同色），提取完成前使用 `glowColor` 兜底。
- 浮空胶囊与控制岛：采用 `AppGlass.visionOSDecoration`，迎光面采用 1.2px 半透白色渐变反光高光（Specular Rim Light），底部具有深邃接触阴影（blur 42）与蓝紫微光弥散层。
- 模糊（`AppGlass` 四档语义令牌，禁止在组件内直接书写 `sigma` 数值，由 `tool/lint_design_tokens.dart` 强制约束）：
  - `blurVeil`（`10`）：轻纱档，用于播放状态浮层、快进/快退按压反馈
  - `blurMini`（`12`）：迷你播放器悬停遮罩（`player.md` 既定）
  - `blurPanel`（`24`）：标准档，用于控制岛、弹窗、设置/音轨/弹幕抽屉与子页顶栏
  - `blurImmersive`（`38`）：沉浸档，用于侧栏导航、顶栏、窗口胶囊按钮、浮空统计岛与全局搜索下拉面板
- 静态信息卡片（统计卡、设置选项卡、空状态面板、Bento 卡）只允许 `AppGlass.decoration`（渐变 + 描边 + 投影，无 `BackdropFilter`）；模糊只属于真正悬浮的层（控制岛、对话框、抽屉、顶栏、侧栏、搜索面板），玻璃是"浮起"的信号而非默认材质。
- 数字排版：统计数值、计数与时长等随数字变化的文本必须使用 `AppTextStyles.tabular`（等宽数字），禁止数字跳动。
- 按钮形态：核心交互操作采用优雅的药丸胶囊（`StadiumBorder`），主操作按钮聚光金搭配微光环境漫反射。
- 渐变用于影片背景、主舞台与玻璃边框折射，不堆叠无序渐变。

## 动效（2026 四合一空间流体动效体系）

- **舞台灯光视差转场（`PeekIndexedTransitionStack`）**：一级导航切换采用"灯光先行"编排——全局环境光先流转，旧页面立即向行进反方向滑出（14px）淡出，新页面延迟 100ms 节拍后从行进方向滑入（32px），伴随黑场显影遮罩（28% → 0%）与 `0.97 -> 1.0` 纵深归位，并通过 `PeekTabTransitionScope` 广播激活代数（`activationEpoch`）。禁用整页高斯模糊合焦（每帧全页重栅格化导致掉帧与边缘闪边）。
- **二维斜向错峰瀑布流编排（`PeekStaggeredGridItem`）**：媒体库、演员页、收藏页、作品集与横向内容轨卡片按二维斜向波浪（`row * 78ms + col * 52ms`）错峰触发弹簧上浮（`54px -> 0px`）、弹性缩放（`0.80 -> 1.025 -> 1.0`）与 3D 仰角翻转（`rotateX`）。定时器在 `addPostFrameCallback` 首帧布局完成后统一起跑，避免 `shrinkWrap` 同步布局吞噬错峰延迟；动画期间采用 `RepaintBoundary` 硬件合成，静止后自动卸载变换层以保持零滚动开销。
- **点击锚点空间容器形变路由（`PeekSpatialPageRoute` + `PeekMotionOrigin`）**：记录用户点击卡片/按钮的归一化屏幕坐标，详情页直接从点击源锚点处弹簧展开，返回时精准收缩回原卡片位置，底层页面联动后退景深与光学虚化。
- **灵动岛非对称流体拉伸指示器（`_LiquidRailIndicator`）**：侧边栏激活指示条采用快前沿（`Interval(0.0, 0.62)`）与慢后沿（`Interval(0.14, 1.0)`）非对称追赶，结合体积守恒挤压拉伸（Squash & Stretch）呈现液态水滴流动感。
- **微交互与无障碍降级**：卡片悬停支持 3D 透视倾斜与动态反光，按压态（`:active`）触发 `0.965` 物理微缩；`MediaQuery.disableAnimations == true` 或测试环境（`AppMotion.isTest`）下自动旁路所有非必要过渡动效。

## 组件准则

- 导航：图标与文字同时出现；选中态使用金色光轨、字重和表面色，不只依赖颜色
- 按钮：主按钮金色，次按钮描边/文字；加载时禁用并显示进度
- 输入：始终显示标签；错误紧邻字段并提供恢复方法；支持密码显示与系统自动填充
- 卡片：媒体卡固定宽高比，图片加载前预留空间；大量列表使用惰性网格
- 媒体状态：收藏使用心形图标，已观看使用勾选图标；批量模式增加明确选择圈和数量文字，不只改变卡片边框
- 工具栏：排序、筛选、密度和批量入口允许在窄屏自然换行；筛选数量与当前排序必须直接可见
- 横向内容轨：移动端直接滑动；≥640px 显示前后方向按钮，按钮必须反映真实可滚动状态
- 图片：加载态使用静止暗场帧，不使用闪烁骨架；失败态显示低对比度损坏图标，命中后仅做 Fast 淡入并遵循“减少动画”
- 图标：Flutter Material Rounded 作为当前统一图标族，同层级不混用填充与描边语义
- 焦点：所有键盘可交互控件显示 2px 靛蓝或聚光金焦点环

## 无障碍底线

- 正文对比度 ≥4.5:1，大文本和大型图标 ≥3:1
- 色彩状态同时提供图标和文字
- Tab 顺序与视觉顺序一致，Escape 可关闭对话框
- 图标按钮必须有 Tooltip/Semantics 标签
- 文本缩放到 150% 时不遮挡主要操作

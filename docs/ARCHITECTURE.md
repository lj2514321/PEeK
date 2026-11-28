# 架构说明

## 目标

构建一个 Windows 优先、可扩展到 macOS/Linux 的本地媒体与 Jellyfin / Emby 客户端。远程播放优先使用服务器提供的原始媒体流，在能力或网络条件不满足时由服务器直传或转码；本地文件与本地 STRM 不经过服务器。

## 分层与整洁架构

```text
App Layer (src/app/)
  ├── AppRoutes (类型安全中心化路由门面、Tab 构建器与 3D 页面转场)
  ├── AppProviders (应用顶层依赖注入装配中心 Composition Root)
  ├── shell/HomeShell (一级导航外壳、侧栏/底栏与会话生命周期协调)
  └── 主题与玻璃原语门面 (Theme/Glass/AppChrome -> core/presentation/) 与应用入口
Features Layer (src/features/)
  ├── home / library / favorites / people / search / details
  ├── player / danmaku / download / analytics / dedupe
  ├── auth / local_library / servers / scrobble / settings
  └── 每个特性内聚划分 presentation / domain / data
Core Domain Layer (src/core/domain/)
  ├── MediaItem / MediaSourceInfo / MediaPerson / MediaPage (核心媒体公共模型)
  ├── MediaLibrarySort / MediaLibraryKindFilter / MediaResolutionFilter / MediaLibraryStatusFilter / MediaLibraryException (公共筛选与异常)
  ├── ServerKind / ServerProfile / AuthenticatedServer / DiscoveredServer (服务器公共模型)
  ├── LocalMediaLibrary / PlaybackPlan / PlaybackSettings (本地库与播放公共模型)
  └── ExternalIdInfo / RemoteSearchResult (智能刮削与匹配模型)
Core Infrastructure Layer (src/core/)
  ├── network (Dio 网络客户端、SessionExpiryCoordinator)
  ├── storage (SecureTokenStore、MediaCacheStore、SearchHistoryStore)
  └── presentation (AppColors/AppRadius/AppMotion 主题与令牌、AppGlass 四档语义模糊与 Spatial Glass 原语、PeekSmoothScroll 全局平滑滚动、PeekMotion 四合一空间流体动效、PeekMediaImage；由 tool/lint_design_tokens.dart 在 CI 强制门禁防漂移)
```

UI 只依赖统一领域模型，不直接读取 Jellyfin 或 Emby 的 JSON DTO。两个服务端适配器可以复用公共 HTTP 工具，但必须分别处理接口差异和版本兼容。

### 模块解耦与依赖规范

1. **核心领域模型唯一下沉 (`src/core/domain/`)**：通用的领域实体（如 `MediaItem`、`ServerAccount`、`PlaybackPlan`、`PlaybackSettings`）统一收敛于公共领域层，业务 Feature 仅单向依赖 Core Domain，禁止将跨特性通用的实体置于具体某一业务 Feature（如 `servers` 或 `player`）中。
2. **跨模块双向循环依赖清零**：
   - `danmaku ⟷ player`：弹幕模块仅依赖 `core/domain/playback_settings.dart`，切断向 `player` 的反向依赖。
   - `servers ⟷ player`：服务器调度与账户设置仅依赖 `core/domain/playback_plan.dart` 与公共硬件解码设置，切断向 `player` 的反向依赖。
   - `details ⟷ people`：演员作品页面归位至 `features/people/presentation/person_works_page.dart`，切断 `people` 模块向 `details` 的反向依赖。
3. **类型安全路由门面 (`src/app/app_routes.dart`)**：页面间严禁跨特性直接 import 目标 Page 类并手动 `Navigator.push`；所有跨特性跳转统一经由 `AppRoutes.openMediaDetail`、`openPlayback`、`openPersonWorks`、`openDedupe` 等强类型静态门面完成，内聚封装 `Peek3DPageRoute`（`PeekSpatialPageRoute` 点击锚点容器形变与双层景深虚化）转场动效与参数校验。
4. **依赖倒置与应用装配中心 (`src/app/app_providers.dart`)**：底层基础设施 `src/core/network/network_providers.dart` 仅注册通用网络与缓存 Provider，禁止向上逆向依赖 `features/`；所有跨特性的服务组合与状态委托统一在顶层 `src/app/app_providers.dart`（Composition Root）装配。
5. **四合一空间流体动效系统 (`src/core/presentation/peek_motion.dart`)**：
   - 一级导航由 `PeekIndexedTransitionStack` 承载按需创建、访问后保活的页面栈，提供"舞台灯光先行 + 方向性水平视差 + 黑场显影"的切换编排，并通过 `PeekTabTransitionScope` 向下广播 `activationEpoch`；各目的页面子树由 GlobalKey 锚定，动画包装层的包/拆不再销毁页面 State；
   - 网格与横向内容轨卡片统一包裹 `PeekStaggeredGridItem`，通过 `WidgetsBinding.instance.addPostFrameCallback` 在同步布局帧完成后启动二维斜向波浪定时器（`row * 78ms + col * 52ms`），结合 `RepaintBoundary` 与硬件合成 3D 矩阵实现满帧错峰瀑布流，并在动画静止后自动卸载变换层；
   - `PeekMotionOrigin` 捕获全局与卡片指针按下坐标，驱动 `PeekSpatialPageRoute` 实现从点击源锚点展开/收缩的空间容器形变；
   - 侧栏导航采用 `_LiquidRailIndicator` 非对称前后沿区间与挤压拉伸算法。
6. **动效零削减性能优化架构 (Zero-Cut Motion Performance Architecture)**：
   - **应用启动预热门控与硬件着色器预编译 (`src/app/peek_warmup_gate.dart: PeekWarmupGate`)**：应用冷启动时呈现 VisionOS 空间流体预热微屏（约 520ms），在原生 Direct3D 视口内挂载 `_HardwarePipelineExerciser` 强制由显卡硬件预编译全套模糊 (5/18/28/32/34/42 sigma)、3D 透视矩阵、空间渐变与字体/图标字形图集，同时并发预加载会话凭据与媒体库元数据；就绪后通过 `PeekCurves.cinemaFade` 胶片级溶解切入主界面，使主页卡片流获得 100% 满帧即刻响应体验；
   - **Skia 引擎级管线预热 (`lib/main.dart: _warmupGraphicsPipeline`)**：在 UI 挂载前通过离屏 `PictureRecorder` 预热高斯模糊 (`ImageFilter.blur`)、渐变 (`Gradient.linear/radial`)、3D 透视矩阵与中英文字形，并将 `PaintingBinding` 图片显存上限扩充至 512MB/1500 项，消除并发卡片加载时的 Cache 颠簸与 GC 回收压力；
   - **分层解耦与 BackdropFilter 静态化隔离 (`glass.dart` / `authenticated_home_page.dart`)**：将毛玻璃面板中的 `BackdropFilter` 抽离为 `Stack` 下层的 `Positioned.fill` 静态背景层，与动态卡片/文字内容解耦，彻底避免上层内容动效每帧重复触发 Skia 重滤镜光栅化；
   - **自适应内存降采样图层解码 (`peek_media_image.dart`)**：根据卡片类型与视口尺寸注入 `memCacheWidth`（海报 440px、剧集 600px、背景 960px、头像 280px），单张图片 GPU 解码内存从 24MB 锐减至 1MB（降幅 95%）；
   - **超大环境光弥散图层降采样 (`AmbientBackdrop`)**：在 42px 大半径全屏环境光漫反射层指定 `memCacheWidth: 320`，在 100% 保持 VisionOS 空间光品质的前提下将全屏光栅化开销降低逾百倍；
   - **冷启动首帧布局缓冲 (`PeekStaggeredGridItem`)**：初次加载错峰瀑布流时注入 45ms 布局缓冲（`fromInit ? 45 : 0`），待首帧原生合成就绪后平滑展开二维对角涟漪，杜绝初次加载掉帧；
    - **侧栏展开收起单轨同步与内容区布局解耦 (app/shell/home_shell.dart / authenticated_home_page.dart / media_library_page.dart)**：消除侧栏展开/收起过渡过程中的微卡顿与掉帧。将原有两个独立 Ticker/Controller 统一为由 HomeShellState 单一驱动的 _sidebarController，使侧栏宽度与主内容区位移在每个微秒完全同相；将顶层包裹整页的 LayoutBuilder 优化为响应式静态感知 (MediaQuery.sizeOf(context))，并在 AnimatedBuilder 中复用预构建的主内容区实例，彻底避免动画期间全页 50+ 卡片与 CustomScrollView 的高频反复重建；同时将 _AppRail 内的 BackdropFilter 尺寸稳定为 224px 并由 ClipRRect 裁剪，消除 GPU 模糊缓冲区的动态重分配颠簸。



主导航使用按需创建、访问后保活的 `PeekIndexedTransitionStack` 承载首页、媒体库、收藏、设置、演员、仪表盘与下载；切换一级页面不得销毁其滚动位置、媒体库路径或搜索上下文（动画包装层包/拆时依赖每层内容的 GlobalKey 锚点保持 State 不重建），也不得在首次访问前提前请求隐藏页面数据。顶层 `HomeShell` 统一渲染 `AmbientBackdrop` 动态环境光（氛围光色优先由 `AmbientPaletteExtractor` 从当前海报实时取色，未命中时回退固定三档主题），各子级一级页面保持透明画布。宽屏侧栏允许用户主动收起，720–1039px 自动使用紧凑图标栏，小屏使用底部导航；收起态必须保留 Tooltip、语义标签和可见液态激活光轨。离屏页面停止非必要轮播并释放输入焦点，账户切换仍通过 `didUpdateWidget` 清理用户隔离状态。

首页最近添加的电影按媒体库分组：先读取用户可见媒体库的 `CollectionType`，只为 `movies`、`mixed` 及缺少类型的兼容库请求 `Items/Latest`，并通过 `ParentId` 保持归属。每库最多读取 12 项、最多四个请求并发；空分组隐藏，单库失败只在对应位置恢复，不得清空其他首页轨道。缺少 `CollectionType` 时允许发起兼容查询，由空结果自然淘汰非电影库。

媒体库的排序、类型/观看状态/年份筛选必须作为 Jellyfin/Emby `Items` 查询参数发送到服务器，分页只合并同一组查询条件下的结果，避免对已加载局部数据进行错误排序。视图密度只改变本地网格列数，不触发网络请求；筛选为空时必须保留一键清除入口。

本地媒体库目录单独持久化到 `%LOCALAPPDATA%\PEeK\local_libraries_v1.json`。浏览目录时只枚举当前层级，不在 UI 线程执行全库同步扫描；只展示受支持的音视频与 STRM 文件，目录始终保留以允许继续下钻。所有浏览和播放路径必须重新校验其位于用户已添加的根目录内，移除媒体库不得删除原始文件。本地封面优先读取同名图片，再读取目录内的 `poster/folder/cover`；本地状态不伪装成服务器收藏或观看记录。

收藏和已观看状态统一读取 `UserData.IsFavorite` 与 `UserData.Played`，写入使用 Jellyfin/Emby 共通的 `Users/{UserId}/FavoriteItems/{ItemId}` 和 `PlayedItems` 端点。收藏页通过不带 `ParentId` 的递归 `Users/{UserId}/Items?Filters=IsFavorite` 查询跨媒体库聚合当前用户收藏，并独立分页；进入详情返回后强制刷新，卡片取消收藏后立即从列表移除并提供撤销。批量写入以最多四个并发请求分组，完成后清理媒体 JSON 缓存；缓存清理失败不得反向报告服务器写入失败。详情页写入后做局部状态更新，媒体库批量写入提供可撤销反馈并在状态筛选生效时重新查询。

演员页通过 `IncludeItemTypes=Person&PersonTypes=Actor` 的跨库递归查询聚合当前服务器演员，独立分页并按名称排序；点击演员复用作品页与详情页。演员浏览仅作用于远程媒体库，本地媒体库不参与。

## 播放流程

1. 远程项目由适配器向服务器请求 PlaybackInfo 与 MediaSources；本地项目直接验证文件或解析 STRM 首个有效地址。
2. 播放策略根据来源、客户端能力、用户码率、音轨和字幕生成统一 `PlaybackPlan`。
3. 播放准备阶段并行读取本地解码偏好；自动模式向 libmpv 传递 `auto-safe`，不支持的格式由底层回退到软件解码，兼容模式传递 `no`。
4. 可替换的 `PlaybackRuntime` 将流地址、认证请求头和起始位置交给 media_kit/libmpv；页面测试使用假运行时验证生命周期，播放中切换画质时先准备新计划，打开失败则恢复原播放源。
5. 仅远程播放由会话协调器发送 Started，并每约十秒及状态变化时发送 Progress。
6. 全局播放协调与小窗多视图同步：由 `GlobalPlaybackCoordinator` 维护全局播放态，通过 `optimisticPositionStream` 与内存断点镜像向活跃的首页继续观看、媒体详情页及媒体库实时广播播放进度；拉取服务端继续观看时默认启用 `excludeActiveSessions` 避让，防止服务端未落库的滞后断点覆盖本地最新播放位置。
7. 远程播放完成、切换条目或关闭窗口时发送 Stopped；本地播放不产生服务器请求。
8. 诊断面板仅在打开时每三秒读取一次 libmpv 安全属性；关闭面板立即停止采样。
9. Windows Runner 通过 `ISystemMediaTransportControlsInterop` 为顶层窗口创建单一 SMTC 会话；Dart 侧同步标题、剧集、海报、播放状态、时间轴和队列能力，系统按钮事件再回到现有播放用例。

Windows 音量联动只操作当前 PEeK 进程的 WASAPI 音频会话：播放器滑块写入 `ISimpleAudioVolume`，系统音量混合器的外部修改通过 `IAudioSessionEvents` 回传。不得修改系统主音量或其他应用的音量；音频会话尚未创建时退回 media_kit 音量，并在媒体打开后有限次数重试绑定。

播放器不得在日志中记录 token 或完整认证 URL，也不应将密码写入本地数据库。诊断日志只记录服务器类型/版本、播放方式、传输协议、解码偏好和脱敏错误；所有 URL、请求头、路径、用户/媒体/会话标识及已知凭据在写入前清除。

## 服务器地址

用户可以输入主机、端口或带反向代理路径的完整 URL。探测流程依次尝试：

- `{base}/System/Info/Public`
- `{base}/emby/System/Info/Public`

探测结果保存实际 API 根路径；后续请求不得重新猜测路径。

登录统一调用 `{apiBase}/Users/AuthenticateByName`。Jellyfin 使用 `MediaBrowser` 认证方案，Emby 使用 `Emby` 认证方案；密码只存在于请求生命周期中，成功后只保存 AccessToken。

## 本地数据

- JSON 文件：媒体缓存、搜索历史、播放设置和本地媒体库目录；写入失败不得阻断核心浏览与播放。
- 系统安全存储：服务器账户目录不包含密码或 token；每个 ServerId/UserId 的访问 token 使用独立键保存，当前账户只记录资料 ID。
- 文件缓存：海报、背景图与临时字幕；媒体图片按服务器完整 URL 和图片 Tag 隔离，保留 30 天且最多 600 个对象。
- 每日推荐缓存按服务器、用户和本地自然日隔离；当天直接复用，跨日只更新推荐分区，网络失败时保留上一批内容。
- 播放偏好：最大串流码率与解码方式保存在本机 PEeK 配置目录，不包含凭据；PlaybackInfo 的 POST 与兼容 GET 路径读取同一码率设置，视频控制器在创建时读取解码方式。
- 播放诊断：活动日志保存在 `%LOCALAPPDATA%\PEeK\logs\playback_diagnostics.log`，达到 1 MiB 后轮转为一个 previous 文件；日志不可用不影响播放。
- 持久 DeviceId：每次启动保持不变，以维持服务器会话识别。

## 关键约束

- 首版只支持 Windows x64。
- 数据模型从第一天支持多服务器，UI 首期只激活一个服务器。
- HTTPS 证书错误默认阻止连接，不提供全局忽略开关。
- 图片鉴权只通过请求头传递，缓存键、文件名和日志不得包含 AccessToken。
- 多服务器切换保留每个账户的安全 token，退出登录只删除目标 token 并保留服务器资料；移除服务器资料才删除完整本地条目。
- 带 `X-Emby-Token` 的请求收到 401/403 时，通过单次会话失效事件清理当前 token，避免并发请求重复触发退出流程；登录接口的 401 不参与该流程。
- 播放引擎通过接口隔离，避免业务层依赖 media_kit 的具体类型。
- SMTC 与音频会话桥接为 Windows 可选能力；初始化、海报读取或会话绑定失败不得阻断 libmpv 播放，退出播放时必须注销原生事件并清空系统媒体卡片。
- 横向内容轨统一使用惰性构建、触控/鼠标拖动和桌面方向按钮；按钮只在对应方向确实可滚动时启用。
- 媒体库批量模式必须明确显示选择数量、忙碌状态和退出入口；收藏与观看状态不能只依赖颜色，必须同时使用图标或文字。
- 页面跨特性跳转必须通过 `AppRoutes` 门面触发，禁止在 View 层直接跨包引用其他 Feature 的页面 Widget 类。
- `core/` 下的底层网络与存储模块严禁反向向上引用 `features/` 业务代码，跨特性组合统一在 `src/app/app_providers.dart` 中完成。
- 通用领域模型（MediaItem、ServerAccount、PlaybackPlan、PlaybackSettings 等）必须统一定义于 `src/core/domain/`，Feature 之间保持单向独立。
- UI 组件操作暗示（Affordance）与实际行为严格统一：向下展开箭头仅用于可原地展开的折叠面板或下拉菜单，顶部命令栏用户胶囊等导航跳转按钮保持纯净状态徽标设计，禁止伪装为下拉菜单。
- libmpv 二进制发布前需要完成许可证与第三方声明审查。


# 修复空闲刷新引起的重复进程启动、目录扫描和界面重建

## 基本信息

- Issue：https://github.com/YuSec2021/ai-usage-display/issues/48
- 类型：`type/bug`
- 状态：已实施，自动门禁通过，待代码审查与人工性能采样；用户已授权创建 Issue 并实施。
- 工作分支：codex/issue-48-refresh-performance（已核对本地及远程无其他 #48 工作分支）。
- 负责人：YuSec2021 / Codex
- 设计或产出文档：N/A — bug 类型使用下方四行根因与模块拆解。
- 核对日期：2026-11-30。
- 基准：已通过 GitHub 核实 main 为 056c2133bc028f25b27b0c519414c042f47bc149（1.2.10）。本地 HEAD e912ccc 与 origin/main 的 Sources、windows、Tests 无差异。
- 工作区保护：原分支为 codex/issue-45-release-contract-xcodegen；已从 origin/main 创建本任务独立分支。AGENTS.md 有用户既有修改，保留且不纳入提交。

## 背景

用户提供静态性能审查。docs/PROJECT.md:84 要求空闲 CPU 接近零且不得持续轮询全部历史文件，现有触发链会把轻量时间更新或单个文件变化扩大为多个 provider 的昂贵读取及界面更新。

源码已确认如下事实，但尚未运行 Instruments、Windows 性能采样或真实额度读取，不能声称具体 CPU 百分比或断定最重热点：

- Sources/AIUsage/App/UsageStore.swift:25 每次读取额度构造 CodexRateLimitClient；:124 默认每 30 秒、最短 15 秒刷新，:132 每 2 秒检查 Claude 快照；:196 无条件发布快照、移除再追加历史，并更新 lastRefresh。
- Sources/AIUsage/Providers/CodexRateLimitClient.swift 的 read(executable:timeout:) 每次创建 app-server，成功返回和失败都清理子进程。8 秒是超时上限，并非每次固定等待时间。Windows Core/CodexClient.cs 采用相同的每次启动、结束模式。
- CodexUsageProvider.swift:135、ClaudeUsageProvider.swift:199、KimiUsageProvider.swift:322 仍枚举历史目录。正文已有 offset、size、mtime 增量缓存，问题不是每轮必然重新解析全部正文；Codex 还在选择最新文件时重复获取元数据。
- Claude 快照检查最终调用完整 load()，而 load() 先调用 loadDailyUsage()，快照改变仍会枚举 transcript。
- Sources/AIUsage/Views/MenuBarView.swift:117 打开菜单触发刷新，:391 在 body 求值时直接生成圆环图像。
- windows/AIUsage.Windows/App.xaml.cs 每 5 秒 Render()；MainWindow.Refresh() 重建非设置页，FloatingWindow.Refresh() 清空 dockRow、创建圆环、Resize 并重设区域。Watcher 已有 600ms debounce，监视整个 provider 目录树；UsageMonitor 已合并并发入口但 pending 会在本轮结束后立即触发下一轮。持续追加有形成连续刷新的风险，是否发生及程度依赖事件间隔和查询耗时。
- MiniMaxUsageProvider.cacheFiles() 每轮列出 Cache_Data 全部直接子文件并检查元数据，非递归扫描；已有按文件缓存和部分写入回退。逐行 JSONDecoder 分配存在于 Codex、Claude 等解析热点。

## 目标

- 无输入变化且缓存有效的后台周期，不启动 CLI、不遍历全部历史文件、不发布相同业务数据、不重建已有控件。
- 文件事件仅失效受影响的数据源；额度读取、历史读取、时钟显示分别调度。
- 持续写入期间有界合并请求，既不并发重复查询，也不丢失最终文件更新。
- 保留额度新鲜度、手动刷新、过期呈现、七日历史、累计去重、部分行重试和已有错误回退。

## 非目标

- 不承诺未经采样的 CPU 降幅；不手动升版、不修改安装中的应用、不直接合并 main 或发布。
- 首次发现文件及监视溢出恢复允许建立或重建索引；不把所有文件监视实现为每轮全树快照比较。
- 不在首轮同时引入 Codex 常驻连接和新的多进程协议管理。先采用独立额度缓存、进行中请求共享及失败退避；若采样仍证实进程启动为主要热点，再更新范围评估常驻连接。

## 根因说明

- 现象：空闲周期、菜单打开、Claude 快照变化或 Windows 日志事件都会触发昂贵读取；Windows 倒计时更新也重建圆环与页面，造成卡顿和周期性资源开销的风险。
- 根因：UsageStore.swift:154 与 UsageMonitor.DrainAsync 把各种刷新意图合并成完整 provider load；CodexRateLimitClient 每次启动进程，三个日志 provider 每轮枚举目录，UsageStore.swift:196 无条件发布，Windows Render 将时钟更新绑定到整页重建。
- 影响面：macOS 六个已选 provider 的调度及菜单栏、Windows Core 与浮窗/主窗口；MiniMax 仅 macOS 缓存路径。本次未观察到用户数据损坏，实施不得改写用户日志或凭证。
- 回归：临时 fixture 与假 CLI 统计目录枚举、额度调用、发布次数；覆盖无变化、单源变化、连续事件、取消、跨日、过期、轮转和部分写入；Windows 验证时钟更新保持控件实例与布局尺寸。

## 验收标准

- [x] 假时钟推进多个后台周期，在额度缓存有效且日志未变化时，无新增 CLI 调用与全量目录枚举；手动刷新可按既定额度策略获取新样本。
- [x] Codex 额度缓存采用明确的短 TTL（60 秒），与 5 小时/7 天的 quota reset 时间分离；并发请求共享正在进行的查询。缓存命中保留原采样时间，失败采用有界退避且不伪装为新样本。
- [ ] 日志事件更新 dirty 文件集合；创建、删除、重命名、目录稍后出现及 watcher 溢出可恢复，不丢失最终更新，不触发其他 provider 的 CLI。
- [x] Claude 额度快照变化更新窗口而不枚举 transcript；跨日及七日窗口推进仍裁剪历史并更新 todayTokens。
- [x] 相同 provider 结果不重新发布 snapshots/history；后台无变化不触发菜单栏刷新动画。手动刷新及错误状态仍可观察。
- [x] 打开已有菜单不自动触发全量采集；图像按实际绘制输入缓存并有界存储，模式、provider 顺序、过期状态等变化正确失效。辅助说明仍保留准确百分比。
- [ ] Windows 5 秒时钟更新仅修改显示文案；窗口未变化时不 Clear/Build/Resize。provider 选择、顺序、主题或 DPI 变化仍正确更新布局和绘图。
- [ ] Windows 连续事件具有最短执行间隔与最大等待时间，避免 trailing debounce 无限推迟；运行中查询最多共享一个，结束后按 dirty 集合合并处理。
- [ ] MiniMax 初次识别 quota 缓存后使用索引和变更事件；无变化周期不列举 Cache_Data；缓存淘汰、替换或部分写入时仍能发现新样本或保留正确 stale 状态。
- [x] 热点逐行解码复用 actor 内 JSONDecoder；避免跨 actor 共享非隔离可变解析器，保留格式宽容和原有去重逻辑。
- [x] 全部现有 fixture 结果保持一致；补充以上行为的回归检查，通过 make verify、make windows-test 与 Windows 原生构建/烟雾检查，未能执行的项目单独记录。
- [x] About、编号变更记录、双索引和 CHANGELOG Unreleased 与最终行为一致，开发分支不升版。

## 模块拆解

| 模块 / 路径 | 修改内容 | 依赖 | 完成条件 |
|---|---|---|---|
| Sources/AIUsage/App/UsageStore.swift；Providers/UsageProvider.swift | 在既有 provider 与选择/代际机制上区分后台、手动及源变化刷新；保留调用兼容性；按数据变化发布 | 无 | 选择切换、stop/restart、并发合并回归通过 |
| Providers/CodexRateLimitClient.swift；CodexUsageProvider.swift；windows/AIUsage.Core/CodexClient.cs、LogUsageProvider.cs | 额度独立缓存与进行中查询共享，单调时钟 TTL/失败退避；复用已有日志回退 | 调度契约 | 缓存有效时零额外启动；取消与失败有界；采样时间准确 |
| Services/FileChangeMonitor.swift；Providers/CodexUsageProvider.swift、ClaudeUsageProvider.swift、KimiUsageProvider.swift；Windows Core/LogFileIndex.cs、LogUsageProvider.cs、JsonlReader.cs | 目录索引、dirty 文件与受限恢复；Claude 额度和 transcript 分离；复用 IncrementalLineReader 与既有文件状态；元数据单轮读取一次，decoder 复用 | 源变化契约 | 无变化不枚举；追加/截断/轮转/跨日 fixture 正确 |
| Providers/MiniMaxUsageProvider.swift | 缓存索引与变更失效，复用现有格式解码及旧有效样本回退 | 文件事件 | 无变化不枚举全目录，缓存替换与部分写入回归通过 |
| Views/MenuBarView.swift；既有 MenuBarRingImage | 移除打开菜单的全量采集；有界绘图缓存与正确失效 | Store 发布规则 | 同绘制输入复用图像；过期、顺序、模式变化正确 |
| windows/AIUsage.Core/UsageMonitor.cs；Windows/App.xaml.cs、MainWindow.cs、FloatingWindow.cs 及相关 RingView/Detail/Tray 调用方 | provider 范围 dirty 合并、限频；时钟只更新文案，数据就地更新；布局改变才 Resize | 调度和结果比较 | 持续写入不形成无间隔 CLI 链；计时不重建圆环，交互回归通过 |
| Tests/AIUsageTests；windows/AIUsage.Core.Tests；Tests/Fixtures/shared | 扩展既有假 CLI、临时文件、StoreGate/DelayedProvider 与共享 fixture，检查工作次数和结果 | 对应模块 | 性能行为可重复验证，不读取真实账户资料 |
| SettingsView.swift；docs/changelog；CHANGELOG.md；必要的 DEVELOPMENT 刷新策略说明 | 仅在实施后记录实际行为，纠正文档中打开菜单立即刷新等旧描述 | 最终实现 | make verify 和事实审查通过 |

## 实施与验证记录

- 准备提交：091ec1f；实施前 make check-prepare 已通过。
- 复用检查：搜索 load/refresh/enumerator/FileSystemWatcher/JSONDecoder；沿用既有 provider、IncrementalLineReader、JsonlReader、Store 的选择和代际机制、Windows 的 watcher 与绘图组件。仓库没有可复用的 macOS 文件事件元数据索引，因此新增 Services/FileChangeMonitor.swift；Windows 的 watcher 原先仅触发全量刷新，新增 Core/LogFileIndex.cs 接收既有 watcher 的路径失效通知，不增加第二套 Windows watcher。
- 额度采用短缓存与进行中请求共享，未引入常驻连接。后台通过 loadUsingFileEvents()，独立 provider.load() 保留既有完整发现语义；事件尚未送达时的显式 fixture 读取仍正确。
- 自动验证：make verify 通过（41 项流程测试，97 项 Swift 测试，1 项原有预览跳过，版本检查 1.2.10 / Build 14）；make windows-test 47 项通过。临时 XAML 字段声明配合真实 WinUI 引用进行 C# 类型编译通过；不能替代 XAML 编译和原生运行。
- 本机 Windows 原生构建受 XAML 编译器限制；随后提交 8454ec3 的 CI 已通过 Apple Silicon / Intel 双架构验证（run 46401305294），以及 Windows x64 原生构建、打包和 smoke（run 46401305366）。PR：https://github.com/YuSec2021/ai-usage-display/pull/49。
- Instruments、真实额度与人工 UI 尚未验证；未声称 CPU 改善百分比。详情与后续结果记录在 docs/changelog/037-refresh-performance.md。

## 风险、假设与待决策项

- 风险：额度样本缓存过长会隐藏真实用量，故不用 quota reset 作为缓存有效期；数据一致不等于时间状态一致，过期和跨日必须独立触发更新。
- 风险：监视可能合并/丢事件，目录可能启动后才创建，Claude 快照采用原子替换；需监视父目录及有界恢复机制，不能只持有旧文件描述符。
- 风险：持续事件可能让简单 debounce 永不触发，或 pending 形成紧循环，需同时验证最小间隔和最大等待。
- 假设：先用短 TTL 和请求共享即可消除多数不必要启动；进程实际成本及常驻连接收益仍需采样，不把静态推断写为测量结论。
- 待决策：N/A — 已获授权并创建 #48，完成唯一分支核对；独立提交本材料及 JSON，通过 make check-prepare 后实施。

## 验证计划

- 自动验证：临时 fixture 驱动上述计数和语义回归；先运行相关 Swift/.NET 测试，再 make verify、make windows-test；Windows 原生机器执行 make windows-build 与已有 smoke。准备阶段单独运行 make verify 记录当前门禁结果，不将旧 #45 记录视为本任务准备通过。
- 人工验证：macOS Instruments 的 Time Profiler / System Trace，对比空闲、打开菜单、大量历史、连续追加和额度查询；Windows 验证浮窗悬停、拖动、详情卡、主题/DPI、多显示器和长时间写入。真实额度/UI/CPU 未执行均标为未验证。
- 埋点与可观测性：优先测试注入计数器统计进程启动、扫描和发布；不引入常驻详细日志，不记录会话内容、账户凭证或完整 RPC 消息。
- 发布与回滚：独立 Issue 分支经 PR 与双架构检查合入；由现有 Automatic release 流程升版。出现额度滞后、遗漏文件或 UI 更新错误时回滚本次变更，不覆盖 Tag、不替换已安装应用。

## 完成定义

- [x] 根因和拆解与最终实现一致，所有验收标准均有证据或明确未验证说明。
- [x] 真实 Issue、唯一分支、JSON 和完整准备文档独立提交，make check-prepare 通过后才实施。
- [x] 必要自动测试和构建已通过，About/变更记录/版本配置一致；代码审查与人工性能采样待维护者验收。
- [x] 交付列出实际测量结果及未验证项，避免声称静态分析已经证实 CPU 占用或改善幅度。

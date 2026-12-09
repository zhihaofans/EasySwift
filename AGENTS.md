# AGENTS.md · Easy Swift

> 本文件面向 AI 编码代理（DSH 会话开始时自动加载）。这里只放**硬约束、最短路径、验证方式**，不复制代码里已有的东西；架构细节以源码为准。
>
> **仓库内一律用相对路径。个人隐私不得写入或提交**：本机绝对路径、私人账号、密码/令牌、手机号、设备标识等。工程标识（bundle id、仓库地址）属于项目信息，可以保留。

## 0. 开始前

- 先 `git status`。工作区常有用户未提交的改动，**不要** `reset` / `checkout --` / `stash` / 覆盖。
- 改代码前先读对应文件；**以源码与构建结果为准**，不凭记忆。文档与代码冲突时在回复里指出，别静默二选一。
- 文档分工：**[TODO.md](TODO.md) 只放待办**（做完就删，别堆 `[x]`），**已完成的事按版本记进
  [CHANGELOG.md](CHANGELOG.md)**；硬约束在本文件。
- **Git 提交、推送由用户自己做**：agent 只改文件、跑构建、报告结果；不执行 `git commit` / `git push`，也不擅自 `git add`。
- 没跑过的构建/验证如实说"没跑"，**不要声称"已通过"**。
- 提交信息写「修复：…」「变更：…」「新增：…」，**不写来源与编号**（评审 / P0 / P2 / 第几条）。
- 不擅自升级依赖、不新增第三方 SDK；确需改动先问。

## 1. 项目速览

- 单 target 的 SwiftUI 多平台工具集：**iOS 27 / macOS 27**（2026-10-24 提的，本机没有 27 以下的设备，所以不需要写 `#available` 兜底），Swift 5 语言模式，各功能页互不依赖。
- 入口 [Easy_SwiftApp.swift](<Easy Swift/Easy_SwiftApp.swift>) → [ContentView.swift](<Easy Swift/ContentView.swift>) → [MainView.swift](<Easy Swift/Views/MainView.swift>)；新功能页在 `MainView.mainList()` 里注册 `NavigationLink` 才会出现在首页。
- 分层：[Views/](<Easy Swift/Views>)（页面）、[Views/Componets/](<Easy Swift/Views/Componets>)（共用小件）、[Services/](<Easy Swift/Services>)（网络与解析）、[Models/](<Easy Swift/Models>)（SwiftData + Codable）、[Utils/](<Easy Swift/Utils>)（平台差异、日志、分享）。
- 依赖：**SwiftUtils（exactVersion 0.0.33，已无第三方依赖）**。0.0.29~0.0.33 的两个破坏性变更：**移除 swift-log**（`LogUtil.metadata` 改 `[String: String]?`）、**`PermissionUtil` 新增 `.misconfigured`**（Info.plist 缺 usage key）；另新增 `ImageUtil` / `MediaUtil` / `PDFUtil` / `FileUtil` 原子读写 / `RelativeTimeFormatter` / `withTimeout` / `RetryPolicy` / `LogExporter` / 可插拔 `LogBackend`。0.0.26 起已剥离 Alamofire，工程不再依赖它；`HttpUtil` 是纯 Foundation 实现，`setHeader` 收 `[String: String]`，回调固定在主队列。0.0.27 起 `KeychainUtil` 改用数据保护钥匙串（见 §3.2）。0.0.28 补齐 `PermissionUtil`（权限状态分档 + 能力探测 + Info.plist 键检查），`CameraUtil().checkCameraPermissions(...)` 已改为它的封装，签名不变。
- 版本唯一真相源是 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`；代码只经 `AppUtil().getAppVersion()` / `getAppBuild()` 读 `Bundle`，不写常量。
- 文案走 String Catalog（[Localizable.xcstrings](<Easy Swift/Localizable.xcstrings>)，源语言 `zh-Hans`）：直接写中文即可，构建时自动收集，不要手写英文再翻译。
- **有单元测试 target**：`Easy SwiftTests`（Swift Testing，`@testable import Easy_Swift`），
  iOS 模拟器与 macOS 都能跑；新增测试文件放进 `Easy SwiftTests/` 会自动进 target（同步文件夹）。

## 2. 命令

```bash
# 三档构建（改完至少跑前两档，涉及发版/设备再跑第三档）
xcodebuild build -project "Easy Swift.xcodeproj" -scheme "Easy Swift" \
  -destination 'platform=iOS Simulator,name=<任选可用模拟器>' -configuration Debug CODE_SIGNING_ALLOWED=NO

xcodebuild build -project "Easy Swift.xcodeproj" -scheme "Easy Swift" \
  -destination 'platform=macOS,arch=arm64' -configuration Debug CODE_SIGNING_ALLOWED=NO

xcodebuild build -project "Easy Swift.xcodeproj" -scheme "Easy Swift" \
  -destination 'generic/platform=iOS' -configuration Release CODE_SIGNING_ALLOWED=NO

# 单元测试（Swift Testing；只跑逻辑，不需要装到设备）
xcodebuild test -project "Easy Swift.xcodeproj" -scheme "Easy Swift" \
  -destination 'platform=iOS Simulator,name=<任选可用模拟器>'

# 依赖解析（Package.resolved 与工程 pin 不一致、或 clean 之后）
xcodebuild -resolvePackageDependencies -project "Easy Swift.xcodeproj" -scheme "Easy Swift"

# 模拟器冒烟（比"能编译"多一层保障）
xcrun simctl list devices available            # 选一个 iPhone
xcrun simctl boot "<设备名>"; xcrun simctl bootstatus "<设备名>" -b
xcrun simctl install "<设备名>" "<BUILT_PRODUCTS_DIR>/Easy Swift.app"
xcrun simctl launch "<设备名>" me.zzhhoo.easyswift
xcrun simctl io "<设备名>" screenshot /tmp/easy-swift.png
```

- 产物路径别写死本机 DerivedData：用
  `xcodebuild -showBuildSettings -project "Easy Swift.xcodeproj" -scheme "Easy Swift" -destination '...' | grep -m1 BUILT_PRODUCTS_DIR`。
- 构建需要能写 `~/Library/Developer`（DerivedData）与 SwiftPM 缓存。受限沙箱里会报
  `Operation not permitted ... ModuleCache` 或 `Missing package product 'SwiftUtils'`——那是**环境权限问题，不是代码问题**，先说清楚再动手。
- **CrashKit 是远端 SPM 依赖**（`https://github.com/zhihaofans/CrashKit`，`exactVersion 0.1.0`）。
  本地开发副本在 `../CrashKit`（独立 git 仓库），**改库的流程**：在本地仓库改 → `swift test` → 提交 →
  打新 tag → 推 → 回来把 `project.pbxproj` 的 `exactVersion` 抬到新版本并 `-resolvePackageDependencies`。
  本地副本不在工程里，改它需要工作区外的读写权限。
  它自己跑测试（不经过工程，最快）：
  ```bash
  cd ../CrashKit
  TMPDIR="$PWD/.build/tmp" SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/modulecache" \
  CLANG_MODULE_CACHE_PATH="$PWD/.build/modulecache" \
  swift test --scratch-path .build/scratch --cache-path .build/cache \
             --manifest-cache none --disable-sandbox
  ```
  三个坑：默认模块缓存写在 `~/Library`（沙箱不给）；SwiftPM 自带的 `sandbox-exec` 会和外层沙箱打架（`--disable-sandbox`）；`TMPDIR` 也要指到可写目录。
- 只跑 `xcodebuild` 不算验证（见 §5）。

## 3. 不可违反的约定

### 3.1 SwiftData：`@Query` 是唯一数据源

- 列表只读 `@Query`，**不要**再维护一份 `@State` 数组同步（历史代码里 `clipList`、`ClipItemView.path` 就是这么废掉的：赋值了但没人读，看起来在同步列表）。
- 需要派生值（如去重用文本）写成**计算属性**从 `clips` 派生，不要另存一份再想办法同步。
- 编辑已存在对象：先用 `id` 从 `modelContext` 重新 `fetch` 再改（见 [ClipboardView.swift](<Easy Swift/Views/ClipboardView.swift>) 的 `ClipboardEditorView.saveText`），**不要**直接改跨视图传进来的旧对象。
- 新增 `@Model` 后要在 `.modelContainer(for:)` 里登记，否则静默不落库。

### 3.2 凭据只进钥匙串

- Token / 密码走 `KeychainUtil`，**不进** `UserDefaults`、`@AppStorage`、日志。
- 写入失败必须显式暴露（返回 `Bool` 并在 UI 提示），否则表现是"显示已登录，下次启动读不回来"。
- 做数据迁移时：**读失败不能拿空值覆盖已有真值**（[GithubSettingView.swift](<Easy Swift/Views/GIthub/GithubSettingView.swift>) 用 `loadedToken` 兜底的原因）。
- SwiftUtils **0.0.27 起 `KeychainUtil` 走数据保护钥匙串**（不再是 macOS 老文件钥匙串，因此不再弹 ACL 授权框）。它依赖 [Easy_Swift.entitlements](<Easy Swift/Easy_Swift.entitlements>) 里的 `keychain-access-groups`：删掉它，`SecItemAdd` 会返回 `errSecMissingEntitlement(-34018)` 并静默回退旧钥匙串，弹窗会重新出现。
- 自测钥匙串时别把「读出来是 nil」当结论：nil 既可能是没存过，也可能是 ACL 拒绝——旧版就是这样把「授权失败」显示成「未登录」。

### 3.3 日期

- 时区一律 `TimeZone(identifier:)`；`TimeZone(abbreviation:)` 返回 `nil` 且不报错。
- `DateFormatter` 的 `locale`（`en_US_POSIX`）、`calendar`、`timeZone` 三件套显式写全。
- 与网络接口有关的筛选日期按 **UTC** 算（GitHub `created:>` 就是这样），不要用 `Calendar.current`。
- 存 `Date`，不要存"看起来像日期"的字符串。

### 3.4 URL 参数编码

- 关键词/参数值用 `EncodeUtil().urlEncode`；`.urlQueryAllowed` 包含 `& = ? +`，会把 `a&admin=true` 原样拼成新参数。

### 3.5 并发与回调

- 回调式 API 的闭包参数标 `@escaping @Sendable`；`HttpUtil` 的回调已经固定在主队列，不要在别处再包一层 `DispatchQueue.main.async` 假装线程安全。
- 新代码优先 `async/await`。限流/去重这类闸门用 `actor`，并且**先占位再 `await`**。

### 3.6 视图：`body` 里不干活

- `body` 里不做生成、IO、网络：二维码曾经在 `body` 里生成，输入框每敲一个字就跑一遍 CoreImage。放 `.task(id:)` / `@State` + `.onChange`，必要时加防抖。
- 联动刷新走单一入口，别让两个 `.onChange`/`.onAppear` 写同一份状态。
- `@State` 且写了自定义 `init` 时：**先初始化存储属性，再 `_x = State(wrappedValue: ...)`**；直接 `self.x = ...` 会报 `variable 'self.y' used before being initialized`。
- **`.sheet` 弹出的页面必须自己套一层 `NavigationStack`**：sheet 里没有导航容器，`setNavigationTitle` 和 `.toolbar` 会**静默不渲染**——标题和工具栏按钮直接消失，内容还会顶到状态栏下面。这个坑在扫码登录、Cookie 编辑、网页登录三处都踩过（2026-10-27）。

### 3.7 平台差异收口

- iOS/macOS 的差异收口到 [PlatformTypes.swift](<Easy Swift/Utils/PlatformTypes.swift>)（`PlatformImage` / `PlatformColor`）或单个类型里，**不要**让 `#if os(...)` 散落到每个调用点。
- `INFOPLIST_KEY_*` 的平台专属键必须带 `[sdk=iphoneos*]` / `[sdk=macosx*]` 之类的限定，否则污染另一个平台的 Info.plist。
- 能力探测三层都要：编译期 `#available` / 设备是否支持 / 权限是否给了。少一层就会"显示不支持，用户明明有"。

### 3.8 失败不许被默认值吞掉

- `try?` 只证明错误变成了 `nil`；`(try? decode(...)) ?? 默认值` 会把「首次启动」「数据损坏」「老格式」压成同一种，下次保存就把默认值写回磁盘。
- 解析/解码失败时先留证（`debugPrint` 出关键字段与 `finalURL`），再决定是报错还是降级。
- 调试输出统一用 [DebugLog.swift](<Easy Swift/Utils/DebugLog.swift>) 的 `debugPrint`（Release 下空操作），不要用系统 `print`。

## 4. 修改地图与边界

| 需求 | 改这里 |
|---|---|
| 加功能页 | 新建 `Views/XxxView.swift` + 在 [MainView.swift](<Easy Swift/Views/MainView.swift>) 的 `mainList()` 注册 |
| 共用 UI 小件（空态/双行列表/输入弹窗） | [Views/Componets/](<Easy Swift/Views/Componets>) |
| SwiftData 模型 / 新表 | [Models/](<Easy Swift/Models>) + 对应页面的 `.modelContainer(for:)` |
| 网络请求 | [Services/](<Easy Swift/Services>)，统一走 `HttpUtil` |
| 新增可解析的网站 | [Services/LinkParser/](<Easy Swift/Services/LinkParser>)：实现 `LinkParser` 协议 + 注册到 `LinkParserRegistry` |
| 平台差异类型 | [PlatformTypes.swift](<Easy Swift/Utils/PlatformTypes.swift>) |
| 调试输出 | [DebugLog.swift](<Easy Swift/Utils/DebugLog.swift>) |
| 版本号 | `project.pbxproj` 的 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`（改完回读产物里的版本号） |
| 单元测试 | [Easy SwiftTests/](<Easy SwiftTests>)（Swift Testing；同步文件夹，新增文件自动进 target） |
| macOS 分享 | [MacShareSupport.swift](<Easy Swift/Utils/MacShareSupport.swift>) |

边界：

- 功能页之间**不互相调用**；需要的共享逻辑放 `Services/` 或 `Utils/`。
- 玻璃风格统一用 `.glassEffect(.regular, in:)` / `.buttonStyle(.glassProminent)`，不要自己拼材质和边框。
- 不删 [Assets.xcassets](<Easy Swift/Assets.xcassets>)、[Preview Content](<Easy Swift/Preview%20Content>)；`Package.resolved` 必须提交。
- 不修改工作区之外的文件。

## 5. 验证与完成标准

- "编译通过"不是完成标准。按改动类型选验证方式：
  - 纯逻辑（解析、编码、日期换算）：**写成 `Easy SwiftTests` 里的用例**（Swift Testing 的 `@Test` / `#expect`），
    跑 `xcodebuild test` 并把用例数写进回复。harness 只留给一次性实验或验证库行为（不留在仓库外当长期手段）。
  - 跨平台 harness 跑 App 代码会读钥匙串（小红书 Cookie 等），macOS 会弹授权框：
    **会话/解析相关验证放模拟器或真机**，别用仓库外 `swiftc` 编出来的二进制跑。
  - 网络/解析：**必须用真实链接跑一次**，贴出关键字段（标题、作者、图片数、`finalURL`）。只看编译不算。
  - UI/数据：模拟器安装启动 + 截图，确认页面渲染、列表非空、无 crash 日志。
- 修 bug 时优先补一条"它回来就会红"的用例或可复现步骤；别只断言 `!isEmpty`。
- 完成标准：iOS + macOS 构建绿、无新增 warning；涉及解析/网络再加真实链接验证；涉及数据再加"重建实例后仍能读到"的验证。
- 验证不了的部分，明确写"未验证 + 原因"，不要留一句模糊的"应该没问题"。

## 6. 安全与隐私

- 不写入/提交个人隐私：本机绝对路径、私人账号、Token、手机号、设备标识、私人部署地址。
- 不提交构建产物、抓包日志、导出的用户数据；日志里有个人信息先脱敏。
- Token 只在钥匙串；调试输出不得打印完整 Token。
- 当前**缺少 `PrivacyInfo.xcprivacy`**（用了 UserDefaults 等 Required Reason API）。虽然暂不上架，但涉及提交 App Store 前必须先补，否则是 ITMS-91053。

## 7. 快速排错

| 现象 | 先查 |
|---|---|
| `variable 'self.x' used before being initialized` | `@State` 初始化写法（§3.6） |
| 列表空了 / 数据"存了读不回来" | 是不是 `@Query` 之外又存了一份数组；`modelContext.save()` 是否真的调了 |
| 显示已登录、重启后没了 | 钥匙串写入返回 `false`（有日志）、迁移是否被空值覆盖 |
| 解析结果为空 | 先打 `finalURL`：被重定向到登录页 / 风控页，和"内容真的不存在"是两回事 |
| 目录里 `xcodebuild` 报 `Missing package product` | 依赖未解析或缓存目录不可写（§2），先 `-resolvePackageDependencies` |
| 模拟器里装不上 | bundle id 用 `me.zzhhoo.easyswift`；先 `simctl bootstatus` 等设备就绪 |
| 改了没效果 | 确认跑的是新构建产物；模拟器要重新 `install` 才会更新 |

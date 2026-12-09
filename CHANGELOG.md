# 更新日志 · Easy Swift

> 这里只记**已经做完**的事，按版本倒序。待办与需要拍板的事项见 [TODO.md](TODO.md)。
> 版本号唯一真相源是 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`。

---

## [Unreleased]

**新增**

- **微信视频号视频直链**（需元宝登录态）：设置页「微信视频号」可**在 App 内登录元宝**（官方登录页；
      网站提示「当前环境不支持微信登录」，走**手机号 + 验证码**；登录后轮询 Cookie 并用 `/api/getuserinfo` 复核，
      200 才写钥匙串），也可手动粘贴 Cookie。**真机验证通过**：登录后解析同一条视频号链接，
      日志 `拿到直链 host=finder.video.qq.com`、结果 `图=0 视频=1`；
      解析时先按文档两步走：`yuanbao get_parse_result` 换 `token`/`eid` → `channels feed/get_feed_info`
      取 `h264 → h265 → videoUrl`，拿到后进入结果页可直接「保存视频」。鉴权失效码（20000/401/1001/20036）
      统一映射为「元宝登录态已失效」；`hy_user` / `hy_token` 已加入日志导出脱敏
- **微信视频号公开元数据解析**（`WeChatChannelsParser`，无需登录）：识别 `weixin.qq.com/sph/{短码}` 与
      `channels.weixin.qq.com/finder-preview/pages/sph?id={短码}`，POST 预览接口取文案、作者、封面/图文图片；
      视频内容只展示封面并提示"直链需元宝登录态"（方案已记 TODO）。已注册进 `LinkParserRegistry`，
      收件箱里视频号链接会自动出现「解析」
- **GitHub 仓库详情页**：点列表卡片打开（sheet 呈现，避开宽屏 detail 没有稳定导航栈的问题）。
      先显示卡片已有数据，再用 `GET /repos/{full_name}` 补 star / fork / issue / watch、语言、许可证、
      话题，并拉 README；支持「在浏览器打开」「复制克隆命令」「复制仓库名」。
      README 是**阅读模式**（复用 OhMyFile 的 Markdown 解析与渲染）：标题 / 段落 / 列表 / 任务列表 /
      引用 / 代码块 / 表格 / 分隔线 / 行内语法（含删除线），解析器有 9 条单元测试。
      **图片**：同时支持 `![alt](相对路径)` 与 GitHub 常见的 HTML `<img src width alt>`，
      相对路径按 `raw.githubusercontent.com/{repo}/HEAD/` 解析，图片走共享缓存（新增 6 条用例）。
      **README 取不到的问题**：API 未登录时容易撞 60 次/小时限流（实测本机 IP 已 403），
      改为 API → JSON base64 兼容 → **raw.githubusercontent 兜底** 三级；请求头补回 UA
      （`HttpUtil.setHeader` 是整体替换，之前把默认 UA 冲掉）
      接口错误按响应体 `message` 分类（404 / 401 / 限流），失败不阻塞页面
- **单元测试 target（Swift Testing）**：新增 `Easy SwiftTests`，38 个用例 / 7 个 suite，
      iOS 模拟器与 macOS 都能跑（`xcodebuild test`）。
      覆盖：抖音 base23 编解码、小红书分享者解码与昵称提取、收件箱分类与链接抽取、
      缓存键规范化（抖音子域名轮换）、权限状态映射（含 0.0.33 的 `.misconfigured`）、
      解析超时与重试策略、历史条目摘要与毫秒时间、相对时间显示
- **远程图片缓存**（`RemoteImageCache`）：内存 + 磁盘 + 并发合并，滚动不重复下载；
  解码走 `ImageUtil.downsample`（ImageIO 直接出缩略图，不解原图），**按 EXIF 方向转正**并缩到目标像素
  - 解析页缩略图 1200px、历史列表 200px、全屏预览 3000px，同图不同尺寸分开缓存
  - **缓存键规范化**：抖音 CDN 的图片地址每次解析都会换时效签名（`x-expires` / `x-signature`），
    连**子域名都在换**（实测同图在 `p3-pc-sign` / `p9-sign` / `p11-sign` 之间轮换），
    所以 CDN 图只按 `path` 做键；其它站点只剥易变参数。真机日志：命中内存 76 / 网络下载 32
  - 落盘为重编码 JPEG（方向归一为 1、体积更小），断网也能显示已看过的图；真机已落盘 133 个文件
  - 替换掉三处各自 `URLSession` 拉原图的实现（含删除预览页私有缓存）
- **SwiftUI 组件样例集**：「Swift UI测试」页改成索引 + 8 类可交互样例（基础控件 / 布局与容器 /
  列表与搜索 / 弹层 / 文件与拖放 / 交互与反馈 / 文本与隐私 / 表格 Table），索引可搜索；
  每张卡片写清 API 用途与平台差异（如 macOS 无 `fullScreenCover`、无 `grouped` 列表样式）
- **导出完整日志**：设置页「导出日志」把最近 7 天的日志打包成 txt 交给系统分享；
  内容含 App 版本 / 构建号 / 系统版本 / 导出时间，**导出前过滤 web_session / a1 / token / cookie 等凭据值**
  （`***` 替换，键名保留），文件头注明已脱敏
- **文件日志后端**：`Application Support/Logs/app-YYYYMMDD.log`，按天滚动、单文件 5MB 上限（超出轮转为 `.log.1`）、保留 7 天。
  采用它是因为 `LogExporter` 只能读 OSLogStore 的有限窗口、debug 级默认不落盘，导不出「从启动到现在」的完整日志
- **日志分类**：`app` / `parsing` / `inbox` / `ui`，通过 `debugPrint(.parsing, …)` 标注（共归类 58 处调用）；
  OSLog 按 category 建 `Logger`，导出文本里带 `[分类]` 列

**变更**

- 元宝登录页支持**缩放**（工具栏放大/缩小 + 双指缩放，WebView 外层可滚动）
- **二维码提取**：先找主文档里的 `connect/qrcode/{uuid}` 或 data-URI 图（带黑白像素校验）；
  二维码在 `open.weixin.qq.com` **跨域 iframe** 里读不到 DOM，改为用 `WKWebView.takeSnapshot` 截 iframe 区域，
  原生放大显示（iPhone / iPad 均验证通过：日志 `已从微信 iframe 截图提取二维码（200x400）`）
- 元宝登录页在 iPhone 上也**强制桌面宽度**（WebView 固定 1280×900 再等比缩放）：手机端同样能拿到
  PC 版登录弹窗（微信入口不再因宽度被判成移动端而禁用）；二维码若能提取会用原生尺寸盖在页面上
- 视频号判断图文/视频不再依赖 `mediaType`（实测公开接口不返回该字段）：改为「`picInfo` 非空 → 图文多图，
  否则视为视频并尝试取直链」；日志里把多行标题的换行替换成空格，避免一行日志被劈成两行
- GitHub 列表加载改用 **`redacted` 骨架卡片**（直接复用真实卡片再 redacted，尺寸/材质/字号完全一致）：
      加载中显示骨架、失败显示错误、加载完成且为空显示空态；每次加载开始时复位错误状态
      （原来 `isLoadingError` 只置 true 从不复位，断网一次后永远报错）
- 列表时间显示换成相对时间（`RelativeTimeFormatter`）：收件箱列表/详情、解析历史
  从「11月18日 23:47」变成「3 分钟前 / 昨天」。跟随用户 locale 与时区；未来时间不会被说成「刚刚」
- **解析时限与重试收口到 `ParseBudget`**：HTTP 12s / 抖音 WebView 18s / JS 求值 3s / 整次解析 45s，
  解析器里不再各写魔法数字；网络类错误自动重试（3 次，0.6s → 1.2s），
  风控、登录墙、内容不存在不重试（重试只会让用户多等）
- **装饰性请求限时 4s**：分享者昵称、抖音 sec_uid 这类「有更好、没有也能用」的信息。
  实测小红书昵称接口会跳验证码页、把整次解析拖到 **26 秒**（那条笔记本身 1 秒内就解析完了）
- 文件写入统一走 SwiftUtils `FileUtil`（0.0.33）：媒体下载临时文件改用 `createUniqueFile`（内核级判重，
  并发保存不再撞名），图片缓存落盘 / 日志导出 / 日志目录清理改用 `FileUtil.write` / `read` / `removeIfExists`
  - **例外**：`InboxShared` 保持 Foundation 写法 —— 它同时编进分享扩展，而扩展刻意不链接 SwiftUtils；
    已在代码里注明原因，避免以后"统一化"把扩展编译搞挂
- 日志后端切换：App 启动时配置 `OSLogBackend`（subsystem = bundle id），DEBUG 为
  「控制台 + 系统日志」双写、RELEASE 只写系统日志；去掉 `debugPrint` 里对抗 stdout 缓冲的 `fflush`
  （实测：只切 OSLog 后 `devicectl --console` 里应用日志全消失，所以 DEBUG 保留控制台通道）
- 升级 SwiftUtils `0.0.28 → 0.0.33`：移除 swift-log 依赖（`Package.resolved` 里已无 `swift-log`），
  工程回到只用 SwiftUtils + CrashKit 两个包
  - `PermissionUtil` 新增 `.misconfigured`（Info.plist 缺 usage key）→ `MediaSaveError` 新增
    `permissionMisconfigured`，文案指向「配置缺失」而不是让用户去设置；批量保存同样整批停下
  - swift-log 移除 → 项目只用 `LogUtil.d`，无 `Logger` / `metadata` 用法，无需改调用点

**修复**

- 小红书扫码 / 网页登录**不再假成功**：`save(cookies:)` 失败时显示「登录态保存失败（钥匙串写入失败）」，
  保存后还会再复核一次状态，非 valid 也报错（钥匙串失败 → 重启掉登录，界面不能显示已登录）
- 小红书扫码超时后「刷新」**真正重启轮询**：原来 `pollLoop` 已结束但 `pollTask` 非 nil，
  `refresh()` 只 reload 页面，新码扫了也没人检测
- `VideoHTTP` 改用**专用 ephemeral 会话**（`httpCookieStorage = nil`）：不再把各站 `Set-Cookie`
  攒进 `URLSession.shared` 的全局罐，避免跨平台串味和与显式 `Cookie` 头叠加
- `VideoHTTP.head` 补硬超时（`withTimeout`）：原来只有 `timeoutInterval`，部分系统/代理下不生效，
  去水印探测可能拖住整次解析
- 解析日志里的 URL **去掉 query/fragment**（`VideoHTTP.loggable`）：分享链的 `xsec_token`、直链签名
  不再写进落盘日志（此前只有导出时才脱敏）
- `ParseBudget` 的整次预算名不副实：`withTimeout` 原来在重试循环**内部**，最坏 3×45s + 退避；
  改为预算包住整个重试循环，超时不再重试（重试时 `Task.sleep` 会被取消，循环立即退出）
- 日志导出脱敏漏 `Authorization: Bearer <token>`：值里带空格，通用规则只打掉 `Bearer`，
  token 原样进导出文件；单独一条规则覆盖 `Bearer` / `Basic` / `Digest` / `Token` 形式
- 收件箱落盘失败不再静默：`InboxStore.persist()` 失败时暴露 `storageError` 并在收件箱页弹提示，
  同时把内存回滚到磁盘状态（避免"界面显示已删、重启又复活"）；保存实现可注入，便于测试
- 抖音 `u_code` 解码整数溢出**崩溃**：输入来自分享链接 query，任何人可拼；原来 `value * 23 + digit`
  溢出时是 trap。改为带溢出检查（超出 UInt64 返回 `nil`），解析器自然降级
- 动图 / Live Photo **下标错位**：三处结果映射（小红书 `images(from:)`、抖音 HTTP、抖音 WebView）
  都用源数组下标记动图，而图片数组会跳过取不到地址的项 —— 一跳过就把动图挂到别的图上。
  改为按**输出下标**记录，WebView 侧按源下标配对、写入时转换
- 解析历史重解析时**用空值覆盖**已有标题/封面：本次没拿到 title/cover 时保留旧值，只更新计数与时间
- 图片「加载失败」其实是**视图取消**：网格用 `.task(id:)` 加载，滚动复用会取消任务，
  原来一把 `catch` 把取消也显示成失败（大图预览是独立视图、不会被取消，所以「点开大图又正常」）。
  现在取消原样抛出并保持加载态；CDN 临时失败（5xx / 429 / 408 / 连接抖动）自动重试一次，403/404 不重试；
  失败路径也补了日志（此前静默）
- 分享扩展能拉起主 App：按 OhMyFile 的做法，responder 链上强转 `UIApplication` 调
  `open(_:options:)`，并延后 0.6 秒再 `completeRequest`（此前失败的原因：`responds(to:)+perform`
  命中的不是 UIApplication；complete 太早会把唤起取消）。
  **真机验证通过**：从其他 App 分享 → 点「打开 Easy Swift」→ 直接跳进 App。
  注意这是**非稳定 API**（技能手册也标了），系统升级后要复测
- 首页收件箱条数跑到 chevron 右边：`.badge` 在 iOS 26/27 被系统排在 disclosure 指示器外侧，
  改为把条数画进行内容（胶囊，固定在 chevron 左侧），双栏侧栏同样适用

**验证**：`xcodebuild test` 38 个用例全过（iOS 模拟器 + macOS）；三档构建通过；权限映射 10 条 / 日志导出与脱敏 18 条 / 日志轮转 3 条 /
历史存取 13 条 / 图片缓存与 EXIF 14 条 / 缓存键规范化 10 条断言全过；真机验证分享扩展唤起、
收件箱条数位置、图片缓存落盘

## 0.5.3 (12) · 2026-11-05

**新增**

- 解析历史：解析成功的链接自动留痕（标题、平台、图/视频/动图数量、封面、时间），
  入口在「链接解析」右上角；点一条 = 重新解析（历史直链带时效签名，不能复用旧结果）
- 同一最终地址只保留最新一条（短链不同、展开后同一篇 → 只留一条）；上限 200 条，超出从最旧删
- 存储与剪贴板共用一个 SwiftData 容器（`AppDataStore`）：各自建容器会抢同一个 `default.store`

**修复**

- 排序改用**毫秒**时间戳：秒级会让同一秒内写入的多条排序随机，
  实测 205 条同秒写入后裁剪留下的不是最新那条（断言覆盖）
- 历史页的 `@Query` 显式挂容器：全 App 没有根容器，不挂会读不到数据

## 0.5.2 (11) · 2026-11-05

**分享者：昵称尝试、链接走系统打开；视频封面；视频长按保存**

- 小红书分享者：解出 uid 后再用 App 登录态抓一次主页取昵称（尽力而为）——
  真机实测会撞风控（`website-login`/300013），所以现在**多数情况只显示账号 ID**，界面上不报错
- 分享者「主页」改为**交给系统打开**（`UIApplication.shared.open`）：Safari 或小红书 App 自己接管。
  之前试过自研 WKWebView 与 SFSafariViewController，前者被小红书判成异常访问（安全限制 300013），
  后者与页面内的多个 sheet 冲突 → 自研浏览器组件已删除
- 视频结果新增**封面**：小红书在 `video.image` / `video` / `imageList` 里按数据特征递归找 CDN 图片
  （字段名换过多次，不钉死键名）；抖音取 `cover` / `origin_cover` / `dynamic_cover`。
  封面按 **9:16 竖屏**显示（72×128），内容 `.fill` 铺满，取不到封面时用同尺寸灰块占位
- 视频长按菜单新增「保存视频」「保存封面」（没有封面时不显示保存封面）

修复：
- 分享者「主页」点了弹出**全空白 sheet**：一是 `updateUIView` 用 `webView.url != url` 判断重载，
  页面一重定向就每帧重载；二是同一个视图上挂了多个 `.sheet`，只有第一个可靠生效

## 0.5.1 (10) · 2026-10-29

**首页标题进导航栏**

- `.navigationBarTitleDisplayMode(.inline)`：标题与右上角设置按钮同一行，不再用大标题占一整块；
  列表因此上移、多显示一行。仅 iOS 分支改动，macOS 走 `NavigationSplitView` 未动。

**文档拆分**

- 已完成的事按版本记进本文件，`TODO.md` 只留待办（370 → 159 行，53 条 `[x]` 全部迁走），
  随后又按「能不能动手」重排为 P0/P1/P2（159 → 126 行，19 条）；`AGENTS.md` 补一条文档分工约定

**小红书阶段文案真机确认**

- 连续截屏抓到两帧：「正在展开短链…」`xhslink.cn/o/9rha5mjvITI` → 「正在请求页面…」→ 结果「V社更新审核…」3 张图。
  第三段「正在校验原图…」只持续 0.3–0.6 秒，每秒一帧的设备截屏抓不到（同一处 `parseStageView` 渲染，前两段已证链路正常）

**链接解析：分享链接 → 分享者主页**

- 解析抖音/小红书分享链接时，额外解出**分享者**（转发这条链接的人，不是内容作者）并给主页入口
- 抖音：短链展开后的长链里解 `u_code`（base-23 → uid）/`share_user_id`/`sec_uid`/`activity_info`，
  再查一次 `live.douyin.com/webcast/user` 换昵称与 sec_uid → `douyin.com/user/{sec_uid}`；接口失败只少昵称
- 小红书：`shareRedId` → 32 位 Base64URL → 24 字节逐字节减偏移 → 24 位十六进制 uid →
  `xiaohongshu.com/user/profile/{uid}`，**纯离线**
- 结果区新增分享者卡片（昵称/ID + 平台），点「主页」用内置浏览器打开（新增 `WebBrowserView`）
- 链接里没有分享参数时不显示该卡片，不报错

验证：harness 20 条断言（小红书真 token `5e4bfdba…`、抖音 base23 三组往返、坏输入拒绝、activity_info 提取）；
三档构建通过（iOS 模拟器 / macOS）。

**已知不验证**

- 「解析撞登录墙 → 登录态降级为 expired」无法构造样本：只有私密/仅关注可见的笔记会撞墙，
  而这类笔记在 App 里复制不出分享链接。代码路径保留，等真实遇到再观察（TODO 附A 有记录）

## 0.5.0 (9) · 2026-10-29

**收件箱：从「点条目自动跳功能」改成「先问你要怎么处理」**

- 点一条 → 底部面板：顶部说明这是什么（「这是小红书链接，可以解析」/「这是普通网页链接，暂不支持解析」/
  「这是一段文本（N 字）」）+ 原文预览（长文本内部滚动，最多 180pt）+ 操作按钮；删除在右上角工具栏
- 操作集：链接给「复制 / [解析] / 二维码」，文本给「复制 / 二维码 / 搜索」；
  **「解析」只在解析器支持该域名时出现**；执行后自动标为已处理
- 链接解析新增查询接口：`LinkParserCapability` + `LinkParserRegistry.capability(for:)`（纯 host 判定、不发请求），
  收件箱不写死域名 —— 以后加 bilibili 只改注册表
- 「复制到剪贴板」= **应用内剪贴板**：新增 `ClipboardStore`（全 App 唯一写入入口 + 共享容器）；
  剪贴板页原来自己 `.modelContainer(for:)`，两处各建容器会争同一个 `default.store`，现改为共用
- `InboxClassifier` 拆两层：共享层只判类型（分享扩展也编译它），`InboxActions.swift`（App 专属）才决定操作集
- `LinkParserView` 新增 `autoParse`：选「解析链接」进去就直接开跑

验证：断言 23 条（操作集/头部文案/取材/边界）+ 剪贴板写入 8 条（判重/裁剪/新上下文读回）；
三档构建绿；模拟器写入 4 条测试数据（含旧版 `kind=keyword`、1 条已处理）→ 首页角标显示 3。

## 0.4.1 (8) · 2026-10-29

**撤掉小红书作者主页解析**（该功能从未提交，整体回退）

- 需求本是「粘贴作者主页链接 → 列笔记 → 选一条解析」，试了两轮跑不通：
  - SSR 的 `profile.noteData[].id` 与 SPA 会话里的笔记 id **不是同一套**（`d9e4bc26…` vs `6a8be922…`）
  - 主页 SSR 与渲染后的 DOM 卡片链接**都不带 `xsecToken`**；从 `__INITIAL_STATE__` 扫到的 token 属于推荐流
  - 无 token 的笔记页一律 `/website-login/error?error_code=300011`，WKWebView 打开也一样（`title: 安全限制`）
- 保留的改进：命中 `300011` 时不再错报「登录已过期」，改为「分享链接不完整（缺少访问参数），请重新复制分享链接」
  （10 条断言覆盖：300011 三种形态、300031/正常页不误判、真登录页仍走「登录过期」分支）
- 分享扩展嵌入加 `platformFilter = ios`：否则 macOS 构建直接失败
  （「This target is built for macOS but contains embedded content built for iOS」）

验证：三档构建绿、版本回读一致；真实解析回归 —— 小红书图文笔记 7 图（3 张动图）、标题正确。

## 0.4.0 (7) · 2026-10-28

**分享扩展**：系统分享面板里出现「Easy Swift」，其他 App 分享的文本/链接直接进收件箱

- 新增 target `ShareExtension`：进入即取文本/链接 → 写 App Group 的 `inbox.json` → 显示「已收进收件箱（类型）」→ 1.5 秒自动关
- 激活规则只收 text / webURL / webPage，不抢图片视频；取内容优先 URL 其次正文
- 与主 App 共用 `InboxShared`（文件格式 + App Group 写探针）与 `InboxClassifier`（分类规则），判定只允许一份
- 扩展 entitlements 带 `com.apple.security.application-groups`；分享面板显示名从 `ShareExtension` 改成 **Easy Swift**
- 主 App 现在能接受不带 `text` 的 `easyswift://inbox`（只把 App 拉到前台）

已知限制：分享扩展**无法**主动打开主 App（`extensionContext.open` 回调 false；responder 链 `openURL:` 被系统忽略），
所以面板只留「完成」，不放点了没反应的按钮。

签名坑：扩展是新 App ID，`xcodebuild -allowProvisioningUpdates` 拿不到 GUI 账号（`No Accounts`）——
必须先在 Xcode GUI 构建一次生成 profile，之后命令行就能复用。

验证：真机分享一次 → `[收件箱] 读取 2 条` → `读取 3 条`（App Group 写读打通）。

## 0.3.0 (6) · 2026-10-28

**收件箱（B 段）**：其他 App 的文本/链接有了统一落点，并打通 App Group

- `InboxClassifier`：纯逻辑分类（小红书/抖音/普通链接/短文本/长文本）+ 附件 `LinkExtractor` 从分享文案里抠链接
- `InboxStore` + `InboxShared`：JSON 存储（不用 SwiftData —— 分享扩展要能写同一个文件）；10 秒内同一条去重、
  上限 200 条、原子写、坏文件改名留证
- `InboxView`：列表 + 未处理角标 + 左右滑（删除/标记）+ 「从剪贴板收件」+ 全标/清空
- URL scheme：`easyswift://inbox?text=<percent-encoded>`，`CFBundleURLTypes` 写在 `Easy-Swift-Info.plist`
  （这个键没有对应的 `INFOPLIST_KEY_*` 构建设置）
- App Groups：entitlements 加 `group.me.zzhhoo.easyswift`

踩坑：**没有 App Group entitlement 时 `containerURL(...)` 仍然返回路径**，写入报「没有权限保存到文件夹」——
表现是内存有、磁盘无、重启就丢。现用「写探针」判定，写不进去自动退回 AppSupport 并打日志。

验证：harness 41 条断言；macOS 端到端 `open "easyswift://inbox?text=…"` → 杀进程重开仍能读回；
模拟器与真机日志均显示 `存储位置=AppGroup`。

## 0.2.3 (5) · 2026-10-27

- 手动填写 Cookie 页可预填现有 Cookie 并一键复制
- 修 sheet 缺导航容器：`XhsCookieEditView`、`XhsLoginView` 各自套 `NavigationStack`，
  标题与「复制」按钮才显示（原先被顶到状态栏下面、按钮看不见）

## 0.2.2 · 2026-10-27

**小红书扫码登录（原生二维码）—— 走「隐藏 WebView 抠图」路线**

- 为什么不调登录接口：`create` / `qr/userinfo` / `qr/status` 全要 `x-s` / `x-s-common` / `x-t`，
  算法在第三方 Python 库（xhshow）里，Swift 复刻成本高；无签名请求实测 `HTTP 406 {"code":-1}`
- 实现：`XhsQRLoginService`（269 行）+ `XhsQRLoginView`（165 行）。隐藏 WKWebView（`.nonPersistent()` +
  桌面 UA + 0.01 透明度）打开 `/login`，页面自己的 JS 调签名接口并渲染二维码；我们只做三件事：
  从 `img.qrcode-img` 的 `src` 抠 `data:image/png;base64,…`、轮询状态、轮询 cookie
- 登录判据：cookie 出现 `web_session` **且前缀 04**（03 是游客态）→ 再做一次行为探测才落库；超时 180 秒
- 平台入口：macOS 以扫码为主；iOS 主入口仍是网页登录，扫码放「用另一台设备扫」
- 踩坑：`loadCookies()` 一开始读 `WKWebsiteDataStore.default()`，而隐藏 WebView 用的是 `.nonPersistent()`
  —— 两者不是同一个存储，页面登录成功了这里也永远是空的；改为读 `webView.configuration.websiteDataStore`
- 真机闭环（2026-10-27）：40 秒内完成，日志 `出现 web_session，前缀=04` → 行为探测 `status=200 … 登录墙=false`
  → `keychain.update` 成功；顺带验了「退出登录 → 重新扫码」19 秒循环

## 0.2.0 (2) · 2026-10-24

**崩溃记录抽成 CrashKit 远端依赖**

- 先在仓库内做独立模块（16 个测试全绿），再挪到 `../CrashKit` 独立仓库，最后推到
  https://github.com/zhihaofans/CrashKit（tag `0.1.0`），工程用 `XCRemoteSwiftPackageReference`
- 能力：ObjC 异常 + `SIGABRT/SIGSEGV/SIGBUS/SIGILL/SIGFPE/SIGTRAP`；只做 async-signal-safe 的 `write`
- 端到端：模拟器 `kill -ABRT` → `pending-signal.bin` 16 字节（`CK01` + 信号 + 时间戳）→ 重启弹「上次闪退」→ 读完 `ftruncate` 清空
- 从这次起，每批改动都动 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`

## 0.1.x 及更早 · 2026-10-22 ~ 10-24

### 链接解析重写（抖音 + 小红书）

- `VideoHTTP`：UA 分档 / finalURL / HEAD 探测 / 短链展开 / Cookie 注入；`LinkParseResult` 加 `notice`、`motions`；
  `LinkParseError` 扩到 7 类且各有用户文案
- 小红书纯 HTTP：登录墙与风控只看 `finalURL`；`__INITIAL_STATE__` 先清洗 `undefined`；去水印 `fileId` + 并发 HEAD
  （只认 404/410）；视频流 `h265→h264→av1→h266`
- 抖音：1×1 隐藏 WebView + document-start 注入 + XHR/fetch 钩子 + `RENDER_DATA → 钩子 → DOM` 三级取数；
  HTTP 与 WebView 按作品类型**分流竞速**
- UI：按错误类型给不同出路、展示 `notice`、动图角标与播放；输入框回车解析、滑动收起键盘
- 真机验证（2026-10-22，iPhone 15 Pro）：抖音视频 1 条 mp4（HEAD 206）；抖音图文 7 图 + 7 动图；
  被限流的两条改竞速后 1 秒出结果（原先 40 秒转圈）；小红书图文/视频各一条带登录态解析成功
- 过程中修掉：验证码误判（隐藏 iframe）、`RENDER_DATA` 存在≠有数据、XHR 钩子 URL 白名单漏接口、
  图文配乐被当成视频、假 cookie 被探测请求的 500 骗过、`NSApp` 隐式解包在非 GUI 进程直接 trap

### 抖音动图链路（2026-10-23 真机逐张核对）

- 动图能播但「点开是 jpeg」：改为 **Content-Type → 文件头魔数 → URL 扩展名** 三层判定
- 隐藏 WebView 被限流：`.nonPersistent()` 每次新会话 + 超时后 5 分钟走 HTTP 的失败冷却
- 超时日志打印 `hook/render/work/captcha/login` 快照；配乐（`ies-music` mp3）按 URL 特征过滤
- 核对结果：18 图作品解析出 9 个动图（`[1,3,5,7,13,14,15,16,17]`），逐个下载均为 `video/mp4`、1.6–2.8 秒

### 动图导出为 Live Photo 存相册（0.2.0 前，`2127ca6`）

- `PhotoLibrarySaver`：静态图写 `MakerApple[17]`、视频导 `.mov` 写 `quicktime.content.identifier`，两侧同一 UUID
  → `PHAssetCreationRequest` 的 `.photo` + `.pairedVideo`
- 写完**回读两侧标识再比对**，不一致就抛错（避免静默存成「一张照片 + 一段孤儿视频」）
- 真机验证（2026-10-24）：`v.douyin.com/JK1uPOwMU5w` 7 图 7 动图 → 保存后 **7/7 全部为实况照片**，
  7 个不同配对标识，整批 6 秒；相册里长按确认会动

### 解析状态提示（2026-10-23）

- `LinkParseStage` + `LinkParseProgress`：解析器在**真实发生**的节点上报，界面显示阶段 + 「已等 N 秒」
- 约定：文案只能描述还活着的那条线（两条竞速，死掉的那条不能出现在提示里）
- 踩坑：`TimelineView(.periodic(from:))` 的秒数永远落后（视图晚建、schedule 从解析开始时刻起发），
  改成 `.task(id:)` 里每秒 `Date().timeIntervalSince(start)` 重算

### macOS 钥匙串弹窗（SwiftUtils 0.0.27）

- 现象：频繁弹「想要使用您储存在钥匙串中的机密信息」，点不允许后登录态「莫名丢失」
- 证据：安全日志里两次 `SecItemCopyMatching` 后各跟一条 `CSSMERR_CSP_USER_CANCELED` —— 是**读**的时候弹
- 根因：老文件钥匙串每条记录绑 ACL（记的是「哪个签名的 App 能读」），重签后读取就要授权
- 修复（库侧）：四个查询统一 `kSecUseDataProtectionKeychain` + 同一 `kSecAttrService`；老记录静默试读、
  能读就迁移；宿主缺 entitlement（-34018）时回退旧钥匙串并打 error
- 工程侧：entitlements 加 `keychain-access-groups = $(AppIdentifierPrefix)me.zzhhoo.easyswift`

### 其它

- 部署目标 iOS 26 / macOS 26 → **27**，删掉不再需要的 `#available` 兜底
- SwiftUtils `0.0.22 → 0.0.26`（`HttpUtil` 迁到纯 Foundation，不再依赖 Alamofire）→ `0.0.27`（钥匙串）→
  `0.0.28`（`PermissionUtil`，相册权限判断收敛）
- `debugPrint` 每行 `fflush(stdout)`：真机 stdout 按块缓冲，日志会攒到 4KB 才吐
- 闪退捕获与记录（后抽成 CrashKit）：`loadUnaligned` 修未对齐 trap；读完 `ftruncate` 不 `unlink`；启动不开 `O_TRUNC`
- 二维码生成移出 `body`（`.task(id:)` + 150ms 防抖）；二维码内容统一为原文（不再 `urlDecode`）
- 剪贴板去掉 `clipList` / `ClipItemView.path` 死状态，`clipContentList` 改由 `@Query` 派生
- GitHub Token 从 UserDefaults 迁钥匙串（含旧明文迁移、写失败提示）；起始日期改 UTC；
  搜索关键词改用 `EncodeUtil().urlEncode`
- 修 `project.pbxproj` 里 `INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad` 的笔误
- 新增 `AGENTS.md`（开发约束）与 `TODO.md`（待办清单）、`README.md`

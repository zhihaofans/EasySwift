# TODO · Easy Swift

> **只放待办。** 已完成按版本记 [CHANGELOG.md](CHANGELOG.md)，硬约束见 [AGENTS.md](AGENTS.md)。每条写清「改哪里 + 怎么算做完」；要拍板的进「待拍板」。

## 先做（不依赖决策或设备，做完可验收）

- [ ] **macOS 剪贴板编辑页补 `NavigationStack`** —— sheet 里没导航容器，标题与「完成」不渲染，而「完成」是 macOS 唯一保存入口。算完：能看到「完成」并保存成功。
- [ ] **登录不能假成功 + 超时刷新要重启轮询** —— `XhsQRLoginService` 与 `XhsLoginView`（88/110 行）丢弃 `save(cookies:) -> Bool`，钥匙串写失败仍报成功；二维码超时后 `refresh()` 只 reload，`pollTask` 没清空。算完：写失败报错、超时后刷新能扫新码到成功。
- [ ] **删掉剪贴板页 `.onChange(of: clips)` 里的 `getString()`** —— 参数在 `debugPrint` 前求值，Release 也读剪贴板、可能弹粘贴授权。算完：增删条目不再弹提示。
- [ ] **图片 Referer 收口 + 历史缩略图失败占位** —— 四份 host→Referer 映射（解析页/历史/预览/下载）合成一份并补 `byteimg`；`RemoteImageThumb` 失败显示占位而非空白。算完：真实链接在解析、历史、预览、保存四条路径都能加载。
- [ ] **微信视频号：公开元数据解析** —— 新 `WeChatChannelsParser`（注册进 `LinkParserRegistry`），识别
      `weixin.qq.com/sph/{短码}`、`channels.weixin.qq.com/finder-preview/pages/sph?id={短码}` 与夹在分享文案里的链接；
      `POST finder-preview/api/feed/get_feed_info`，body `{"baseReq":{"generalToken":""},"shortUri":"{短码}"}`，
      Referer/Origin 用 `channels.weixin.qq.com` → 映射文案、作者昵称、发布时间、点赞/收藏数、封面/图片（`mediaType` 2=图文 4=视频）。
      算完：真实分享链接能解析出标题/作者/封面，图文能出多图；无需登录。
- [ ] **搜索页二维码移出 `body`** —— `SearchView.QRSheetView` 在 body 里手搓 CIFilter（`QrcodeView` 已用 `.task(id:)`），改 `@State` + `.task(id:)` 并复用 `QrcodeUtil`。算完：重绘不再跑 CoreImage，码仍可扫。

## 工程债（能立刻动手，但没有用户可见收益）

- [ ] **清死代码** —— 删 `EmptyTextView` / `EmptyTextPageView` / `ListItemLoadingView` / `InputAlertViewOld` 与 `LinkParserView` 的 `appsThatCanOpen` / `appDisplayName`。算完：全仓无引用、双端构建绿。
- [ ] **`WebParserView` 合并两份 Coordinator** —— iOS/macOS 逐行复制约 80 行。算完：验证码/轮询/超时行为一致。
- [ ] **三处远程图片视图合并** —— `RemoteImageView` / `RemoteImageThumb` / `PreviewImagePage` 各一套加载与失败态。算完：三处共用、失败态一致（可只统一占位）。

## 等条件

- [ ] **iPhone Duo 适配** —— 仍按手机宽度窗口运行（内容挤左、工具栏压中间），已排除部署目标。算完：Duo（`iPhone19,4`，iOS 27.1+）全宽，横竖屏 + 分屏不裁切，附 `--display=1` 截图。
- [ ] **`PrivacyInfo.xcprivacy`** —— Required Reason API 需声明，上架前必须补（ITMS-91053），App 与扩展各一份。算完：归档隐私报告无缺失。（模板参考 OhMyFile，需你同意）
- [ ] **微信视频号：视频直链（需元宝登录态）** —— 公开预览**不给**播放地址，官方路径是：
      ① 元宝（yuanbao.tencent.com）已登录 Cookie（`hy_user` 同时作 `X-Id`/`T-Userid`、`hy_token`）→
      `POST yuanbao.tencent.com/api/weixin/get_parse_result`（`{"type":"video_channel_url","url":"{分享短链}","scene":1}`）
      换 `playable_url` 里的 `token` + `eid`；
      ② `POST channels.weixin.qq.com/finder-preview/api/feed/get_feed_info?_rid=…&_pageUrl=…`
      body `{"baseReq":{"generalToken":"{token}"},"exportId":"{eid}"}` → 依次取
      `h264VideoInfo.videoUrl` → `h265VideoInfo.videoUrl` → `videoUrl`，**立即下载**（直链带时效）。
      凭据只进钥匙串（参照 `XiaohongshuSession`），日志里 `hy_token`/`hy_user` 必须脱敏；
      401/403/业务码 20000/401/1001/20036 统一映射为「元宝登录态失效，请重新登录」。
      **前置**：你提供一个可用登录态做真实链接验证（接口 2026-12 可用，腾讯随时会变）；只归档自己有权访问的内容。
- [ ] **等真实样本** —— ① `noteLoginWall()` 把 valid 降级 expired；② 小红书三态文案。算完：各留一条日志或截图。

## 待拍板（定了才拆成任务）

- [ ] **GitHub 去留** —— 保留则修列表三态（`isLoadingError` 只置 true 从不复位 → 断网一次永远报错；空结果无限转圈）；移除则删入口/服务/模型/设置。建议：保留只修三态。
- [ ] **Release 日志记什么** —— `debugPrint` 整体 `#if DEBUG`，Release 导出几乎为空。A 只记失败路径（建议）/ B 也记关键 info / C 删掉导出。
- [ ] **分享扩展收图片的落点** —— 相册（建议，不动模型）/ 解析历史（要扩模型）/ 不做。
- [ ] **App 锁要不要做** —— 剪贴板/收件箱是私人内容，`AuthUtil` 已可用。建议：先不做。
- [ ] **`LinkParserView` 是否现在拆** —— 889 行 / 29 个 `@State` / 7 个弹层。建议：只删死代码，等下次大改。

## 想法（未承诺）

- **详情页渐进加载** —— 先用 200px 再换 1200px，代价是闪一次；跨一个版本没动就删。

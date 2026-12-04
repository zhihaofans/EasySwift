//
//  SettingView.swift
//  Easy Swift
//
//  Created by zzh on 2024/12/1.
//

import SwiftUI
import SwiftUtils

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct SettingView: View {
//    @AppStorage("open_web_in_app") var openWebInApp: Bool = false
    @State private var showingAlert = false
    @State private var alertTitle: String = "未知错误"
    @State private var alertText: String = "未知错误"
    // 小红书登录态
    @State private var showingXhsLogin = false
    /// 扫码登录面板（原生二维码）；失败/超时由用户点「改用网页登录」退回 showingXhsLogin
    @State private var showingXhsQRLogin = false
    @State private var showingXhsCookieEdit = false
    @State private var xhsState: XiaohongshuLoginState = .unknown
    /// 日志导出：生成期间禁点，失败给提示
    @State private var isExportingLogs = false
    /// 视频号：元宝登录态（视频直链用）
    @State private var showingWxChannelsCookie=false
    @State private var showingYuanbaoLogin=false
    @State private var wxAuthState: WeChatChannelsAuthState = .unknown

    private var wxAuthStateText: String {
        switch wxAuthState {
        case .unknown: return "未配置"
        case .valid: return "已配置"
        case .expired: return "已失效，请更新"
        }
    }

    private func refreshWxAuthState() async {
        let state=await WeChatChannelsSession.shared.state()
        await MainActor.run { wxAuthState=state }
    }

    /// 导出最近 7 天日志：生成 txt → 交给系统分享
    private func exportLogs() {
        guard !isExportingLogs else { return }
        isExportingLogs=true
        Task {
            // 打包要读几个文件，放后台；完成后回主线程弹分享
            let url=await Task.detached(priority: .userInitiated) {
                AppLogging.writeExportFile()
            }.value
            await MainActor.run {
                isExportingLogs=false
                if let url {
                    ShareUtil().share(item: url)
                } else {
                    alertTitle="导出失败"
                    alertText="没能生成日志文件，请稍后重试"
                    showingAlert=true
                }
            }
        }
    }

    /// 复制日志目录路径（真机排查时方便直接定位文件）
    private func copyLogPath() {
        let path=AppLogging.logsDirectory.path
        ClipboardUtil().setString(path)
        alertTitle="已复制"
        alertText=path
        showingAlert=true
    }

    var body: some View {
        VStack {
            List {
                //                Section(header: Text("动态")) {
                //                    Toggle(isOn: $isDynamicShowImage) {
                //                        Text("动态是否显示图片")
                //                    }
                //                }

                if let appIcon = getAppIconImage() {
                    AppIconAndNameView(image: appIcon)
                } else {
                    Text("Failed to load app icon")
                }
                Section(header: Text("账号")) {
                    HStack {
                        Text("小红书")
                        Spacer()
                        Text(xhsStateText)
                            .foregroundStyle(xhsState == .expired ? Color.orange : Color.secondary)
                    }
                    if xhsState == .valid || xhsState == .expired {
                        Button("退出登录", role: .destructive) {
                            Task {
                                await XiaohongshuSession.shared.clear()
                                await refreshXhsLoginState()
                            }
                        }
                    }
                    if xhsState != .valid {
                        Button(xhsState == .expired ? "重新登录" : "登录小红书") {
                            // macOS 上扫码最顺（用手机扫电脑屏幕）；iPhone 上没法扫自己这块屏，
                            // 所以手机端仍以网页登录（手机号/验证码）为主，扫码放到次要入口
                            #if os(macOS)
                            showingXhsQRLogin = true
                            #else
                            showingXhsLogin = true
                            #endif
                        }
                        #if os(iOS)
                        Button("扫码登录（用另一台设备扫）") {
                            showingXhsQRLogin = true
                        }
                        #endif
                    }
                    Button("手动填写 Cookie") {
                        showingXhsCookieEdit = true
                    }
                    Text("网页登录被滑块卡住时，可以从浏览器复制 cookie 粘进来。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section(header: Text("微信视频号")) {
                    HStack {
                        Text("元宝登录态")
                        Spacer()
                        Text(wxAuthStateText)
                            .foregroundStyle(wxAuthState == .expired ? Color.orange : Color.secondary)
                    }
                    Button("元宝登录") {
                        showingYuanbaoLogin=true
                    }
                    // iPhone 宽度放不下 PC 版登录页；iPad/macOS 用全屏/宽视口才能拿到 PC 形态
                    // （sheet 只有 ~600pt，站点会判成移动端，微信登录按钮直接禁用）
                    #if os(iOS)
                    .fullScreenCover(isPresented: $showingYuanbaoLogin) {
                        YuanbaoLoginView(onSaved: { Task { await refreshWxAuthState() } })
                    }
                    #else
                    .sheet(isPresented: $showingYuanbaoLogin) {
                        YuanbaoLoginView(onSaved: { Task { await refreshWxAuthState() } })
                    }
                    #endif
                    Button("手动填写 Cookie") {
                        showingWxChannelsCookie=true
                    }
                    // sheet 挂在按钮上：同一个视图已挂三个 sheet，再加会互相干扰
                    .sheet(isPresented: $showingWxChannelsCookie) {
                        WeChatChannelsCookieView(onSaved: { Task { await refreshWxAuthState() } })
                    }
                    if wxAuthState != .unknown {
                        Button("清除元宝登录态", role: .destructive) {
                            Task {
                                await WeChatChannelsSession.shared.clear()
                                await refreshWxAuthState()
                            }
                        }
                    }
                    Text("视频号视频直链需要元宝网页登录态；Cookie 只存钥匙串，日志不打印。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Section(header: Text("日志")) {
                    Button {
                        exportLogs()
                    } label: {
                        if isExportingLogs {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("正在打包日志…")
                            }
                        } else {
                            Label("导出日志", systemImage: "doc.text.magnifyingglass")
                        }
                    }
                    .disabled(isExportingLogs)

                    Button {
                        copyLogPath()
                    } label: {
                        Label("复制日志目录", systemImage: "folder")
                    }

                    Text("导出最近 7 天完整日志（已过滤 cookie / token 一类凭据值），行格式：[时间] [级别] [分类] 内容。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section(header: Text("About")) {
                    TextItem(title: "开发者", detail: "zhihaofans")
                    TextItem(title: "Version", detail: "\(AppUtil().getAppVersion()) (\(AppUtil().getAppBuild()))" /* "0.0.1" */ )
                }
            }
            // Text("这里是设置").font(.largeTitle)
        }
        #if os(iOS)
        .navigationBarTitle("设置", displayMode: .inline)
        #else
        .navigationTitle("设置")
        #endif
        .task {
            await refreshXhsLoginState()
        }
        .sheet(isPresented: $showingXhsQRLogin) {
            XhsQRLoginView(onFinished: {
                Task { await refreshXhsLoginState() }
            }, onFallback: {
                // 二维码这条路走不通（页面改版/风控/用户扫不上）就退回可见网页登录
                showingXhsLogin = true
            })
        }
        .sheet(isPresented: $showingXhsLogin) {
            XhsLoginView(onFinished: {
                Task { await refreshXhsLoginState() }
            })
        }
        .sheet(isPresented: $showingXhsCookieEdit) {
            XhsCookieEditView(onSaved: {
                Task { await refreshXhsLoginState() }
            })
        }
        // 首次进入时读一次视频号登录态（状态在钥匙串里，不缓存在 View 上）
        .task {
            await refreshWxAuthState()
            #if DEBUG
            // 截图/手测用：直接打开元宝扫码面板
            if ProcessInfo.processInfo.arguments.contains("-openYuanbaoLogin") {
                showingYuanbaoLogin=true
            }
            #endif
        }
    }

    /// 登录态以"钥匙串里有没有 cookie"为准；真伪在解析时会由行为探测兜底
    @MainActor
    private var xhsStateText: String {
        switch xhsState {
        case .valid: return "已登录"
        case .expired: return "登录已过期"
        case .unknown: return "未登录"
        }
    }

    /// 状态以「探测结果」为准：有 cookie 不代表能用，过期了要能说出来
    @MainActor
    private func refreshXhsLoginState() async {
        xhsState = await XiaohongshuSession.shared.refreshState()
    }

    // MARK: - App 图标获取（跨平台）

    // iOS：从 Info.plist 的 CFBundleIcons 中取图标名称
    private func getAppIconName() -> String? {
        #if os(iOS)
        if let iconsDictionary = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any],
           let primaryIconsDictionary = iconsDictionary["CFBundlePrimaryIcon"] as? [String: Any],
           let iconFiles = primaryIconsDictionary["CFBundleIconFiles"] as? [String],
           let lastIcon = iconFiles.last
        {
            return lastIcon
        }
        return nil
        #else
        // macOS 不使用名称方式（直接从 NSApplication 取图标）
        return nil
        #endif
    }

    // [UPDATED] 返回跨平台图片类型
    private func getAppIconImage() -> PlatformImage? {
        #if os(iOS)
        if let iconName = getAppIconName() {
            return UIImage(named: iconName)
        }
        return nil
        #elseif os(macOS)
        // macOS：系统级获取当前 App 图标最稳
        return NSApplication.shared.applicationIconImage
        #endif
    }
}

struct AppIconAndNameView: View {
    let image: PlatformImage
    var body: some View {
        VStack(alignment: .center) {
            #if os(iOS)
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 120, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shadow(radius: 5)
            #elseif os(macOS)
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 120, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shadow(radius: 5)
            #endif

            Text(AppUtil().getAppName())
                .font(.title)
                .padding()
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

struct TextItem: View {
    var title: String
    var detail: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(detail).foregroundColor(.gray)
        }
    }
}

#Preview {
    SettingView()
}

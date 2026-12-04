//
//  YuanbaoLoginView.swift
//  Easy Swift
//
//  元宝登录面板：展示官方登录页（手机号 + 验证码；微信扫码在该网页里被站点禁用），
//  登录成功后自动收起并把 Cookie 存进钥匙串。
//

import SwiftUI
import SwiftUtils

struct YuanbaoLoginView: View {
    @Environment(\.dismiss) private var dismiss
    var onSaved: () -> Void = {}

    @StateObject private var controller=YuanbaoLoginController()
    @State private var showingManualEntry=false
    /// 页面缩放：桌面版页面在手机上太小，支持双指放大 + 工具栏按钮
    @State private var zoom: CGFloat=1

    var body: some View {
        // sheet 必须自带 NavigationStack，否则标题/工具栏不渲染（AGENTS §3.6）
        NavigationStack {
            VStack(spacing: 0) {
                statusBar
                // 固定桌面宽度再缩放：iPhone 上也能拿到 PC 版登录弹窗（含微信二维码）
                GeometryReader { geo in
                    let base=max(geo.size.width / 1280, 0.01)
                    let total=base * zoom
                    ScrollView([.horizontal, .vertical], showsIndicators: zoom > 1.05) {
                        YuanbaoLoginWebView(webView: controller.webView)
                            .frame(width: 1280, height: 900)
                            .scaleEffect(total, anchor: .topLeading)
                            .frame(width: 1280 * total, height: 900 * total, alignment: .topLeading)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .simultaneousGesture(
                        MagnificationGesture()
                            .onChanged { value in zoom=min(3.5, max(1, value)) }
                    )
                    .clipped()
                }
                    .overlay {
                        if controller.phase == .loading {
                            ProgressView("正在打开元宝登录页…")
                                .padding()
                                .glassEffect(.regular, in: .rect(cornerRadius: 12))
                        } else if let qr=controller.qrImage {
                            VStack(spacing: 10) {
                                Image(platformImage: qr)
                                    .interpolation(.none)
                                    .resizable()
                                    .aspectRatio(1, contentMode: .fit)
                                    .frame(maxWidth: 260, maxHeight: 260)
                                    .padding(12)
                                    .background(.white, in: RoundedRectangle(cornerRadius: 12))
                                Text("微信扫一扫，手机确认后自动登录")
                                    .font(.footnote)
                                Text("扫不上？二维码可能已被刷新，点右上角刷新重试")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding()
                            .glassEffect(.regular, in: .rect(cornerRadius: 16))
                        }
                    }
                footer
            }
            .setNavigationTitle("元宝登录")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        controller.stop()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    HStack(spacing: 12) {
                        Button {
                            zoom=min(3.5, zoom + 0.5)
                        } label: {
                            Label("放大", systemImage: "plus.magnifyingglass")
                        }
                        Button {
                            zoom=max(1, zoom - 0.5)
                        } label: {
                            Label("缩小", systemImage: "minus.magnifyingglass")
                        }
                        Button {
                            controller.reload()
                        } label: {
                            Label("刷新", systemImage: "arrow.clockwise")
                        }
                    }
                }
            }
            .task {
                controller.start {
                    onSaved()
                    dismiss()
                }
            }
            .onDisappear {
                controller.stop()
            }
            .sheet(isPresented: $showingManualEntry) {
                WeChatChannelsCookieView(onSaved: {
                    onSaved()
                    dismiss()
                })
            }
        }
    }

    @ViewBuilder
    private var statusBar: some View {
        HStack(spacing: 8) {
            switch controller.phase {
            case .loading:
                ProgressView().controlSize(.small)
                Text("正在加载登录页…")
            case .waitingForTap:
                Image(systemName: "phone.fill")
                Text("用手机号 + 验证码登录，登录成功后自动保存")
            case .qrReady:
                Image(systemName: "qrcode.viewfinder")
                Text("微信二维码已就绪（如页面提示环境不支持，请改用手机号登录）")
            case .success:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text("登录成功")
            case let .failed(message):
                Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                Text(message)
            }
            Spacer()
        }
        .font(.footnote)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var footer: some View {
        VStack(spacing: 4) {
            Text("这是元宝官方登录页：**用手机号 + 验证码登录**即可。\n登录后会自动检测并把 Cookie 存进本机钥匙串（用于视频号视频直链）。网页提示「当前环境不支持微信登录」属正常，扫码需用浏览器登录后「手动填写 Cookie」。")
            Button("登录页打不开？手动粘贴 Cookie") {
                showingManualEntry=true
            }
            .font(.footnote)
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
}

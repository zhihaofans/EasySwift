//
//  WeChatChannelsCookieView.swift
//  Easy Swift
//
//  填写元宝（yuanbao.tencent.com）网页登录态的 Cookie。
//
//  为什么必须手动填：视频号视频直链要走元宝接口换临时 token，而元宝登录只能靠网页 Cookie；
//  我们不做网页登录（容易撞风控），所以给一个粘贴入口，保存前先做结构校验。
//
//  安全：只认 `hy_user` / `hy_token` 两条，整串只进钥匙串；不打印、不回显已保存的值。
//

import SwiftUI
import SwiftUtils

struct WeChatChannelsCookieView: View {
    @Environment(\.dismiss) private var dismiss
    var onSaved: () -> Void = {}

    @State private var text=""
    @State private var message="粘贴元宝已登录页面里的整行 Cookie（需含 hy_user 与 hy_token）"
    @State private var isError=false
    @State private var isSaving=false

    var body: some View {
        // sheet 必须自带 NavigationStack，否则标题/工具栏不渲染（AGENTS §3.6）
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                editor

                Text(message)
                    .font(.caption)
                    .foregroundStyle(isError ? .red : .secondary)

                HStack(spacing: 8) {
                    Button {
                        save()
                    } label: {
                        if isSaving {
                            ProgressView().controlSize(.small)
                        } else {
                            Text("保存")
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(isSaving || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button("清除登录态", role: .destructive) {
                        Task {
                            await WeChatChannelsSession.shared.clear()
                            message="已清除"
                            isError=false
                            onSaved()
                        }
                    }
                    .buttonStyle(.glass)
                }

                Text("获取方式：浏览器登录 yuanbao.tencent.com → 开发者工具 → Network 里任意请求的 Cookie 整行复制。\nCookie 只保存在本机钥匙串，不会上传。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding()
            .setNavigationTitle("元宝登录态")
            .toolbar {
                ToolbarItem(placement: confirmationPlacement) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    /// Cookie 是一长串符号：不能自动大写/自动纠错（这两个修饰符只有 iOS 有）
    private var editor: some View {
        #if os(iOS)
        TextEditor(text: $text)
            .font(.system(.caption, design: .monospaced))
            .frame(minHeight: 160)
            .padding(8)
            .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 10))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        #else
        TextEditor(text: $text)
            .font(.system(.caption, design: .monospaced))
            .frame(minHeight: 160)
            .padding(8)
            .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 10))
        #endif
    }

    private func save() {
        isSaving=true
        Task {
            let ok=await WeChatChannelsSession.shared.save(cookieHeader: text)
            await MainActor.run {
                isSaving=false
                if ok {
                    message="已保存（hy_user / hy_token 已识别）"
                    isError=false
                    text=""
                    onSaved()
                } else {
                    message="保存失败：Cookie 里没有识别到 hy_user 或 hy_token"
                    isError=true
                }
            }
        }
    }

    private var confirmationPlacement: ToolbarItemPlacement {
        .confirmationAction
    }
}

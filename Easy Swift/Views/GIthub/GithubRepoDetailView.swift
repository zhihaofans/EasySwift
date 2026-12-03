//
//  GithubRepoDetailView.swift
//  Easy Swift
//
//  仓库详情页：卡片里的数据先显示（不用等网络），再用 API 补 star/fork/issue/README。
//  用 sheet 呈现而不是 push：宽屏 detail 栏没有稳定的 NavigationStack，push 在 macOS 上可能点了没反应。
//

import SwiftUI
import SwiftUtils

struct GithubRepoDetailView: View {
    let item: GithubTrendingItem

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var detail: GithubRepoDetail?
    @State private var readme: String?
    @State private var errorText: String?
    @State private var isLoading=true
    @State private var toast: String?

    private let service=GithubRepoService()

    private var landingURL: URL? {
        detail?.landingURL ?? URL(string: item.html_url)
    }

    var body: some View {
        // sheet 必须自带 NavigationStack，否则标题/工具栏不渲染（AGENTS §3.6）
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    statsRow
                    actions
                    if let detail, !detail.visibleTopics.isEmpty {
                        topicChips(detail.visibleTopics)
                    }
                    readmeSection
                    if let errorText {
                        Label(errorText, systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .padding()
            }
            .setNavigationTitle(item.name)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .task(id: item.id) { await load() }
            .overlay(alignment: .bottom) {
                if let toast {
                    Text(toast)
                        .font(.callout)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.bottom, 20)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }

    // MARK: - 头部

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            // 头像是装饰性小图，用 AsyncImage 足够；失败也不影响正文
            AsyncImage(url: URL(string: item.owner.avatar_url)) { phase in
                if let image=phase.image {
                    image.resizable().scaledToFill()
                } else {
                    Image(systemName: "person.crop.square")
                        .resizable()
                        .foregroundStyle(.secondary)
                        .padding(8)
                }
            }
            .frame(width: 56, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 4) {
                Text(item.full_name)
                    .font(.title3.weight(.semibold))
                    .textSelection(.enabled)
                if let description=item.description, !description.isEmpty {
                    Text(description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let detail, !detail.metaLine.isEmpty {
                    Text(detail.metaLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - 统计

    private var statsRow: some View {
        HStack(spacing: 0) {
            stat(title: "Star", value: detail?.stargazers_count ?? item.stargazers_count, systemImage: "star.fill")
            stat(title: "Fork", value: detail?.forks_count ?? item.forks_count, systemImage: "arrow.triangle.branch")
            stat(title: "Issue", value: detail?.open_issues_count, systemImage: "exclamationmark.circle")
            stat(title: "Watch", value: detail?.subscribers_count ?? detail?.watchers_count, systemImage: "eye")
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
    }

    private func stat(title: String, value: Int?, systemImage: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value.map(Self.compactNumber) ?? "—")
                .font(.headline)
                .contentTransition(.numericText())
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 操作

    private var actions: some View {
        VStack(spacing: 8) {
            Button {
                if let landingURL { openURL(landingURL) }
            } label: {
                Label("在浏览器打开", systemImage: "safari")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)

            HStack(spacing: 8) {
                Button {
                    copy(detail?.cloneCommand ?? "git clone \(item.html_url).git", message: "已复制克隆命令")
                } label: {
                    Label("复制克隆命令", systemImage: "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)

                Button {
                    copy(item.full_name, message: "已复制仓库名")
                } label: {
                    Label("复制仓库名", systemImage: "textformat")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            }
        }
    }

    // MARK: - 话题

    private func topicChips(_ topics: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("话题")
                .font(.caption)
                .foregroundStyle(.secondary)
            // adaptive 让窄屏自动换行，不用手算
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 6)], alignment: .leading, spacing: 6) {
                ForEach(topics, id: \.self) { topic in
                    Text(topic)
                        .font(.caption)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.quaternary, in: Capsule())
                }
            }
        }
    }

    // MARK: - README

    private var readmeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("README")
                    .font(.headline)
                if isLoading {
                    ProgressView().controlSize(.small)
                }
                Spacer()
            }
            if let readme {
                // 阅读模式：标题/列表/代码块/表格按 Markdown 渲染（复用 OhMyFile 的实现）。
                // scrolls: false —— 外层已经是 ScrollView，不能再套一层（嵌套滚动会抢手势）
                let base=URL(string: "https://raw.githubusercontent.com/\(item.full_name)/HEAD/")
                MarkdownContentView(text: readme, extended: true, scrolls: false, baseURL: base)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if !isLoading {
                Text("这个仓库没有 README（或读取失败）")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - 数据

    private func load() async {
        isLoading=true
        // 详情失败不阻塞页面：卡片本来就有名字/描述/star，先能看能打开
        do {
            detail=try await service.getRepo(fullName: item.full_name)
        } catch {
            errorText=error.localizedDescription
            debugPrint(.app, "[GitHub] 仓库详情加载失败 \(item.full_name): \(error.localizedDescription)")
        }
        readme=await service.getReadme(fullName: item.full_name)
        isLoading=false
    }

    private func copy(_ text: String, message: String) {
        ClipboardUtil().setString(text)
        withAnimation { toast=message }
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            withAnimation { toast=nil }
        }
    }

    /// 1200 → 1.2k、12000 → 12k
    static func compactNumber(_ value: Int) -> String {
        if value >= 10_000 { return "\(value / 1_000)k" }
        if value >= 1_000 { return String(format: "%.1fk", Double(value) / 1_000) }
        return "\(value)"
    }
}

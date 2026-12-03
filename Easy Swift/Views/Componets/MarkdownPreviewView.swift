//
//  MarkdownPreviewView.swift
//  Easy Swift
//
//  Markdown 阅读模式（移植自 OhMyFile 的 MarkdownContentView，渲染规则一致）：
//  标题 / 段落 / 列表（含任务列表）/ 引用 / 代码块 / 表格 / 分隔线 / 行内语法（含删除线）。
//
//  用法：
//  - 独立页面：`MarkdownPreviewView(text:extended:)`（自带 ScrollView）
//  - 嵌在别的滚动视图里：`MarkdownContentView(text:extended:scrolls: false)`，避免嵌套滚动
//

import SwiftUI

struct MarkdownPreviewView: View {
    let text: String
    var extended: Bool=true
    /// 相对路径图片的基准地址（例如 GitHub README 的 raw 仓库根）
    var baseURL: URL?

    var body: some View {
        MarkdownContentView(text: text, extended: extended, scrolls: true, baseURL: baseURL)
    }
}

struct MarkdownContentView: View {
    let text: String
    var extended: Bool=true
    /// false 时不自带 ScrollView（嵌在父级滚动视图里用，避免嵌套滚动）
    var scrolls: Bool=true
    var baseURL: URL?

    var body: some View {
        let blocks=MarkdownParser.parse(text, extended: extended)
        Group {
            if scrolls {
                ScrollView {
                    content(blocks).padding()
                }
            } else {
                content(blocks)
            }
        }
    }

    private func content(_ blocks: [MarkdownBlock]) -> some View {
        LazyVStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                MarkdownBlockView(block: block, extended: extended, baseURL: baseURL)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MarkdownBlockView: View {
    let block: MarkdownBlock
    let extended: Bool
    var baseURL: URL?

    var body: some View {
        switch block {
        case let .heading(level, text):
            Text(MarkdownInline.attributed(text, extended: extended))
                .font(headingFont(level))
                .bold()

        case let .paragraph(text):
            Text(MarkdownInline.attributed(text, extended: extended))

        case let .listItem(text, ordered, number, checked):
            HStack(alignment: .top, spacing: 6) {
                if let checked {
                    Image(systemName: checked ? "checkmark.square" : "square")
                        .foregroundStyle(.secondary)
                } else {
                    Text(ordered ? "\(number ?? 1)." : "•")
                        .foregroundStyle(.secondary)
                }

                Text(MarkdownInline.attributed(text, extended: extended))
            }

        case let .quote(text):
            HStack(alignment: .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.secondary.opacity(0.4))
                    .frame(width: 3)

                Text(MarkdownInline.attributed(text, extended: extended))
                    .foregroundStyle(.secondary)
            }

        case let .code(code, language):
            VStack(alignment: .leading, spacing: 4) {
                if let language {
                    Text(language.uppercased())
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    Text(code)
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

        case let .image(src, alt, width):
            MarkdownImageView(src: src, alt: alt, width: width, baseURL: baseURL)

        case let .table(header, rows):
            MarkdownTableView(header: header, rows: rows, extended: extended)

        case .divider:
            Divider()
        }
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: return .largeTitle
        case 2: return .title
        case 3: return .title2
        case 4: return .title3
        case 5: return .headline
        default: return .subheadline
        }
    }
}

private struct MarkdownTableView: View {
    let header: [String]
    let rows: [[String]]
    let extended: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            row(header, bold: true)
            Divider()

            ForEach(rows.indices, id: \.self) { index in
                row(rows[index], bold: false)
            }
        }
        .padding(10)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
    }

    private func row(_ cells: [String], bold: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                Text(MarkdownInline.attributed(cell, extended: extended))
                    .font(bold ? .subheadline.bold() : .subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

/// README 里的图片：支持相对路径（按 baseURL 解析），走共享缓存（同一张图不重复下载）
private struct MarkdownImageView: View {
    let src: String
    let alt: String
    let width: Int?
    var baseURL: URL?

    @State private var image: PlatformImage?
    @State private var failed=false

    private var resolvedURL: URL? {
        MarkdownParser.resolveImageURL(src: src, base: baseURL)
    }

    var body: some View {
        Group {
            if let image {
                Image(platformImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: width.map { CGFloat($0) } ?? 320)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else if failed {
                Label(alt.isEmpty ? "图片加载失败" : alt, systemImage: "photo.badge.exclamationmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.secondary.opacity(0.08))
                    .frame(width: CGFloat(width ?? 320), height: 120)
                    .overlay(ProgressView().controlSize(.small))
                    .redacted(reason: .placeholder)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: resolvedURL) {
            guard let url=resolvedURL else { failed=true; return }
            do {
                // 1200px 足够 README 展示；相对路径的图没有防盗链，referer 传 nil
                let cached=try await RemoteImageCache.shared.image(for: url, referer: nil, maxPixelSize: 1200)
                image=cached.image
            } catch is CancellationError {
                // 视图复用：保持加载态
            } catch {
                debugPrint(.app, "[Markdown] 图片加载失败 \(url.absoluteString.prefix(80)): \(error.localizedDescription)")
                failed=true
            }
        }
        .accessibilityLabel(alt)
    }
}

/// 行内 Markdown：基础用系统解析，扩展时处理 `~~删除线~~`。
private enum MarkdownInline {
    static func attributed(_ text: String, extended: Bool) -> AttributedString {
        guard extended, text.contains("~~") else {
            return base(text)
        }

        var result=AttributedString()
        var remaining=Substring(text)

        while let open=remaining.range(of: "~~"),
              let close=remaining[open.upperBound...].range(of: "~~")
        {
            result += base(String(remaining[..<open.lowerBound]))

            var struck=AttributedString(String(remaining[open.upperBound..<close.lowerBound]))
            struck.strikethroughStyle = .single
            result += struck

            remaining=remaining[close.upperBound...]
        }

        result += base(String(remaining))
        return result
    }

    private static func base(_ text: String) -> AttributedString {
        (try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(text)
    }
}

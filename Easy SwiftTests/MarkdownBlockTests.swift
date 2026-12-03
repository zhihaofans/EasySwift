//
//  MarkdownBlockTests.swift
//  Easy SwiftTests
//
//  README 阅读模式的解析器（移植自 OhMyFile）。
//  README 内容来自 GitHub 仓库，什么语法都可能出现，错一条就是"预览里少一段/整段丢失"。
//

import Foundation
import Testing

@testable import Easy_Swift

struct MarkdownBlockTests {
    @Test func headings() {
        let blocks=MarkdownParser.parse("# 一级\n## 二级\n###### 六级\n####### 七级不算", extended: false)
        #expect(blocks[0] == .heading(level: 1, text: "一级"))
        #expect(blocks[1] == .heading(level: 2, text: "二级"))
        #expect(blocks[2] == .heading(level: 6, text: "六级"))
        // 7 个 # 不是标题，会落到段落
        #expect(blocks.contains(.paragraph("####### 七级不算")))
    }

    @Test func paragraphJoinsLinesUntilBlank() {
        let blocks=MarkdownParser.parse("第一行\n第二行\n\n新段落", extended: false)
        #expect(blocks == [.paragraph("第一行\n第二行"), .paragraph("新段落")])
    }

    @Test func fencedCodeKeepsLanguage() {
        let text="""
        ```swift
        let a = 1
        ```
        后面
        """
        let blocks=MarkdownParser.parse(text, extended: false)
        #expect(blocks[0] == .code("let a = 1", language: "swift"))
        #expect(blocks[1] == .paragraph("后面"))
    }

    /// 未闭合的 ``` 不能吞掉后面的内容：按"到文件末尾都是代码"处理，且不能死循环/崩溃
    @Test func unclosedFenceDoesNotCrash() {
        let blocks=MarkdownParser.parse("```\nline1\nline2", extended: false)
        #expect(blocks == [.code("line1\nline2", language: nil)])
    }

    @Test func lists() {
        let text="- 苹果\n* 香蕉\n+ 橙子\n1. 第一\n2) 不算"
        let blocks=MarkdownParser.parse(text, extended: false)
        #expect(blocks[0] == .listItem(text: "苹果", ordered: false, number: nil, checked: nil))
        #expect(blocks[1] == .listItem(text: "香蕉", ordered: false, number: nil, checked: nil))
        #expect(blocks[2] == .listItem(text: "橙子", ordered: false, number: nil, checked: nil))
        #expect(blocks[3] == .listItem(text: "第一", ordered: true, number: 1, checked: nil))
        #expect(blocks.contains(.paragraph("2) 不算")))
    }

    @Test func taskListOnlyWhenExtended() {
        let text="- [ ] 待办\n- [x] 已完成"
        let basic=MarkdownParser.parse(text, extended: false)
        #expect(basic[0] == .listItem(text: "[ ] 待办", ordered: false, number: nil, checked: nil))

        let extended=MarkdownParser.parse(text, extended: true)
        #expect(extended[0] == .listItem(text: "待办", ordered: false, number: nil, checked: false))
        #expect(extended[1] == .listItem(text: "已完成", ordered: false, number: nil, checked: true))
    }

    @Test func quoteAndDivider() {
        let blocks=MarkdownParser.parse("> 引用一行\n---", extended: false)
        #expect(blocks == [.quote("引用一行"), .divider])
    }

    @Test func tableOnlyWhenExtended() {
        let text="""
        | 名称 | 值 |
        | --- | --- |
        | a | 1 |
        | b | 2 |
        """
        let extended=MarkdownParser.parse(text, extended: true)
        #expect(extended == [.table(header: ["名称", "值"], rows: [["a", "1"], ["b", "2"]])])

        let basic=MarkdownParser.parse(text, extended: false)
        #expect(!basic.contains { if case .table = $0 { return true }; return false })
    }

    /// 真实 README 开头（徽章/图片/链接混排）不能崩、不能整段丢失
    @Test func realWorldReadmePrefix() {
        let readme="""
        # EasySwift

        [![CI](https://example.com/badge.svg)](https://example.com/ci)

        > 一个小工具集

        - [x] 收件箱
        - [ ] 更多

        ```bash
        git clone https://github.com/zhihaofans/EasySwift.git
        ```
        """
        let blocks=MarkdownParser.parse(readme, extended: true)
        #expect(blocks.first == .heading(level: 1, text: "EasySwift"))
        #expect(blocks.contains(.quote("一个小工具集")))
        #expect(blocks.contains(.code("git clone https://github.com/zhihaofans/EasySwift.git", language: "bash")))
        #expect(blocks.contains(.listItem(text: "收件箱", ordered: false, number: nil, checked: true)))
        #expect(blocks.contains(.listItem(text: "更多", ordered: false, number: nil, checked: false)))
    }
}

// MARK: - 图片块（README 最常见的真实写法）

struct MarkdownImageBlockTests {
    @Test func markdownImageLine() {
        let block=MarkdownParser.imageBlock(from: "![截图](screenshots/home.png)")
        #expect(block == .image(src: "screenshots/home.png", alt: "截图", width: nil))
    }

    /// GitHub README 大量使用 HTML img（带 width / alt）
    @Test func htmlImageLine() {
        let block=MarkdownParser.imageBlock(from: #"<img src="screenshots/home.png" width="300" alt="Easy Swift">"#)
        #expect(block == .image(src: "screenshots/home.png", alt: "Easy Swift", width: 300))
    }

    @Test func htmlImageSingleQuotes() {
        let block=MarkdownParser.imageBlock(from: "<img width='420' src='a.png'>")
        #expect(block == .image(src: "a.png", alt: "", width: 420))
    }

    @Test func plainTextIsNotImage() {
        #expect(MarkdownParser.imageBlock(from: "普通文本") == nil)
        #expect(MarkdownParser.imageBlock(from: "<img>") == nil)
        #expect(MarkdownParser.imageBlock(from: "![](a.png)".replacingOccurrences(of: "a.png", with: "")) == nil)
    }

    /// 相对路径要拼到 raw 仓库根；绝对 URL 不能被改写
    @Test func resolveRelativeAndAbsoluteURLs() {
        let base=URL(string: "https://raw.githubusercontent.com/zhihaofans/EasySwift/HEAD/")!
        #expect(MarkdownParser.resolveImageURL(src: "screenshots/a.png", base: base)?.absoluteString
                == "https://raw.githubusercontent.com/zhihaofans/EasySwift/HEAD/screenshots/a.png")
        #expect(MarkdownParser.resolveImageURL(src: "/screenshots/a.png", base: base)?.absoluteString
                == "https://raw.githubusercontent.com/zhihaofans/EasySwift/HEAD/screenshots/a.png")
        #expect(MarkdownParser.resolveImageURL(src: "https://example.com/a.png", base: base)?.absoluteString
                == "https://example.com/a.png")
        #expect(MarkdownParser.resolveImageURL(src: "a.png", base: nil) == nil)
        #expect(MarkdownParser.resolveImageURL(src: "  ", base: base) == nil)
    }

    /// 整段 README 里图片行不能把相邻文字吞成图片
    @Test func imageLineInsideDocument() {
        let readme="""
        # 标题

        <img src="a.png" width="300">

        图片后的文字
        """
        let blocks=MarkdownParser.parse(readme, extended: true)
        #expect(blocks[0] == .heading(level: 1, text: "标题"))
        #expect(blocks[1] == .image(src: "a.png", alt: "", width: 300))
        #expect(blocks[2] == .paragraph("图片后的文字"))
    }
}

// MARK: - HTML 混排（GitHub README 真实情况）

struct MarkdownHTMLNormalizeTests {
    /// 截图里的问题：`<div align="center">` 原样显示
    @Test func containerTagsAreRemoved() {
        let text="""
        <div align="center">

        # 标题

        </div>
        """
        let blocks=MarkdownParser.parse(text, extended: true)
        #expect(blocks == [.heading(level: 1, text: "标题")])
    }

    @Test func anchorBecomesLink() {
        let blocks=MarkdownParser.parse(#"<a href="https://example.com">English</a>"#, extended: true)
        #expect(blocks == [.paragraph("[English](https://example.com)")])
    }

    @Test func inlineTagsKeepText() {
        let blocks=MarkdownParser.parse("<b>粗体</b>和<code>代码</code>", extended: true)
        #expect(blocks == [.paragraph("粗体和代码")])
    }

    @Test func breakBecomesNewline() {
        let blocks=MarkdownParser.parse("第一行<br>第二行", extended: true)
        #expect(blocks == [.paragraph("第一行\n第二行")])
    }

    /// 代码块里的 HTML 必须原样保留（不能被规范化掉）
    @Test func htmlInsideCodeFenceIsUntouched() {
        let text="""
        ```html
        <div align="center">示例</div>
        ```
        """
        let blocks=MarkdownParser.parse(text, extended: true)
        #expect(blocks == [.code(#"<div align="center">示例</div>"#, language: "html")])
    }

    @Test func entitiesAreDecoded() {
        let blocks=MarkdownParser.parse("a&nbsp;b &amp; c", extended: true)
        #expect(blocks == [.paragraph("a b & c")])
    }

    @Test func pictureKeepsImg() {
        let text="""
        <picture>
        <source srcset="a.webp" type="image/webp">
        <img src="a.png" alt="图">
        </picture>
        """
        let blocks=MarkdownParser.parse(text, extended: true)
        #expect(blocks == [.image(src: "a.png", alt: "图", width: nil)])
    }
}

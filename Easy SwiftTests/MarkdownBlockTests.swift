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

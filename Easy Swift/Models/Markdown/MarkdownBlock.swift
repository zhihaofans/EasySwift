//
//  MarkdownBlock.swift
//  Easy Swift
//
//  轻量 Markdown 块解析（移植自 OhMyFile，行为保持一致）：
//  基础语法 + 可选扩展（表格 / 任务列表）。
//  纯内核代码：不依赖 SwiftUI / UIKit，所以能直接写单元测试。
//

import Foundation


enum MarkdownBlock: Equatable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case listItem(text: String, ordered: Bool, number: Int?, checked: Bool?)
    case quote(String)
    case code(String, language: String?)
    /// 图片：README 里常见两种写法——`![alt](path)` 与 HTML `<img src="path" width="300">`
    case image(src: String, alt: String, width: Int?)
    case table(header: [String], rows: [[String]])
    case divider
}

enum MarkdownParser {
    static func parse(_ text: String, extended: Bool) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        let lines = normalizeHTML(text).components(separatedBy: .newlines)

        var index = 0
        var paragraph: [String] = []

        func flushParagraph() {
            guard !paragraph.isEmpty else { return }
            blocks.append(.paragraph(paragraph.joined(separator: "\n")))
            paragraph.removeAll()
        }

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                flushParagraph()
                let language = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                index += 1

                while index < lines.count {
                    let codeLine = lines[index]
                    if codeLine.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                        index += 1
                        break
                    }
                    codeLines.append(codeLine)
                    index += 1
                }

                blocks.append(.code(codeLines.joined(separator: "\n"), language: language.isEmpty ? nil : language))
                continue
            }

            if trimmed.isEmpty {
                flushParagraph()
                index += 1
                continue
            }

            if let image = imageBlock(from: trimmed) {
                flushParagraph()
                blocks.append(image)
                index += 1
                continue
            }

            if let level = headingLevel(of: trimmed) {
                flushParagraph()
                let content = String(trimmed.dropFirst(level)).trimmingCharacters(in: .whitespaces)
                blocks.append(.heading(level: level, text: content))
                index += 1
                continue
            }

            if isDivider(trimmed) {
                flushParagraph()
                blocks.append(.divider)
                index += 1
                continue
            }

            if trimmed.hasPrefix(">") {
                flushParagraph()
                let content = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)
                blocks.append(.quote(content))
                index += 1
                continue
            }

            if let item = listItem(from: line, extended: extended) {
                flushParagraph()
                blocks.append(item)
                index += 1
                continue
            }

            if extended, let table = table(from: lines, at: &index) {
                flushParagraph()
                blocks.append(table)
                continue
            }

            paragraph.append(trimmed)
            index += 1
        }

        flushParagraph()
        return blocks
    }

    /// GitHub README 里大量混排 HTML（`<div align="center">`、`<a>`、`<br>`、`<picture>`）。
    /// 不处理的话这些标签会原样出现在正文里。规则：
    /// - 代码块（``` 之间）原样保留，不做任何替换
    /// - `<img>` 留给 `imageBlock` 处理
    /// - `<a href>` → Markdown 链接；`<summary>` → 加粗；`<br>` → 换行
    /// - 其余**已知** HTML 标签只去掉标签本身，保留内部文字
    /// - 整行只剩标签的（如 `<div>` / `</div>`）变成空行，不会把段落连成一片
    static func normalizeHTML(_ text: String) -> String {
        var result: [String]=[]
        var inFence=false
        for line in text.components(separatedBy: .newlines) {
            let trimmed=line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                inFence.toggle()
                result.append(line)
                continue
            }
            if inFence {
                result.append(line)
                continue
            }
            let normalized=normalizeHTMLLine(line)
            // 纯标签行（去掉后为空、原文非空）→ 空行，避免段落被错误合并
            result.append(normalized.trimmingCharacters(in: .whitespaces).isEmpty && !trimmed.isEmpty ? "" : normalized)
        }
        return result.joined(separator: "\n")
    }

    private static func normalizeHTMLLine(_ line: String) -> String {
        var text=line

        // <a href="url" ...>文字</a> → [文字](url)
        text=replace(#"<a\s+[^>]*?href=["']([^"']+)["'][^>]*>(.*?)</a>"#,
                     in: text,
                     with: "[$2]($1)")

        // <summary>标题</summary> → **标题**
        text=replace(#"<summary[^>]*>(.*?)</summary>"#, in: text, with: "**$1**")

        // 换行
        text=replace(#"<br\s*/?>"#, in: text, with: "\n")

        // 其余已知标签：只去标签、保留文字
        let tags=["div", "p", "center", "details", "picture", "source", "figure", "figcaption",
                  "b", "strong", "i", "em", "code", "kbd", "sub", "sup", "span", "u", "s", "del",
                  "h1", "h2", "h3", "h4", "h5", "h6", "ul", "ol", "li",
                  "table", "thead", "tbody", "tr", "td", "th", "hr"]
        for tag in tags {
            text=replace(#"<\s*/?\s*"# + tag + #"\b[^>]*>"#, in: text, with: "")
        }

        // 常见实体
        let entities=["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'"]
        for (entity, value) in entities {
            text=text.replacingOccurrences(of: entity, with: value)
        }
        return text
    }

    private static func replace(_ pattern: String, in text: String, with template: String) -> String {
        guard let regex=try? NSRegularExpression(pattern: pattern,
                                                 options: [.caseInsensitive, .dotMatchesLineSeparators])
        else { return text }
        let range=NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }

    /// 整行图片：Markdown `![alt](src)` 或 HTML `<img ... src="..." ...>`
    static func imageBlock(from line: String) -> MarkdownBlock? {
        let trimmed=line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.hasPrefix("!["),
           let closeAlt=trimmed.firstIndex(of: "]"),
           trimmed.index(after: closeAlt) < trimmed.endIndex,
           trimmed[trimmed.index(after: closeAlt)] == "(",
           let closeParen=trimmed.lastIndex(of: ")"),
           closeParen > closeAlt
        {
            let alt=String(trimmed[trimmed.index(trimmed.startIndex, offsetBy: 2)..<closeAlt])
            let src=String(trimmed[trimmed.index(closeAlt, offsetBy: 2)..<closeParen])
            guard !src.isEmpty else { return nil }
            return .image(src: src, alt: alt, width: nil)
        }

        if trimmed.lowercased().hasPrefix("<img") {
            guard let src=htmlAttribute("src", in: trimmed) else { return nil }
            let alt=htmlAttribute("alt", in: trimmed) ?? ""
            let width=htmlAttribute("width", in: trimmed).flatMap { Int($0) }
            return .image(src: src, alt: alt, width: width)
        }
        return nil
    }

    /// 图片地址解析：绝对 URL 原样返回；相对路径按 `base` 拼接（GitHub README 的图通常是相对路径）
    static func resolveImageURL(src: String, base: URL?) -> URL? {
        let trimmed=src.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        if let url=URL(string: trimmed), url.scheme != nil { return url }
        guard let base else { return nil }
        let path=trimmed.hasPrefix("/") ? String(trimmed.dropFirst()) : trimmed
        return base.appendingPathComponent(path)
    }

    /// 从 HTML 标签里取属性值；`\"` 与 `'` 两种引号都支持
    static func htmlAttribute(_ name: String, in tag: String) -> String? {
        for quote in ["\"", "'"] {
            let pattern=name + "=" + quote
            guard let start=tag.range(of: pattern, options: .caseInsensitive) else { continue }
            let rest=tag[start.upperBound...]
            guard let end=rest.firstIndex(of: Character(quote)) else { continue }
            let value=String(rest[..<end]).trimmingCharacters(in: .whitespaces)
            if !value.isEmpty { return value }
        }
        return nil
    }

    private static func headingLevel(of line: String) -> Int? {
        var level = 0

        for character in line {
            if character == "#" {
                level += 1
            } else {
                break
            }
        }

        guard (1...6).contains(level) else { return nil }
        let rest = line.dropFirst(level)
        guard rest.first == " " else { return nil }
        return level
    }

    private static func isDivider(_ line: String) -> Bool {
        let compact = line.replacingOccurrences(of: " ", with: "")
        guard compact.count >= 3 else { return false }
        return compact.allSatisfy { $0 == "-" }
            || compact.allSatisfy { $0 == "*" }
            || compact.allSatisfy { $0 == "_" }
    }

    private static func listItem(from line: String, extended: Bool) -> MarkdownBlock? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)

        if let first = trimmed.first, ["-", "*", "+"].contains(first) {
            let rest = trimmed.dropFirst()
            guard rest.first == " " else { return nil }
            var content = String(rest.dropFirst()).trimmingCharacters(in: .whitespaces)

            var checked: Bool?
            if extended, content.hasPrefix("[ ] ") {
                checked = false
                content = String(content.dropFirst(4))
            } else if extended, content.lowercased().hasPrefix("[x] ") {
                checked = true
                content = String(content.dropFirst(4))
            }

            return .listItem(text: content, ordered: false, number: nil, checked: checked)
        }

        let digits = trimmed.prefix { $0.isNumber }
        guard !digits.isEmpty, let number = Int(digits) else { return nil }
        let rest = trimmed.dropFirst(digits.count)
        guard rest.first == ".", rest.dropFirst().first == " " else { return nil }

        let content = String(rest.dropFirst(2)).trimmingCharacters(in: .whitespaces)
        return .listItem(text: content, ordered: true, number: number, checked: nil)
    }

    private static func table(
        from lines: [String],
        at index: inout Int
    ) -> MarkdownBlock? {
        guard index + 1 < lines.count else { return nil }

        let headerLine = lines[index]
        let separatorLine = lines[index + 1]

        guard headerLine.contains("|"), isTableSeparator(separatorLine) else { return nil }

        let header = tableCells(headerLine)
        guard !header.isEmpty else { return nil }

        var rows: [[String]] = []
        var rowIndex = index + 2

        while rowIndex < lines.count {
            let line = lines[rowIndex]
            guard line.contains("|"), !line.trimmingCharacters(in: .whitespaces).isEmpty else { break }
            rows.append(tableCells(line))
            rowIndex += 1
        }

        index = rowIndex
        return .table(header: header, rows: rows)
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let cells = tableCells(line)
        guard !cells.isEmpty else { return false }

        return cells.allSatisfy { cell in
            let trimmed = cell.trimmingCharacters(in: .whitespaces)
            let withoutColons = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: ":"))
            return !withoutColons.isEmpty && withoutColons.allSatisfy { $0 == "-" }
        }
    }

    private static func tableCells(_ line: String) -> [String] {
        var content = line.trimmingCharacters(in: .whitespaces)
        if content.hasPrefix("|") {
            content.removeFirst()
        }
        if content.hasSuffix("|") {
            content.removeLast()
        }

        return content
            .split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }
}

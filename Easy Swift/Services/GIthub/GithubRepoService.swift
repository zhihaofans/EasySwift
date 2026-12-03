//
//  GithubRepoService.swift
//  Easy Swift
//
//  仓库详情与 README。走项目统一的 `HttpUtil`（回调固定在主队列），这里桥成 async。
//
//  注意：`HttpUtil` 只看网络层结果，**不分 HTTP 状态码** —— 401/404/限流时也会走 callback。
//  所以错误要先尝试解码响应体里的 `message` 字段来分类，不能把"解码失败"一律当成网络故障。
//

import Foundation
import SwiftUtils

enum GithubRepoError: LocalizedError, Equatable {
    case notFound
    case unauthorized
    case rateLimited
    case network(String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .notFound: return "仓库不存在或已删除"
        case .unauthorized: return "GitHub 登录已失效，请到设置里重新填写 Token"
        case .rateLimited: return "GitHub 接口限流（未登录每小时 60 次），稍后再试或先登录"
        case let .network(message): return "网络请求失败：\(message)"
        case let .decoding(message): return "响应解析失败：\(message)"
        }
    }
}

struct GithubRepoService {
    private let login=GithubLoginService()

    /// 仓库详情
    func getRepo(fullName: String, token: String? = nil) async throws -> GithubRepoDetail {
        let body=try await get("https://api.github.com/repos/\(fullName)",
                               accept: "application/vnd.github+json",
                               token: token ?? login.getAccessToken())
        do {
            return try JSONDecoder().decode(GithubRepoDetail.self, from: Data(body.utf8))
        } catch {
            // 先看响应体是不是 GitHub 的错误 JSON，再决定报什么
            if let mapped=Self.mapErrorBody(body) { throw mapped }
            throw GithubRepoError.decoding(error.localizedDescription)
        }
    }

    /// README 原文。没有 README 时返回 nil，而不是报错。
    ///
    /// 三条路，按成本从低到高：
    /// 1. API（`/repos/{full}/readme`，有 token 时限流额度高）；
    /// 2. 兼容 API 返回 JSON 元数据的情况（`content` 是 base64）—— 说明 Accept 没生效；
    /// 3. **raw.githubusercontent.com/{full}/HEAD/README.md** 兜底：不走 API 限流，
    ///    未登录时 API 很容易撞 60 次/小时的上限（实测本机 IP 已被限流 403）。
    func getReadme(fullName: String, token: String? = nil) async -> String? {
        let credential=token ?? login.getAccessToken()

        if let body=try? await get("https://api.github.com/repos/\(fullName)/readme",
                                   accept: "application/vnd.github.raw+json",
                                   token: credential),
           let text=Self.decodeReadme(body), !text.isEmpty
        {
            debugPrint(.app, "[GitHub] README 来自 API \(fullName)，\(text.count) 字符")
            return text
        }

        for name in ["README.md", "README.MD", "Readme.md"] {
            let raw="https://raw.githubusercontent.com/\(fullName)/HEAD/\(name)"
            guard let body=try? await get(raw, accept: "*/*", token: ""),
                  let text=Self.decodeReadme(body), !text.isEmpty
            else { continue }
            debugPrint(.app, "[GitHub] README 来自 raw（\(name)）\(fullName)，\(text.count) 字符")
            return text
        }

        debugPrint(.app, "[GitHub] README 未获取到 \(fullName)")
        return nil
    }

    /// 把响应体还原成 Markdown 文本：
    /// - 正常：本身就是原文
    /// - API 返回了 JSON 元数据（Accept 未生效）：`content` 是 base64，解出来
    /// - API 错误 / raw 的 `404: Not Found`：nil
    static func decodeReadme(_ body: String) -> String? {
        let trimmed=body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("404:") || trimmed.hasPrefix("Not Found") { return nil }

        if trimmed.hasPrefix("{"), let data=trimmed.data(using: .utf8),
           let object=try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        {
            if object["message"] is String { return nil } // API 错误体
            if let content=object["content"] as? String,
               (object["encoding"] as? String)?.lowercased() == "base64"
            {
                let cleaned=content.filter { !$0.isWhitespace }
                guard let decoded=Data(base64Encoded: cleaned),
                      let text=String(data: decoded, encoding: .utf8)
                else { return nil }
                return text
            }
            // 其它 JSON：可能是仓库里真正的 README.json，原样返回
            return trimmed
        }
        return body
    }

    private static let userAgent="EasySwift (iOS/macOS)"

    // MARK: - 请求与错误分类

    private func get(_ url: String, accept: String, token: String) async throws -> String {
        // HttpUtil.setHeader 是"整体替换"，不补 UA 会丢掉默认头；
        // GitHub API 与 raw.githubusercontent 都要求 UA
        var headers=["User-Agent": Self.userAgent,
                     "Accept": accept,
                     "X-GitHub-Api-Version": "2022-11-28"]
        if !token.isEmpty {
            headers["Authorization"]="Bearer \(token)"
        }

        let http=HttpUtil()
        http.setHeader(headers)

        let gate=ResumeOnceGate()
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            http.get(url) { value in
                guard gate.tryResume() else { return }
                continuation.resume(returning: value)
            } fail: { error in
                guard gate.tryResume() else { return }
                continuation.resume(throwing: GithubRepoError.network(error))
            }
        }
    }

    /// GitHub 的错误响应是 `{"message":"Not Found",...}`；能认出来就返回具体类型
    static func mapErrorBody(_ body: String) -> GithubRepoError? {
        guard let data=body.data(using: .utf8),
              let object=try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let message=object["message"] as? String
        else { return nil }

        let lower=message.lowercased()
        if lower.contains("not found") { return .notFound }
        if lower.contains("bad credentials") || lower.contains("requires authentication") { return .unauthorized }
        if lower.contains("rate limit") { return .rateLimited }
        // 其它 message 也当接口错误，别让用户看到"解码失败"
        return .network(message)
    }
}

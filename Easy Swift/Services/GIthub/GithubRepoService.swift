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

    /// README 原文（raw）。没有 README 时返回 nil，而不是报错
    func getReadme(fullName: String, token: String? = nil) async -> String? {
        do {
            let body=try await get("https://api.github.com/repos/\(fullName)/readme",
                                   accept: "application/vnd.github.raw+json",
                                   token: token ?? login.getAccessToken())
            if Self.mapErrorBody(body) != nil { return nil }
            return body.isEmpty ? nil : body
        } catch {
            debugPrint(.app, "[GitHub] README 获取失败 \(fullName): \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - 请求与错误分类

    private func get(_ url: String, accept: String, token: String) async throws -> String {
        var headers=["Accept": accept, "X-GitHub-Api-Version": "2022-11-28"]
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

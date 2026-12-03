//
//  GithubRepoDetailModel.swift
//  Easy Swift
//
//  `GET /repos/{owner}/{name}` 的响应子集：只取详情页要展示的字段。
//  字段都是显式的——接口多返回的字段能少就少，解码失败时更容易定位。
//

import Foundation

struct GithubRepoDetail: Codable {
    let id: Int
    let name: String
    let full_name: String
    let description: String?
    let html_url: String
    let homepage: String?
    let language: String?
    let stargazers_count: Int
    let watchers_count: Int
    let forks_count: Int
    let open_issues_count: Int
    let subscribers_count: Int?
    let clone_url: String
    let ssh_url: String
    let default_branch: String
    let topics: [String]?
    let license: GithubTrendingItemLicense?
    let archived: Bool?
    let created_at: String?
    let updated_at: String?
    let pushed_at: String?

    /// 复制给用户用的克隆命令
    var cloneCommand: String {
        "git clone \(clone_url)"
    }

    /// 仓库主页（优先 html_url，其次按 full_name 拼）
    var landingURL: URL? {
        URL(string: html_url) ?? URL(string: "https://github.com/\(full_name)")
    }

    /// 语言 + 许可证的展示文本
    var metaLine: String {
        var parts: [String]=[]
        if let language, !language.isEmpty { parts.append(language) }
        if let license, !license.name.isEmpty { parts.append(license.name) }
        if archived == true { parts.append("已归档") }
        if let branch=default_branch.isEmpty ? nil : default_branch { parts.append("默认分支 \(branch)") }
        return parts.joined(separator: " · ")
    }

    /// 话题列表（空数组或 nil 都当没有）
    var visibleTopics: [String] {
        (topics ?? []).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}

//
//  GithubTrendingModel.swift
//  Easy Swift
//
//  Created by zzh on 2025/1/14.
//

import Foundation

struct GithubTrendingResult: Codable {
    let total_count: Int
    let incomplete_results: Bool
    let items: [GithubTrendingItem]
}

struct GithubTrendingItem: Codable, Identifiable {
    let id: Int
    let name: String
    let full_name: String
    let description: String?
    let html_url: String
    let stargazers_count: Int
    let forks_count: Int
    let language: String?
    let owner: GithubTrendingItemOwner
    let license: GithubTrendingItemLicense?
}

struct GithubTrendingItemLicense: Codable {
    let key: String
    let name: String
    let spdx_id: String
    let url: String?
    let node_id: String
}

struct GithubTrendingItemOwner: Codable {
    let login: String
    let id: Int
    let avatar_url: String
    let html_url: String
    let type: String
}

extension GithubTrendingItem {
    /// 骨架屏用：字段都填上，渲染出来与真实卡片**同尺寸同结构**，
    /// 外层只加 `.redacted(reason: .placeholder)`；不要另写一套卡片外壳（padding/材质会不一致）。
    static let skeleton=GithubTrendingItem(
        id: -1,
        name: "repository-name",
        full_name: "owner/repository-name",
        description: "这里是一句两行的仓库描述，用来撑出与真实卡片一致的高度。",
        html_url: "https://github.com",
        stargazers_count: 1_200,
        forks_count: 345,
        language: "Swift",
        owner: GithubTrendingItemOwner(login: "owner",
                                       id: -1,
                                       avatar_url: "",
                                       html_url: "https://github.com",
                                       type: "User"),
        license: nil
    )
}

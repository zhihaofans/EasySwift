//
//  GithubRepoDetailTests.swift
//  Easy SwiftTests
//
//  仓库详情页的数据层：接口字段解码、错误体分类、克隆命令与展示文本。
//

import Foundation
import Testing

@testable import Easy_Swift

struct GithubRepoDetailTests {
    private let fullJSON = """
    {
      "id": 1,
      "name": "EasySwift",
      "full_name": "zhihaofans/EasySwift",
      "description": "一个小工具集",
      "html_url": "https://github.com/zhihaofans/EasySwift",
      "homepage": "https://example.com",
      "language": "Swift",
      "stargazers_count": 1234,
      "watchers_count": 1234,
      "forks_count": 56,
      "open_issues_count": 7,
      "subscribers_count": 12,
      "clone_url": "https://github.com/zhihaofans/EasySwift.git",
      "ssh_url": "git@github.com:zhihaofans/EasySwift.git",
      "default_branch": "master",
      "topics": ["swift", "swiftui", " "],
      "license": {"key": "mit", "name": "MIT License", "spdx_id": "MIT", "node_id": "x"},
      "archived": false,
      "created_at": "2024-01-01T00:00:00Z",
      "updated_at": "2026-01-01T00:00:00Z",
      "pushed_at": "2026-01-02T00:00:00Z"
    }
    """

    private func decode(_ json: String) throws -> GithubRepoDetail {
        try JSONDecoder().decode(GithubRepoDetail.self, from: Data(json.utf8))
    }

    @Test func decodesFullPayload() throws {
        let detail=try decode(fullJSON)
        #expect(detail.full_name == "zhihaofans/EasySwift")
        #expect(detail.stargazers_count == 1234)
        #expect(detail.subscribers_count == 12)
        #expect(detail.license?.name == "MIT License")
        #expect(detail.cloneCommand == "git clone https://github.com/zhihaofans/EasySwift.git")
        #expect(detail.landingURL?.absoluteString == "https://github.com/zhihaofans/EasySwift")
        #expect(detail.metaLine.contains("Swift"))
        #expect(detail.metaLine.contains("MIT License"))
        #expect(detail.metaLine.contains("默认分支 master"))
    }

    /// 可选字段缺失（GitHub 对部分仓库不返回 topics / license / subscribers_count）
    @Test func decodesMinimalPayload() throws {
        let json = """
        {"id":2,"name":"x","full_name":"a/x","description":null,"html_url":"https://github.com/a/x",
         "language":null,"stargazers_count":0,"watchers_count":0,"forks_count":0,"open_issues_count":0,
         "clone_url":"https://github.com/a/x.git","ssh_url":"git@github.com:a/x.git","default_branch":"main"}
        """
        let detail=try decode(json)
        #expect(detail.visibleTopics.isEmpty)
        #expect(detail.license == nil)
        #expect(detail.metaLine == "默认分支 main")
    }

    /// 话题去掉空白项
    @Test func topicsFilterBlank() throws {
        let detail=try decode(fullJSON)
        #expect(detail.visibleTopics == ["swift", "swiftui"])
    }

    @Test func errorBodyMapping() {
        #expect(GithubRepoService.mapErrorBody(#"{"message":"Not Found"}"#) == .notFound)
        #expect(GithubRepoService.mapErrorBody(#"{"message":"Bad credentials"}"#) == .unauthorized)
        #expect(GithubRepoService.mapErrorBody(#"{"message":"API rate limit exceeded for 1.2.3.4"}"#) == .rateLimited)
        #expect(GithubRepoService.mapErrorBody(#"{"message":"Something odd"}"#) == .network("Something odd"))
        #expect(GithubRepoService.mapErrorBody("not json") == nil)
        #expect(GithubRepoService.mapErrorBody(#"{"other":1}"#) == nil)
    }

    @Test func compactNumbers() {
        #expect(GithubRepoDetailView.compactNumber(999) == "999")
        #expect(GithubRepoDetailView.compactNumber(1234) == "1.2k")
        #expect(GithubRepoDetailView.compactNumber(12_345) == "12k")
        #expect(GithubRepoDetailView.compactNumber(0) == "0")
    }
}

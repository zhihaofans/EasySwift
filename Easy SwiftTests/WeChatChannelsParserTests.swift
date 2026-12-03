//
//  WeChatChannelsParserTests.swift
//  Easy SwiftTests
//
//  视频号公开元数据解析：短码抽取、请求体、响应映射、不可播放判定。
//  视频直链需要元宝登录态（见 TODO），这里只覆盖无需登录的部分。
//

import Foundation
import Testing

@testable import Easy_Swift

struct WeChatChannelsParserTests {
    private let parser=WeChatChannelsParser()

    // MARK: - 短码抽取

    @Test func parsesShortLink() {
        let url=URL(string: "https://weixin.qq.com/sph/AbC123xyz")!
        #expect(WeChatChannelsParser.shortCode(from: url) == "AbC123xyz")
        #expect(parser.canParse(url))
    }

    @Test func parsesPreviewPage() {
        let url=URL(string: "https://channels.weixin.qq.com/finder-preview/pages/sph?id=AbC123xyz")!
        #expect(WeChatChannelsParser.shortCode(from: url) == "AbC123xyz")
        #expect(parser.canParse(url))
    }

    @Test func ignoresOtherHosts() {
        #expect(!parser.canParse(URL(string: "https://www.douyin.com/video/1")!))
        #expect(!parser.canParse(URL(string: "https://example.com/sph/abc123")!))
    }

    @Test func rejectsBadCodes() {
        #expect(!parser.canParse(URL(string: "https://weixin.qq.com/sph/short")!))       // 太短
        #expect(!parser.canParse(URL(string: "https://weixin.qq.com/sph/abc-123456")!))  // 含非法字符
    }

    // MARK: - 请求

    @Test func requestBodyShape() {
        let body=WeChatChannelsParser.requestBody(code: "AbC123xyz")
        #expect(body["shortUri"] as? String == "AbC123xyz")
        #expect((body["baseReq"] as? [String: String])?["generalToken"] == "")
    }

    @Test func previewPageURLIsBuiltFromCode() throws {
        let url=try #require(WeChatChannelsParser.previewPageURL(code: "AbC123xyz"))
        #expect(url.absoluteString == "https://channels.weixin.qq.com/finder-preview/pages/sph?id=AbC123xyz")
    }

    // MARK: - 响应映射

    private let pageURL=URL(string: "https://channels.weixin.qq.com/finder-preview/pages/sph?id=AbC123xyz")!

    @Test func mapsImageContent() throws {
        let json="""
        {"errCode":0,"errMsg":"","data":{
          "authorInfo":{"nickname":"某某作者"},
          "feedInfo":{"description":"今天的图","createtime":1764000000,"mediaType":2,
            "picInfo":[{"url":"https://finder.video.qq.com/a.jpg"},{"url":"https://finder.video.qq.com/b.jpg"}]}}}
        """
        let payload=try #require(WeChatChannelsParser.decode(body: json))
        let result=try WeChatChannelsParser.makeResult(payload.data, code: "AbC123xyz", previewURL: pageURL)
        #expect(result.title == "今天的图")
        #expect(result.images.count == 2)
        #expect(result.videos.isEmpty)
        #expect(result.notice?.contains("某某作者") == true)
    }

    /// 视频：公开接口没有直链 → 只展示封面并提示，而不是报错
    @Test func mapsVideoContentToCoverOnly() throws {
        let json="""
        {"errCode":0,"data":{
          "authorInfo":{"nickname":"作者A"},
          "feedInfo":{"description":"视频标题","mediaType":4,"coverUrl":"https://finder.video.qq.com/cover.jpg"}}}
        """
        let payload=try #require(WeChatChannelsParser.decode(body: json))
        let result=try WeChatChannelsParser.makeResult(payload.data, code: "AbC123xyz", previewURL: pageURL)
        #expect(result.images.map(\.absoluteString) == ["https://finder.video.qq.com/cover.jpg"])
        #expect(result.notice?.contains("只展示封面") == true)
    }

    /// 实测（2026-12，假短码）：errCode 0 + data.errMsg → 内容不可播放
    @Test func unavailableContentHasErrMsg() throws {
        let json=#"{"data":{"errMsg":{"type":2,"title":"此内容暂时无法播放"}},"errCode":0,"errMsg":""}"#
        let payload=try #require(WeChatChannelsParser.decode(body: json))
        #expect(payload.data?.errMsg?.title == "此内容暂时无法播放")
        #expect(payload.data?.feedInfo == nil)
    }

    @Test func businessErrorCode() throws {
        let json=#"{"errCode":401,"errMsg":"token invalid","data":null}"#
        let payload=try #require(WeChatChannelsParser.decode(body: json))
        #expect(payload.errCode == 401)
        #expect(payload.errMsg == "token invalid")
    }

    @Test func emptyDataThrowsEmptyResult() {
        #expect(throws: LinkParseError.self) {
            _=try WeChatChannelsParser.makeResult(nil, code: "AbC123xyz", previewURL: pageURL)
        }
    }
}

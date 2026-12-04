//
//  WeChatChannelsVideoTests.swift
//  Easy SwiftTests
//
//  视频号视频直链：Cookie 解析、请求体、临时凭据抽取、直链优先级、失效码。
//  真实网络需要元宝登录态，这里只覆盖纯逻辑。
//

import Foundation
import Testing

@testable import Easy_Swift

struct WeChatChannelsVideoTests {
    // MARK: - Cookie

    @Test func parsesCredentialsFromCookieHeader() {
        let cookie="a=1; hy_user=U123; hy_token=T456; other=x=y"
        let credentials=WeChatChannelsSession.credentials(from: cookie)
        #expect(credentials?.hyUser == "U123")
        #expect(credentials?.hyToken == "T456")
    }

    @Test func cookieNamesAreCaseInsensitiveAndValuesMayContainEquals() {
        let cookie="HY_USER=U1;HY_TOKEN=abc=def"
        let credentials=WeChatChannelsSession.credentials(from: cookie)
        #expect(credentials?.hyUser == "U1")
        #expect(credentials?.hyToken == "abc=def")
    }

    @Test func rejectsCookieWithoutBothKeys() {
        #expect(WeChatChannelsSession.credentials(from: "hy_user=U1") == nil)
        #expect(WeChatChannelsSession.credentials(from: "hy_token=T1") == nil)
        #expect(WeChatChannelsSession.credentials(from: "") == nil)
    }

    // MARK: - 请求

    @Test func parseRequestBodyShape() {
        let body=WeChatChannelsVideoService.parseRequestBody(code: "AbC123xyz")
        #expect(body["type"] as? String == "video_channel_url")
        #expect(body["url"] as? String == "https://weixin.qq.com/sph/AbC123xyz")
        #expect(body["scene"] as? Int == 1)
    }

    @Test func feedRequestBodyShape() {
        let credential=WeChatChannelsVideoService.Credential(token: "T", eid: "E")
        let body=WeChatChannelsVideoService.feedRequestBody(credential: credential)
        #expect((body["baseReq"] as? [String: String])?["generalToken"] == "T")
        #expect(body["exportId"] as? String == "E")
    }

    /// `_rid` = unix 秒十六进制 + `-` + 8 位十六进制
    @Test func requestIDFormat() {
        let rid=WeChatChannelsVideoService.requestID(now: Date(timeIntervalSince1970: 0x694F1A2B))
        let parts=rid.split(separator: "-")
        #expect(parts.count == 2)
        #expect(parts[0] == "694f1a2b")
        #expect(parts[1].count == 8)
        #expect(parts[1].allSatisfy { "0123456789abcdef".contains($0) })
    }

    // MARK: - 凭据与直链

    @Test func extractsTokenAndEIDFromPlayableURL() {
        let playable="https://channels.weixin.qq.com/finder-preview/pages/feed?token=TOK&eid=EID&x=1"
        let credential=WeChatChannelsVideoService.extractCredential(from: playable, exportID: nil)
        #expect(credential?.token == "TOK")
        #expect(credential?.eid == "EID")
    }

    @Test func fallsBackToExportID() {
        let playable="https://channels.weixin.qq.com/finder-preview/pages/feed?token=TOK"
        let credential=WeChatChannelsVideoService.extractCredential(from: playable, exportID: "EXPORT")
        #expect(credential?.eid == "EXPORT")
    }

    @Test func rejectsPlayableURLWithoutToken() {
        #expect(WeChatChannelsVideoService.extractCredential(from: "https://x/pages/feed?eid=E", exportID: nil) == nil)
        #expect(WeChatChannelsVideoService.extractCredential(from: "not a url", exportID: "E") == nil)
    }

    @Test func videoURLPriority() {
        let json="""
        {"errCode":0,"data":{"feedInfo":{
          "h264VideoInfo":{"videoUrl":"https://finder.video.qq.com/h264.mp4"},
          "h265VideoInfo":{"videoUrl":"https://finder.video.qq.com/h265.mp4"},
          "videoUrl":"https://finder.video.qq.com/plain.mp4"}}}
        """
        let payload=try? WeChatChannelsVideoService.decodeFeedResponse(body: json)
        #expect(WeChatChannelsVideoService.videoURLString(from: payload?.feedInfo)
                == "https://finder.video.qq.com/h264.mp4")
    }

    @Test func videoURLFallsBackThroughChain() {
        #expect(WeChatChannelsVideoService.videoURLString(from: WeChatChannelsFeedInfo(
            description: nil, mediaType: 4, coverUrl: nil,
            h264VideoInfo: nil,
            h265VideoInfo: .init(videoUrl: "https://x/h265.mp4"),
            videoUrl: "https://x/plain.mp4"
        )) == "https://x/h265.mp4")

        #expect(WeChatChannelsVideoService.videoURLString(from: WeChatChannelsFeedInfo(
            description: nil, mediaType: 4, coverUrl: nil,
            h264VideoInfo: nil, h265VideoInfo: nil, videoUrl: "https://x/plain.mp4"
        )) == "https://x/plain.mp4")
    }

    // MARK: - 元宝响应

    @Test func decodesYuanbaoSuccess() {
        let json="""
        {"code":0,"msg":"success","data":{
          "playable_url":"https://channels.weixin.qq.com/finder-preview/pages/feed?token=T&eid=E",
          "wx_export_id":"E"}}
        """
        let payload=WeChatChannelsVideoService.decodeParseResponse(body: json)
        #expect(payload?.businessCode == nil)
        #expect(payload?.playableURL?.contains("token=T") == true)
        let credential=WeChatChannelsVideoService.extractCredential(from: payload!.playableURL!, exportID: payload?.wxExportID)
        #expect(credential?.token == "T")
    }

    @Test func loginFailedBusinessCodes() {
        for code in [20000, 401, 1001, 20036] {
            #expect(WeChatChannelsVideoService.loginFailedCodes.contains(code))
        }
        #expect(!WeChatChannelsVideoService.loginFailedCodes.contains(0))
    }

    @Test func decodesYuanbaoAuthFailure() {
        let payload=WeChatChannelsVideoService.decodeParseResponse(body: #"{"code":20000,"msg":"not login"}"#)
        #expect(payload?.businessCode == 20000)
        #expect(payload?.message == "not login")
    }
}

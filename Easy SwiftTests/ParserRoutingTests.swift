//
//  ParserRoutingTests.swift
//  Easy SwiftTests
//
//  评审 P1：解析器 canParse 与收件箱分类口径一致、错误分层、视频号 Cookie 域过滤。
//

import Foundation
import Testing

@testable import Easy_Swift

struct DouyinCanParseTests {
    let parser=DouyinParser()

    @Test func acceptsMobileSubdomainWithVideoID() {
        #expect(parser.canParse(URL(string: "https://m.douyin.com/video/7300000000000000000")!))
        #expect(parser.canParse(URL(string: "https://www.douyin.com/video/7300000000000000000")!))
        #expect(parser.canParse(URL(string: "https://www.iesdouyin.com/share/video/7300000000000000000/")!))
    }

    @Test func acceptsShortLinkWithoutID() {
        #expect(parser.canParse(URL(string: "https://v.douyin.com/iABCDEF/")!))
    }

    @Test func rejectsProfileSearchAndLive() {
        #expect(!parser.canParse(URL(string: "https://www.douyin.com/user/MS4wLjABAAAA")!))
        #expect(!parser.canParse(URL(string: "https://www.douyin.com/search/猫")!))
        #expect(!parser.canParse(URL(string: "https://www.douyin.com/")!))
    }

    @Test func rejectsUnrelatedHosts() {
        #expect(!parser.canParse(URL(string: "https://example.com/video/7300000000000000000")!))
        #expect(!parser.canParse(URL(string: "https://notdouyin.com/video/7300000000000000000")!))
    }

    /// 5xx 当网络问题（可重试），4xx 保留平台事实
    @Test func httpFailureLayers() {
        #expect(DouyinParser.httpFailure(status: 503) == .network)
        #expect(DouyinParser.httpFailure(status: 502) == .network)
        if case .unknown=DouyinParser.httpFailure(status: 404) {} else {
            Issue.record("404 应该是 .unknown")
        }
    }
}

struct XiaohongshuCanParseTests {
    let parser=XiaohongshuParser()

    @Test func acceptsNoteLinks() {
        #expect(parser.canParse(URL(string: "https://www.xiaohongshu.com/explore/64a1b2c3d4e5f6a7b8c9d0e1")!))
        #expect(parser.canParse(URL(string: "https://www.xiaohongshu.com/discovery/item/64a1b2c3d4e5f6a7b8c9d0e1")!))
    }

    @Test func acceptsShortLinks() {
        #expect(parser.canParse(URL(string: "https://xhslink.cn/o/7wAkW1PBaXP")!))
        #expect(parser.canParse(URL(string: "https://xhslink.com/a/abc")!))
    }

    @Test func rejectsProfileAndHome() {
        #expect(!parser.canParse(URL(string: "https://www.xiaohongshu.com/user/profile/abc")!))
        #expect(!parser.canParse(URL(string: "https://www.xiaohongshu.com/")!))
    }
}

struct InboxWeChatChannelsTests {
    @Test func classifiesChannelsLinks() {
        #expect(InboxClassifier.classify("看这个 https://weixin.qq.com/sph/AbC123xyz").kind == .wechatChannels)
        #expect(InboxClassifier.classify("https://channels.weixin.qq.com/finder-preview/pages/sph?id=AbC123xyz").kind == .wechatChannels)
    }

    @Test func keepsOthersUnchanged() {
        #expect(InboxClassifier.classify("https://www.douyin.com/video/7300000000000000000").kind == .douyin)
        #expect(InboxClassifier.classify("https://example.com/a").kind == .link)
    }
}

struct WeChatChannelsCookieFilterTests {
    private func cookie(_ name: String, _ value: String, domain: String) -> HTTPCookie {
        HTTPCookie(properties: [
            .name: name, .value: value, .domain: domain, .path: "/",
        ])!
    }

    /// 只保留元宝域：整串 Cookie 会把统计/第三方 cookie 一起存进钥匙串
    @Test func keepsOnlyYuanbaoDomain() {
        let cookies=[
            cookie("hy_user", "U1", domain: ".yuanbao.tencent.com"),
            cookie("hy_token", "T1", domain: ".yuanbao.tencent.com"),
            cookie("_ga", "G1", domain: ".tencent.com"),
            cookie("other", "X1", domain: ".example.com"),
        ]
        let header=WeChatChannelsSession.header(from: cookies)
        #expect(header?.contains("hy_user=U1") == true)
        #expect(header?.contains("hy_token=T1") == true)
        #expect(header?.contains("_ga") == false)
        #expect(header?.contains("other") == false)
    }

    @Test func rejectsWhenLoginCookiesMissing() {
        let cookies=[cookie("_ga", "G1", domain: ".yuanbao.tencent.com")]
        #expect(WeChatChannelsSession.header(from: cookies) == nil)
    }
}

struct DouyinAwemeIDTests {
    @Test func acceptsNumericModalID() {
        #expect(DouyinParser.awemeID(from: URL(string: "https://www.douyin.com/discover?modal_id=7300000000000000000")!) == "7300000000000000000")
    }

    @Test func rejectsNonNumericModalID() {
        #expect(DouyinParser.awemeID(from: URL(string: "https://www.douyin.com/discover?modal_id=abcdefghijklm")!) == nil)
    }
}

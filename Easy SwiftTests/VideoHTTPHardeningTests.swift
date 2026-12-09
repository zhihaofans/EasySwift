//
//  VideoHTTPHardeningTests.swift
//  Easy SwiftTests
//
//  评审 P0：日志剥 query、登录收尾不能假成功。
//

import Foundation
import Testing

@testable import Easy_Swift

struct VideoHTTPLoggingTests {
    /// 分享链上的 xsec_token / 直链签名都在 query 里，日志只留 scheme://host/path
    @Test func loggableStripsQueryAndFragment() {
        let url=URL(string: "https://www.xiaohongshu.com/discovery/item/abc?xsec_token=SECRET&xsec_source=app_share#frag")!
        #expect(VideoHTTP.loggable(url) == "https://www.xiaohongshu.com/discovery/item/abc")
    }

    @Test func loggableKeepsShortLinkPath() {
        let url=URL(string: "https://xhslink.cn/o/7wAkW1PBaXP?share_id=1")!
        #expect(VideoHTTP.loggable(url) == "https://xhslink.cn/o/7wAkW1PBaXP")
    }

    @Test func loggableHandlesRootAndMissingPath() {
        #expect(VideoHTTP.loggable(URL(string: "https://example.com?token=abc")!) == "https://example.com")
        #expect(VideoHTTP.loggable(URL(string: "https://example.com/")!) == "https://example.com/")
    }

    @Test func loggableNeverContainsSecretQueryKeys() {
        let url=URL(string: "https://finder.video.qq.com/251/a.mp4?token=SECRET&eid=EID")!
        let text=VideoHTTP.loggable(url)
        #expect(!text.contains("SECRET"))
        #expect(!text.contains("EID"))
    }
}

struct XhsQRSaveOutcomeTests {
    /// 钥匙串写失败绝不能显示"登录成功"（重启就掉登录）
    @Test func saveFailureIsNotSuccess() {
        #expect(XhsQRLoginService.saveOutcome(saveSucceeded: false, state: .valid) == .saveFailed)
        #expect(XhsQRLoginService.saveOutcome(saveSucceeded: false, state: .unknown) == .saveFailed)
    }

    @Test func savedButNotValidIsVerifyFailure() {
        #expect(XhsQRLoginService.saveOutcome(saveSucceeded: true, state: .expired) == .verifyFailed)
        #expect(XhsQRLoginService.saveOutcome(saveSucceeded: true, state: .unknown) == .verifyFailed)
    }

    @Test func savedAndValidIsSuccess() {
        #expect(XhsQRLoginService.saveOutcome(saveSucceeded: true, state: .valid) == .success)
    }
}

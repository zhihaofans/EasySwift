//
//  ParserHardeningTests.swift
//  Easy SwiftTests
//
//  评审 P2：JS 字面量替换收窄、解析会话不共享 Cookie 罐、小红书登录墙/安全限制/不可见判定。
//

import Foundation
import Testing

@testable import Easy_Swift

struct JavascriptLiteralNormalizationTests {
    @Test func replacesBareUndefinedValues() {
        #expect(XiaohongshuParser.normalizeJSLiterals(#"{"a":undefined,"b":1}"#) == #"{"a":null,"b":1}"#)
        #expect(XiaohongshuParser.normalizeJSLiterals(#"[1,undefined,2]"#) == #"[1,null,2]"#)
    }

    /// 正文字里恰好出现 "undefined" 这个词时不能动
    @Test func keepsWordInsideStrings() {
        let raw=#"{"title":"undefined is a word","x":undefined}"#
        let cleaned=XiaohongshuParser.normalizeJSLiterals(raw)
        #expect(cleaned == #"{"title":"undefined is a word","x":null}"#)
    }

    @Test func parseInitialStateHandlesBareUndefined() {
        let html="""
        <html><script>window.__INITIAL_STATE__={"note":{"title":"undefined 也是标题","cover":undefined}};</script></html>
        """
        let state=XiaohongshuParser.parseInitialState(from: html)
        let note=state?["note"] as? [String: Any]
        #expect(note?["title"] as? String == "undefined 也是标题")
        #expect(note?["cover"] == nil || note?["cover"] is NSNull)
    }
}

struct VideoHTTPSessionConfigTests {
    /// 解析会话不能共享 Cookie 罐（评审 P0 的回归护栏）
    @Test func doesNotShareCookieStorage() {
        let configuration=VideoHTTP.makeSessionConfiguration()
        #expect(configuration.httpCookieStorage == nil)
        #expect(configuration.httpShouldSetCookies == false)
    }

    @Test func matchesParseBudget() {
        let configuration=VideoHTTP.makeSessionConfiguration()
        #expect(configuration.timeoutIntervalForRequest == ParseBudget.httpRequest)
        #expect(configuration.timeoutIntervalForResource == ParseBudget.wholeParse)
    }
}

struct XiaohongshuWallDetectionTests {
    private func response(_ url: String, status: Int = 200, body: String = "") -> VideoHTTP.Response {
        VideoHTTP.Response(url: URL(string: url)!, status: status, body: body, headers: [:])
    }

    @Test func detectsLoginWallByPath() {
        #expect(XiaohongshuParser.isLoginWall(response("https://www.xiaohongshu.com/website-login/captcha?redirectPath=%2F")))
        #expect(XiaohongshuParser.isLoginWall(response("https://www.xiaohongshu.com/login")))
        #expect(!XiaohongshuParser.isLoginWall(response("https://www.xiaohongshu.com/explore/64a1b2c3d4e5f6a7b8c9d0e1")))
    }

    /// 300011 是「分享链接缺参数」的安全限制，不能报成登录过期
    @Test func detectsSecurityBlock() {
        #expect(XiaohongshuParser.isSecurityBlock(response("https://www.xiaohongshu.com/website-login/error?error_code=300011")))
        #expect(XiaohongshuParser.isSecurityBlock(response("https://www.xiaohongshu.com/explore/x", body: "error_code=300011")))
        #expect(!XiaohongshuParser.isSecurityBlock(response("https://www.xiaohongshu.com/explore/x")))
    }

    @Test func detectsGoneSeparately() {
        #expect(XiaohongshuParser.isGone(response("https://www.xiaohongshu.com/404", status: 200)))
        #expect(XiaohongshuParser.isGone(response("https://www.xiaohongshu.com/explore/x", status: 404)))
        #expect(XiaohongshuParser.isGone(response("https://www.xiaohongshu.com/explore/x", body: "300031")))
        #expect(!XiaohongshuParser.isGone(response("https://www.xiaohongshu.com/explore/x")))
    }
}

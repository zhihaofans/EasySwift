//
//  WeChatChannelsVideoService.swift
//  Easy Swift
//
//  视频号视频直链（两步接口，2026-12 实测流程）：
//  ① 元宝已登录会话 → `POST /api/weixin/get_parse_result` 换 `playable_url` 里的 token/eid
//  ② 用 token/eid → `POST finder-preview/api/feed/get_feed_info` 拿 h264/h265 直链
//
//  直链带时效：拿到就应立刻下载，不要保存、不要当作可分享的地址。
//

import Foundation
import SwiftUtils

struct WeChatChannelsVideoService {
    private static let parseAPI=URL(string: "https://yuanbao.tencent.com/api/weixin/get_parse_result")!
    private static let feedAPI=URL(string: "https://channels.weixin.qq.com/finder-preview/api/feed/get_feed_info")!

    struct Credential {
        let token: String
        let eid: String
    }

    /// 拿视频直链。调用前必须已有元宝登录态。
    /// - Throws: `LinkParseError.needLogin`（登录态失效/未配置）、`.network`、`.unknown`
    func videoURL(code: String, cookieHeader: String) async throws -> URL {
        guard let credential=try await credential(code: code, cookieHeader: cookieHeader) else {
            throw LinkParseError.needLogin
        }
        return try await directURL(credential: credential)
    }

    // MARK: - 第一步：换临时凭据

    private func credential(code: String, cookieHeader: String) async throws -> Credential? {
        guard let credentials=WeChatChannelsSession.credentials(from: cookieHeader) else {
            throw LinkParseError.needLogin
        }

        let response=try await VideoHTTP.postJSON(
            Self.parseAPI,
            json: Self.parseRequestBody(code: code),
            ua: VideoHTTP.UA.desktopChrome,
            headers: [
                "Origin": "https://yuanbao.tencent.com",
                "Referer": "https://yuanbao.tencent.com/",
                "Accept": "application/json, text/plain, */*",
                "X-Requested-With": "XMLHttpRequest",
                "X-Source": "web",
                "X-Platform": "mac",
                "X-Language": "zh-CN",
                "X-Id": credentials.hyUser,
                "T-Userid": credentials.hyUser,
                "Cookie": cookieHeader,
            ]
        )

        guard (200..<300).contains(response.status) else {
            debugPrint(.parsing, "[视频号] 元宝接口 HTTP \(response.status)")
            throw LinkParseError.needLogin
        }
        guard let payload=Self.decodeParseResponse(body: response.body) else {
            throw LinkParseError.unknown("元宝接口返回了无法解析的内容")
        }
        if let code=payload.businessCode {
            debugPrint(.parsing, "[视频号] 元宝业务码=\(code)")
            if Self.loginFailedCodes.contains(code) { throw LinkParseError.needLogin }
            throw LinkParseError.unknown("元宝接口错误：\(payload.message ?? "业务码 \(code)")")
        }
        guard let playable=payload.playableURL,
              let credential=Self.extractCredential(from: playable, exportID: payload.wxExportID)
        else {
            throw LinkParseError.unknown("元宝没有返回可用的临时凭据")
        }
        return credential
    }

    // MARK: - 第二步：要直链

    private func directURL(credential: Credential) async throws -> URL {
        let rid=Self.requestID()
        let pageURL="https://channels.weixin.qq.com/finder-preview/pages/feed"
        var components=URLComponents(url: Self.feedAPI, resolvingAgainstBaseURL: false)
        components?.queryItems=[
            URLQueryItem(name: "_rid", value: rid),
            URLQueryItem(name: "_pageUrl", value: pageURL),
        ]
        guard let url=components?.url else {
            throw LinkParseError.unknown("接口地址拼接失败")
        }

        let referer=pageURL + "?entry_card_type=48&comment_scene=39&appid=0&token=\(credential.token)&entry_scene=0&eid=\(credential.eid)"
        let response=try await VideoHTTP.postJSON(
            url,
            json: Self.feedRequestBody(credential: credential),
            ua: VideoHTTP.UA.desktopChrome,
            headers: [
                "Origin": "https://channels.weixin.qq.com",
                "Referer": referer,
                "Accept": "application/json, text/plain, */*",
            ]
        )

        guard (200..<300).contains(response.status) else {
            debugPrint(.parsing, "[视频号] 预览接口 HTTP \(response.status)")
            throw LinkParseError.network
        }
        guard let payload=Self.decodeFeedResponse(body: response.body) else {
            throw LinkParseError.unknown("预览接口返回了无法解析的内容")
        }
        if let code=payload.businessCode {
            debugPrint(.parsing, "[视频号] 预览业务码=\(code)")
            if Self.loginFailedCodes.contains(code) { throw LinkParseError.needLogin }
            throw LinkParseError.unknown("预览接口错误：\(payload.message ?? "业务码 \(code)")")
        }
        guard let raw=Self.videoURLString(from: payload.feedInfo),
              let videoURL=URL(string: raw)
        else {
            throw LinkParseError.emptyResult
        }
        debugPrint(.parsing, "[视频号] 拿到直链 host=\(videoURL.host ?? "?")")
        return videoURL
    }

    // MARK: - 纯函数（可测）

    static func parseRequestBody(code: String) -> [String: Any] {
        [
            "type": "video_channel_url",
            "url": "https://weixin.qq.com/sph/\(code)",
            "scene": 1,
        ]
    }

    static func feedRequestBody(credential: Credential) -> [String: Any] {
        [
            "baseReq": ["generalToken": credential.token],
            "exportId": credential.eid,
        ]
    }

    /// `{unix秒的十六进制}-{8位随机十六进制}`
    static func requestID(now: Date = Date()) -> String {
        let seconds=String(Int(now.timeIntervalSince1970), radix: 16)
        let random=(0..<8).map { _ in String(Int.random(in: 0..<16), radix: 16) }.joined()
        return "\(seconds)-\(random)"
    }

    /// 从 `playable_url` 取 `token` 与 `eid`；`eid` 缺失时回落到 `wx_export_id`
    static func extractCredential(from playableURL: String, exportID: String?) -> Credential? {
        guard let url=URL(string: playableURL),
              let items=URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        else { return nil }
        func value(_ name: String) -> String? {
            items.first(where: { $0.name == name })?.value.flatMap { $0.isEmpty ? nil : $0 }
        }
        guard let token=value("token") else { return nil }
        guard let eid=value("eid") ?? exportID, !eid.isEmpty else { return nil }
        return Credential(token: token, eid: eid)
    }

    /// 直链取值优先级：h264 → h265 → videoUrl
    static func videoURLString(from feed: WeChatChannelsFeedInfo?) -> String? {
        guard let feed else { return nil }
        for candidate in [feed.h264VideoInfo?.videoUrl,
                          feed.h265VideoInfo?.videoUrl,
                          feed.videoUrl]
        {
            if let candidate, !candidate.isEmpty { return candidate }
        }
        return nil
    }

    /// 未登录 / 会话过期时接口给的业务码（文档：20000 / 401 / 1001 / 20036）
    static let loginFailedCodes: Set<Int>=[20000, 401, 1001, 20036]

    static func decodeParseResponse(body: String) -> WeChatChannelsParseResponse? {
        guard let data=body.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(WeChatChannelsParseResponse.self, from: data)
    }

    static func decodeFeedResponse(body: String) -> WeChatChannelsFeedResponse? {
        guard let data=body.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(WeChatChannelsFeedResponse.self, from: data)
    }
}

// MARK: - 响应模型

struct WeChatChannelsParseResponse: Decodable {
    /// 元宝接口用 `code`/`msg`，但也见过 `errCode`，两个都认
    let code: Int?
    let errCode: Int?
    let msg: String?
    let errMsg: String?
    let data: Data?

    struct Data: Decodable {
        let playable_url: String?
        let playableURL: String?
        let wx_export_id: String?
        let wxExportID: String?

        enum CodingKeys: String, CodingKey {
            case playable_url, playableURL, wx_export_id, wxExportID
        }
    }

    var businessCode: Int? {
        if let code, code != 0 { return code }
        if let errCode, errCode != 0 { return errCode }
        return nil
    }

    var message: String? { msg ?? errMsg }
    var playableURL: String? { data?.playable_url ?? data?.playableURL }
    var wxExportID: String? { data?.wx_export_id ?? data?.wxExportID }
}

struct WeChatChannelsFeedResponse: Decodable {
    let errCode: Int?
    let errMsg: String?
    let data: Data?

    struct Data: Decodable {
        let feedInfo: WeChatChannelsFeedInfo?
        let errMsg: WeChatChannelsResponse.ErrMsg?
    }

    var businessCode: Int? {
        if let errCode, errCode != 0 { return errCode }
        return nil
    }

    var message: String? { errMsg }
    var feedInfo: WeChatChannelsFeedInfo? { data?.feedInfo }
}

struct WeChatChannelsFeedInfo: Decodable {
    let description: String?
    let mediaType: Int?
    let coverUrl: String?
    let h264VideoInfo: VideoInfo?
    let h265VideoInfo: VideoInfo?
    let videoUrl: String?

    struct VideoInfo: Decodable {
        let videoUrl: String?
    }
}

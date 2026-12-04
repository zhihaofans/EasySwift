//
//  WeChatChannelsParser.swift
//  Easy Swift
//
//  微信视频号（公开元数据，无需登录）。
//
//  能拿到：文案、作者昵称、发布时间、点赞/收藏数、封面或图文图片。
//  拿不到：视频直链 —— 公开预览接口故意不返回 `videoUrl`，需要元宝登录态走两步接口换 token/eid
//  （方案见 TODO「微信视频号：视频直链」）。所以视频内容这里只展示封面并提示用户。
//
//  接口与字段依据 2026-12 实测（假短码返回 errCode 0 + data.errMsg「此内容暂时无法播放」）。
//

import Foundation
import SwiftUtils

struct WeChatChannelsParser: LinkParser {
    var name: String { "微信视频号" }

    private static let previewHost="channels.weixin.qq.com"
    private static let feedInfoAPI=URL(string: "https://channels.weixin.qq.com/finder-preview/api/feed/get_feed_info")!
    /// 分享短链：`https://weixin.qq.com/sph/{短码}`
    private static let shortLinkHost="weixin.qq.com"

    func canParse(_ url: URL) -> Bool {
        Self.shortCode(from: url) != nil
    }

    func parse(url: URL, progress: LinkParseProgress) async throws -> LinkParseResult {
        guard let code=Self.shortCode(from: url) else {
            throw LinkParseError.unsupported
        }
        progress(.requestingPage)

        let previewURL=Self.previewPageURL(code: code) ?? url
        let response=try await VideoHTTP.postJSON(
            Self.feedInfoAPI,
            json: Self.requestBody(code: code),
            ua: VideoHTTP.UA.desktopChrome,
            headers: [
                "Origin": "https://\(Self.previewHost)",
                "Referer": previewURL.absoluteString,
                "Accept": "application/json",
            ]
        )

        guard (200..<300).contains(response.status) else {
            throw LinkParseError.network
        }
        guard let payload=Self.decode(body: response.body) else {
            throw LinkParseError.unknown("视频号接口返回了无法解析的内容")
        }
        if let unavailable=payload.data?.errMsg?.title, !unavailable.isEmpty {
            // 删除 / 私密 / 受限：文档明确说不要反复重试同一条
            throw LinkParseError.unknown("视频号：\(unavailable)")
        }
        if payload.errCode != 0 {
            let message=payload.errMsg?.isEmpty == false ? payload.errMsg! : "业务码 \(payload.errCode)"
            throw LinkParseError.unknown("视频号接口错误：\(message)")
        }

        if let diagnostics=Self.feedDiagnostics(body: response.body) {
            debugPrint(.parsing, "[视频号] 元宝数据: \(diagnostics)")
        }

        var result=try Self.makeResult(payload.data, code: code, previewURL: previewURL)
        result.finalURL=previewURL

        // 视频内容：有元宝登录态就去要直链（公开接口永远不给）。
        // 注意：实测公开预览的 feedInfo **没有 mediaType 字段**（字段只有 coverUrl/picInfo/description…），
        // 所以不能靠 mediaType==4 判断；用「没有图片 → 视为视频」这个特征更可靠。
        let feed=payload.data?.feedInfo
        let looksLikeVideo = feed?.mediaType == 4 || (feed?.picInfo?.isEmpty ?? true)
        if looksLikeVideo {
            let cover=result.images.first
            if let cookie=await WeChatChannelsSession.shared.cookieHeader() {
                do {
                    let videoURL=try await WeChatChannelsVideoService().videoURL(code: code, cookieHeader: cookie)
                    await WeChatChannelsSession.shared.markValid()
                    result.videos=[videoURL]
                    result.videoCovers=[cover]
                    result.images=[]          // 视频已经能播，封面交给 videoCovers，避免重复展示
                    result.notice=nil
                } catch LinkParseError.needLogin {
                    await WeChatChannelsSession.shared.markExpired()
                    result.notice="元宝登录态已失效，去「设置 → 微信视频号」更新 Cookie"
                } catch LinkParseError.emptyResult {
                    result.notice="接口没有返回视频地址（可能是图文或受限内容）"
                } catch {
                    debugPrint(.parsing, "[视频号] 直链获取失败: \(error.localizedDescription)")
                    result.notice="视频直链获取失败：\(error.localizedDescription)"
                }
            } else {
                result.notice="视频直链需要元宝登录态：设置 → 微信视频号"
            }
        }

        let titleForLog=(result.title ?? "nil").replacingOccurrences(of: "\n", with: " ")
        debugPrint(.parsing, "[视频号] 解析成功: 标题=\(titleForLog) 图=\(result.images.count) 视频=\(result.videos.count)")
        return result
    }

    /// 只描述响应结构（字段名、mediaType、有没有视频字段），不打印正文：
    /// 正文里有带时效的地址，日志会被导出
    static func feedDiagnostics(body: String) -> String? {
        guard let data=body.data(using: .utf8),
              let root=try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        let payload=root["data"] as? [String: Any]
        let feed=payload?["feedInfo"] as? [String: Any]
        let keys=(feed?.keys.sorted() ?? []).joined(separator: ",")
        let mediaType=feed?["mediaType"] as? Int
        let hasH264=(feed?["h264VideoInfo"] as? [String: Any]) != nil
        let hasH265=(feed?["h265VideoInfo"] as? [String: Any]) != nil
        let hasVideoURL=(feed?["videoUrl"] as? String)?.isEmpty == false
        let picCount=(feed?["picInfo"] as? [[String: Any]])?.count ?? 0
        return "mediaType=\(mediaType.map(String.init) ?? "nil") h264=\(hasH264) h265=\(hasH265) videoUrl=\(hasVideoURL) 图=\(picCount) 字段=[\(keys)]"
    }

    // MARK: - 链接形态

    /// 从三种常见输入里抽短码：
    /// - `https://weixin.qq.com/sph/{短码}`（可能 301 到预览页）
    /// - `https://channels.weixin.qq.com/finder-preview/pages/sph?id={短码}`
    /// - 其它路径里带 `/sph/{短码}` 的形式
    static func shortCode(from url: URL) -> String? {
        let host=(url.host ?? "").lowercased()
        guard host == shortLinkHost || host.hasSuffix("." + shortLinkHost)
                || host == previewHost || host.hasSuffix("." + previewHost)
        else { return nil }

        if let items=URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
           let id=items.first(where: { $0.name == "id" })?.value,
           isValidCode(id)
        {
            return id
        }

        let components=url.path.split(separator: "/").map(String.init)
        if let index=components.firstIndex(of: "sph"), index + 1 < components.count {
            let candidate=components[index + 1]
            return isValidCode(candidate) ? candidate : nil
        }
        return nil
    }

    /// 短码一般是 6–32 位字母或数字
    static func isValidCode(_ code: String) -> Bool {
        (6...32).contains(code.count) && code.allSatisfy { $0.isLetter || $0.isNumber }
    }

    static func previewPageURL(code: String) -> URL? {
        URL(string: "https://\(previewHost)/finder-preview/pages/sph?id=\(code)")
    }

    static func requestBody(code: String) -> [String: Any] {
        [
            "baseReq": ["generalToken": ""],
            "shortUri": code,
        ]
    }

    // MARK: - 解码

    static func decode(body: String) -> WeChatChannelsResponse? {
        guard let data=body.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(WeChatChannelsResponse.self, from: data)
    }

    static func makeResult(_ data: WeChatChannelsResponse.Data?,
                           code: String,
                           previewURL: URL) throws -> LinkParseResult
    {
        guard let feed=data?.feedInfo else {
            throw LinkParseError.emptyResult
        }

        var images: [URL]=[]
        // 实测公开接口不给 mediaType，只能用 picInfo 判断图文/视频：
        // 有 picInfo → 图文多图；没有 → 视频，先拿封面占位（能不能取到直链另说）
        let pics=(feed.picInfo ?? []).compactMap { raw in
            raw.url.flatMap { URL(string: $0) }
        }
        if !pics.isEmpty {
            images=pics
        } else if let cover=feed.coverUrl.flatMap({ URL(string: $0) }) {
            // 视频：公开接口没有直链，先把封面当图片，让用户至少能保存封面
            images=[cover]
        }

        var notices: [String]=[]
        if feed.mediaType == 4 {
            notices.append("视频号视频需要登录元宝才能取直链，这里只展示封面")
        }
        if let author=data?.authorInfo?.nickname, !author.isEmpty {
            notices.append("作者：\(author)")
        }

        let description=feed.description?.trimmingCharacters(in: .whitespacesAndNewlines)
        return LinkParseResult(title: description?.isEmpty == false ? description : nil,
                               images: images,
                               notice: notices.isEmpty ? nil : notices.joined(separator: " · "))
    }
}

// MARK: - 响应模型

struct WeChatChannelsResponse: Decodable {
    let errCode: Int
    let errMsg: String?
    let data: Data?

    struct Data: Decodable {
        let feedInfo: FeedInfo?
        let authorInfo: AuthorInfo?
        /// 内容不可播放时这里带标题（如「此内容暂时无法播放」）
        let errMsg: ErrMsg?
    }

    struct ErrMsg: Decodable {
        let type: Int?
        let title: String?
    }

    struct FeedInfo: Decodable {
        let description: String?
        let createtime: Int?
        let coverUrl: String?
        let mediaType: Int?
        let picInfo: [Pic]?
        let likeCountFmt: String?
        let favCountFmt: String?
    }

    struct Pic: Decodable {
        let url: String?
    }

    struct AuthorInfo: Decodable {
        let nickname: String?
    }
}

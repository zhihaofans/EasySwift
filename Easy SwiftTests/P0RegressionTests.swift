//
//  P0RegressionTests.swift
//  Easy SwiftTests
//
//  评审后修的三个 P0：每条都是"它回来就会红"。
//  1. 抖音 u_code 超长会整数溢出 —— Swift 里是 trap（崩溃），不是报错；
//  2. 动图按源数组下标记录，跳过坏图后会整体错位（Live Photo 配错图）；
//  3. 解析历史用空标题/空封面覆盖已有真值。
//

import Foundation
import SwiftData
import Testing

@testable import Easy_Swift

// MARK: - 1. 抖音 base23 溢出

struct DouyinDecodeBoundaryTests {
    /// 14 个 `m` = 11592836324538749808：超过 Int64、但在 UInt64 内（所以能解出来，不崩）。
    /// 15 个 `m` ≈ 2.67e20 超过 UInt64 上限 —— 必须返回 nil，而不是 trap。
    @Test func overlongUCodeReturnsNilInsteadOfTrapping() {
        #expect(SharerResolver.douyinDecodeUCode(String(repeating: "m", count: 15)) == nil)
        #expect(SharerResolver.douyinDecodeUCode(String(repeating: "m", count: 30)) == nil)
        #expect(SharerResolver.douyinDecodeUCode(String(repeating: "z", count: 14)) == nil) // z 不在字母表
        #expect(SharerResolver.douyinDecodeUCode(String(repeating: "m", count: 14)) != nil)
    }

    @Test func normalLengthStillDecodes() {
        #expect(SharerResolver.douyinDecodeUCode("0") == "0")
        #expect(SharerResolver.douyinDecodeUCode(String(repeating: "m", count: 13)) != nil)
    }

    /// 畸形 u_code 不能让整个身份解析崩掉；解不出时就是 nil，由调用方决定降级
    @Test func malformedIdentityDoesNotCrash() {
        let url=URL(string: "https://www.douyin.com/video/1?u_code=\(String(repeating: "m", count: 20))")!
        let identity=SharerResolver.douyinIdentity(from: url)
        #expect(identity.accountID == nil)
        #expect(identity.secUID == nil)
    }
}

// MARK: - 2. 动图下标

struct MotionIndexMappingTests {
    /// 小红书：第一项没有图片地址（会被跳过），第二项有图 + stream 动图
    @Test func xiaohongshuSkippedImageDoesNotShiftMotionIndex() async {
        let note: [String: Any]=[
            "imageList": [
                ["noSuchKey": "x"], // 取不到原图 → 跳过
                [
                    "urlDefault": "https://sns-img-bd.xhscdn.com/a.jpg",
                    "stream": ["h264": [["masterUrl": "https://sns-video-bd.xhscdn.com/a.mp4"]]],
                ],
            ],
        ]
        let media=await XiaohongshuParser.images(from: note)
        #expect(media.images.count == 1)
        #expect(media.motions.keys.sorted() == [0], "动图应挂在输出下标 0，实际 \(media.motions.keys.sorted())")
    }

    /// 抖音 HTTP：第一项 url_list 为空 → 连同它的动图一起跳过
    @Test func douyinHTTPInvalidImageDoesNotShiftMotionIndex() {
        let item: [String: Any]=[
            "images": [
                ["url_list": [String](), "video": ["play_addr": ["url_list": ["https://v.douyin.com/x.mp4"]]]],
                [
                    "url_list": ["https://p3-sign.douyinpic.com/a.webp"],
                    "video": ["play_addr": ["url_list": ["https://v.douyin.com/y.mp4"]]],
                ],
            ],
        ]
        let result=DouyinParser.makeResult(item)
        #expect(result?.images.count == 1)
        #expect(result?.motions.keys.sorted() == [0])
    }

    /// WebView：空串占位（抖音 JS 就是这么填的），动图按源下标配对、写入用输出下标
    @Test func douyinWebEmptyImageDoesNotShiftMotionIndex() {
        let payload: [String: Any]=[
            "images": ["", "https://p3-sign.douyinpic.com/a.webp"],
            "motions": ["", "https://v.douyin.com/y.mp4"],
        ]
        let result=DouyinWebExtractor.makeResult(payload)
        #expect(result?.images.count == 1)
        #expect(result?.motions.keys.sorted() == [0], "空图被跳过，第二张图的动图应落在输出下标 0")
        #expect(result?.motions[0]?.absoluteString == "https://v.douyin.com/y.mp4")
    }
}

// MARK: - 3. 历史重解析不清空已有标题/封面

@MainActor
struct LinkHistoryPreservationTests {
    private func makeContext() throws -> ModelContext {
        let container=try ModelContainer(for: LinkHistoryItem.self,
                                         configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        return ModelContext(container)
    }

    private func result(title: String?, images: Int, final: String) -> LinkParseResult {
        LinkParseResult(title: title,
                        images: (0..<images).map { URL(string: "https://img.example.com/\($0).jpg")! },
                        videos: [],
                        motions: [:],
                        finalURL: URL(string: final))
    }

    @Test func reparseWithoutTitleKeepsExistingTitle() throws {
        let context=try makeContext()
        let finalURL="https://www.xiaohongshu.com/discovery/item/1"
        LinkHistoryStore.record(sourceURL: "https://xhslink.cn/o/a", finalURL: finalURL,
                                platform: "小红书", result: result(title: "原标题", images: 3, final: finalURL),
                                context: context)
        LinkHistoryStore.record(sourceURL: "https://xhslink.cn/o/a", finalURL: finalURL,
                                platform: "小红书", result: result(title: "", images: 5, final: finalURL),
                                context: context)

        let items=try context.fetch(FetchDescriptor<LinkHistoryItem>())
        #expect(items.count == 1)
        #expect(items.first?.title == "原标题", "标题被空值覆盖了")
        #expect(items.first?.imageCount == 5, "计数应更新")
    }

    @Test func reparseWithoutCoverKeepsExistingCover() throws {
        let context=try makeContext()
        let finalURL="https://www.douyin.com/video/2"
        var withCover=result(title: "标题", images: 1, final: finalURL)
        withCover.images=[URL(string: "https://p3-sign.douyinpic.com/a.webp")!]
        LinkHistoryStore.record(sourceURL: finalURL, finalURL: finalURL, platform: "抖音",
                                result: withCover, context: context)

        var withoutCover=result(title: "标题", images: 0, final: finalURL)
        LinkHistoryStore.record(sourceURL: finalURL, finalURL: finalURL, platform: "抖音",
                                result: withoutCover, context: context)

        let items=try context.fetch(FetchDescriptor<LinkHistoryItem>())
        #expect(items.first?.coverURL == "https://p3-sign.douyinpic.com/a.webp", "封面被清空了")
    }

    @Test func dedupeByFinalURLKeepsOneRow() throws {
        let context=try makeContext()
        let finalURL="https://www.xiaohongshu.com/discovery/item/9"
        for _ in 0..<3 {
            LinkHistoryStore.record(sourceURL: "https://xhslink.cn/o/x", finalURL: finalURL,
                                    platform: "小红书", result: result(title: "T", images: 2, final: finalURL),
                                    context: context)
        }
        #expect(try context.fetchCount(FetchDescriptor<LinkHistoryItem>()) == 1)
    }
}

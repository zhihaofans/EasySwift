//
//  P1RegressionTests.swift
//  Easy SwiftTests
//
//  评审后的三条 P1：整次预算语义、日志脱敏、收件箱落盘失败暴露。
//

import Foundation
import Testing
import SwiftUtils

@testable import Easy_Swift

// MARK: - 1. ParseBudget：timeout 是"整次"预算，不是每次尝试

struct ParseBudgetWholeBudgetTests {
    /// 每次尝试都"成功耗时但失败"：总时长必须被整次预算截断，尝试次数少于 policy 上限
    @Test func wholeBudgetCoversRetries() async {
        let started=Date()
        let counter=Counter()
        do {
            _=try await ParseBudget.run(
                timeout: 0.25,
                policy: RetryPolicy(maxAttempts: 5, baseDelay: 0.02, multiplier: 1, maxDelay: 0.02),
                onRetry: { _ in }
            ) { () -> Int in
                _=counter.bump()
                try await Task.sleep(for: .milliseconds(120))
                throw LinkParseError.network
            }
            Issue.record("应超时抛错")
        } catch let error as LinkParseError {
            let elapsed=Date().timeIntervalSince(started)
            #expect(error == .network)
            #expect(counter.value < 5, "整次预算应该截断重试，实际尝试 \(counter.value) 次")
            #expect(elapsed < 0.6, "整次预算 0.25s，实际 \(String(format: "%.2f", elapsed))s")
        } catch {
            Issue.record("得到意外错误 \(error)")
        }
    }

    /// 单次尝试就卡住：仍按整次预算返回，且只跑一次
    @Test func hungAttemptUsesWholeBudgetOnce() async {
        let counter=Counter()
        let started=Date()
        do {
            _=try await ParseBudget.run(timeout: 0.15) { () -> Int in
                _=counter.bump()
                try await Task.sleep(for: .seconds(3))
                return 1
            }
            Issue.record("应超时抛错")
        } catch let error as LinkParseError {
            #expect(error == .network)
            #expect(counter.value == 1)
            #expect(Date().timeIntervalSince(started) < 0.8)
        } catch {
            Issue.record("得到意外错误 \(error)")
        }
    }
}

// MARK: - 2. 日志脱敏

struct LogDesensitizeTests {
    @Test func authorizationBearerIsRedacted() {
        let text=AppLogging.desensitize("Authorization: Bearer ghp_abc123XYZ")
        #expect(!text.contains("ghp_abc123XYZ"), "Bearer token 泄漏了：\(text)")
        #expect(text.lowercased().contains("authorization"))
    }

    @Test func authorizationBasicIsRedacted() {
        let text=AppLogging.desensitize("authorization=Basic dXNlcjpwYXNz")
        #expect(!text.contains("dXNlcjpwYXNz"))
    }

    @Test func existingSecretKeysStillRedacted() {
        let text=AppLogging.desensitize("GET /?web_session=04abcdef&xsec_token=TOK123&page=2")
        #expect(!text.contains("04abcdef"))
        #expect(!text.contains("TOK123"))
        #expect(text.contains("page=2"))
    }

    @Test func plainTextUntouched() {
        let raw="解析成功：标题=南京我最红 图=7"
        #expect(AppLogging.desensitize(raw) == raw)
    }
}

// MARK: - 3. 收件箱落盘失败要暴露，并且内存回滚到磁盘

@MainActor
struct InboxStoreSaveFailureTests {
    private func makeTempFile() throws -> URL {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent("inbox-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("inbox.json")
    }

    @Test func failedSaveSurfacesErrorAndRollsBack() throws {
        let file=try makeTempFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }

        // 先落一条到磁盘
        _=InboxFile.append(rawText: "https://xhslink.cn/o/abc", source: .clipboard, to: file)

        let store=InboxStore(fileURL: file, saveHandler: { _, _ in false })
        #expect(store.items.count == 1)

        store.markHandled(store.items[0], true)
        #expect(store.storageError != nil, "保存失败必须暴露给 UI")
        #expect(store.items.first?.handled == false, "内存应回滚到磁盘状态，而不是显示已处理")
    }

    @Test func successfulSaveClearsError() throws {
        let file=try makeTempFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        _=InboxFile.append(rawText: "文本", source: .clipboard, to: file)

        var shouldFail=true
        let store=InboxStore(fileURL: file, saveHandler: { items, url in
            if shouldFail { return false }
            return InboxFile.save(items, to: url)
        })
        store.markHandled(store.items[0], true)
        #expect(store.storageError != nil)

        shouldFail=false
        store.markHandled(store.items[0], true)
        #expect(store.storageError == nil, "成功后应清除错误")
        #expect(store.items.first?.handled == true)
    }
}

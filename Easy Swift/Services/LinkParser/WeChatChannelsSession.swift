//
//  WeChatChannelsSession.swift
//  Easy Swift
//
//  视频号视频直链依赖**元宝（yuanbao.tencent.com）网页登录态**：公开预览接口永远不给播放地址，
//  官方路径是用元宝接口换一次临时 token/eid，再向预览接口要直链。
//
//  三条规矩（与 XiaohongshuSession 一致）：
//  1. Cookie 是凭据 → 只进钥匙串，不进 UserDefaults、不打日志；
//  2. 只认 `hy_user` / `hy_token` 两条（其它站点的 cookie 不要塞进来）；
//  3. 「没配置」和「过期」要分开，文案不同。
//

import Foundation
import SwiftUtils

/// 元宝登录态。`unknown` = 没配置过；`expired` = 有 cookie 但接口拒绝
enum WeChatChannelsAuthState: String {
    case unknown
    case valid
    case expired
}

actor WeChatChannelsSession {
    static let shared=WeChatChannelsSession()

    private static let storageKey="wx_channels_yuanbao_cookie"
    private static let stateKey="wx_channels_yuanbao_state"

    private let keychain=KeychainUtil()
    private let defaults=UserDefaults.standard

    // MARK: - 读取

    func cookieHeader() -> String? {
        guard let raw=keychain.getString(forKey: Self.storageKey), !raw.isEmpty else { return nil }
        return raw
    }

    var hasStoredCookie: Bool {
        (keychain.getString(forKey: Self.storageKey)?.isEmpty == false)
    }

    func state() -> WeChatChannelsAuthState {
        guard hasStoredCookie else { return .unknown }
        return WeChatChannelsAuthState(rawValue: defaults.string(forKey: Self.stateKey) ?? "") ?? .unknown
    }

    /// 只保留**元宝域**的 cookie：整串入库会把页面上的统计/第三方 cookie 一起存进来
    nonisolated static func header(from cookies: [HTTPCookie]) -> String? {
        let relevant=cookies
            .filter { cookie in
                let domain=cookie.domain.lowercased()
                return domain == "yuanbao.tencent.com" || domain.hasSuffix(".yuanbao.tencent.com")
            }
            .map { "\($0.name)=\($0.value)" }
            .joined(separator: "; ")
        guard credentials(from: relevant) != nil else { return nil }
        return relevant
    }

    /// 从整行 Cookie 里取 `hy_user` 与 `hy_token`
    func credentials() -> (hyUser: String, hyToken: String)? {
        guard let raw=cookieHeader() else { return nil }
        return Self.credentials(from: raw)
    }

    // MARK: - 写入

    /// 保存整行 Cookie。必须同时有 `hy_user` 与 `hy_token`，否则视为无效（不落钥匙串）
    @discardableResult
    func save(cookieHeader: String) -> Bool {
        let trimmed=cookieHeader.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.credentials(from: trimmed) != nil else {
            debugPrint(.parsing, "[视频号] 登录态无效：缺少 hy_user 或 hy_token")
            return false
        }
        guard keychain.saveString(forKey: Self.storageKey, value: trimmed) else {
            debugPrint(.parsing, "[视频号] 登录态写入钥匙串失败")
            return false
        }
        // 只打名字不打值
        debugPrint(.parsing, "[视频号] 已保存元宝登录态（hy_user / hy_token）")
        setState(.valid)
        return true
    }

    func clear() {
        _=keychain.remove(forKey: Self.storageKey)
        setState(.unknown)
        debugPrint(.parsing, "[视频号] 已清除元宝登录态")
    }

    func markExpired() { setState(.expired) }
    func markValid() { setState(.valid) }

    private func setState(_ state: WeChatChannelsAuthState) {
        defaults.set(state.rawValue, forKey: Self.stateKey)
    }

    // MARK: - 解析 Cookie

    /// 解析 `name=value; name=value` 形式的 Cookie 串。
    /// 值里可能有 `=`，按第一个 `=` 切；名字大小写不敏感。
    static func credentials(from cookieHeader: String) -> (hyUser: String, hyToken: String)? {
        var values: [String: String]=[:]
        for part in cookieHeader.split(separator: ";") {
            let trimmed=part.trimmingCharacters(in: .whitespaces)
            guard let index=trimmed.firstIndex(of: "=") else { continue }
            let name=String(trimmed[..<index]).trimmingCharacters(in: .whitespaces).lowercased()
            let value=String(trimmed[trimmed.index(after: index)...]).trimmingCharacters(in: .whitespaces)
            if !name.isEmpty, !value.isEmpty { values[name]=value }
        }
        guard let user=values["hy_user"], let token=values["hy_token"] else { return nil }
        return (user, token)
    }
}

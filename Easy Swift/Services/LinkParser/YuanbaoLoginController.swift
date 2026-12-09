//
//  YuanbaoLoginController.swift
//  Easy Swift
//
//  元宝（yuanbao.tencent.com）扫码登录：展示官方登录页，用户用微信扫码；
//  我们只轮询 Cookie，出现 `hy_user` + `hy_token` 就存进钥匙串并关页面。
//
//  为什么不在 App 里画二维码：元宝的登录二维码由页面自己的 JS 渲染（可能还套在 iframe 里），
//  逆向它的登录接口成本高且一改就废 —— 与小红书扫码登录同一套取舍，直接展示官方页面。
//

import Foundation
import SwiftUI
import SwiftUtils
import WebKit

@MainActor
final class YuanbaoLoginController: NSObject, ObservableObject {
    enum Phase: Equatable {
        case loading
        /// 页面已加载，等用户点页面里的「微信登录」（或改用手机号）
        case waitingForTap
        /// 已从官方 iframe 拿到 uuid，原生展示二维码
        case qrReady
        case success
        case failed(String)
    }

    static let loginURL=URL(string: "https://yuanbao.tencent.com/login")!
    private static let timeout: TimeInterval=300
    private static let pollInterval: TimeInterval=1

    @Published private(set) var phase: Phase = .loading
    /// 从官方微信 iframe 取到 uuid 后自己画的二维码（扫的是 connect/confirm 链接）
    @Published private(set) var qrImage: PlatformImage?
    private var lastQRUUID: String?

    let webView: WKWebView
    private var pollTask: Task<Void, Never>?
    private var startedAt=Date()
    private var onSuccess: (() -> Void)?

    override init() {
        let configuration=WKWebViewConfiguration()
        // 干净会话：旧 cookie 会让页面直接跳过登录，看不到二维码
        configuration.websiteDataStore = .nonPersistent()
        // 只改 UA 不够：站点还会看 navigator.platform / 触摸点来判断"是不是桌面浏览器"，
        // 非桌面环境下「微信登录」会被禁用。这里在文档开始前把这几项伪装成桌面。
        let disguise="""
        (function(){
          try {
            Object.defineProperty(navigator,'platform',{get:()=> 'MacIntel'});
            Object.defineProperty(navigator,'maxTouchPoints',{get:()=>0});
            Object.defineProperty(navigator,'webdriver',{get:()=>false});
          } catch(e) {}
        })();
        """
        configuration.userContentController.addUserScript(
            WKUserScript(source: disguise, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )
        webView=WKWebView(frame: .zero, configuration: configuration)
        super.init()
        // 桌面 UA 才会出「扫码登录」这种 PC 形态的登录框
        webView.customUserAgent=VideoHTTP.UA.desktopChrome
        webView.navigationDelegate=self
        webView.uiDelegate=self
        #if os(iOS)
        webView.isOpaque=false
        #elseif os(macOS)
        webView.setValue(false, forKey: "drawsBackground")
        #endif
    }

    func start(onSuccess: @escaping () -> Void) {
        self.onSuccess=onSuccess
        phase = .loading
        startedAt=Date()
        webView.load(URLRequest(url: Self.loginURL))
        pollTask?.cancel()
        pollTask=Task { [weak self] in
            await self?.pollLoop()
        }
    }

    func reload() {
        phase = .loading
        qrImage=nil
        lastQRUUID=nil      // uuid 会过期，不能复用旧码
        startedAt=Date()
        webView.reload()
    }

    func stop() {
        pollTask?.cancel()
        pollTask=nil
        webView.stopLoading()
    }

    /// 手动兜底：有时候登录页被网络/风控卡住，用户可以把浏览器里的 Cookie 粘进来
    func importCookieHeader(_ header: String) async -> Bool {
        await WeChatChannelsSession.shared.save(cookieHeader: header)
    }

    // MARK: - 轮询 Cookie

    private func pollLoop() async {
        while !Task.isCancelled {
            if Date().timeIntervalSince(startedAt) > Self.timeout {
                phase = .failed("扫码登录超时，请点「刷新」重试，或改用手动粘贴 Cookie")
                return
            }
            await updateQRCodeIfNeeded()
            await updateQRImageIfNeeded()
            await snapshotQRCodeIfNeeded()

            if let header=await currentCookieHeader() {
                let names=header.split(separator: ";").compactMap { part -> String? in
                    let trimmed=part.trimmingCharacters(in: .whitespaces)
                    guard let index=trimmed.firstIndex(of: "=") else { return nil }
                    return String(trimmed[..<index])
                }.sorted()
                debugPrint(.parsing, "[视频号] 检测到元宝 Cookie（名字）：\(names)")
                if await Self.isLoggedIn(cookieHeader: header) {
                    if await WeChatChannelsSession.shared.save(cookieHeader: header) {
                        debugPrint(.parsing, "[视频号] 登录成功：已保存元宝登录态")
                        phase = .success
                        onSuccess?()
                        return
                    }
                    phase = .failed("Cookie 保存失败（钥匙串写入失败）")
                    return
                }
                // 有 hy_user 但服务端还不认：继续等（扫码后服务端种 cookie 有延迟）
                debugPrint(.parsing, "[视频号] 检测到元宝 Cookie，但 /api/getuserinfo 还没通过，继续等待")
            }
            try? await Task.sleep(for: .seconds(Self.pollInterval))
        }
    }

    /// 从 WKWebView 的 cookie store 里拼出 `name=value; …`；缺 `hy_token` 说明还没登录完成。
    /// 只保留元宝域的 cookie（见 `WeChatChannelsSession.header(from:)`）。
    private func currentCookieHeader() async -> String? {
        WeChatChannelsSession.header(from: await allCookies())
    }

    private func allCookies() async -> [HTTPCookie] {
        await withCheckedContinuation { continuation in
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
                continuation.resume(returning: cookies)
            }
        }
    }
}

// MARK: - 页面状态

extension YuanbaoLoginController: WKNavigationDelegate {
    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            if self.phase == .loading { self.phase = .waitingForTap }
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        let message=error.localizedDescription
        Task { @MainActor in
            // 取消/中断不算失败（页面内跳转会触发），只有真连不上才报
            if (error as NSError).code == NSURLErrorCancelled { return }
            self.phase = .failed("加载失败：\(message)")
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let message=error.localizedDescription
        Task { @MainActor in
            if (error as NSError).code == NSURLErrorCancelled { return }
            self.phase = .failed("加载失败：\(message)")
        }
    }
}

// MARK: - 二维码与登录校验

extension YuanbaoLoginController {
    /// 从官方登录弹窗的微信 iframe 里取 uuid：
    /// 页面上会出现 `https://open.weixin.qq.com/connect/qrcode/{uuid}`（iframe src 或 img）。
    /// 拿到后用 `connect/confirm?uuid=` 生成二维码给用户扫 —— 扫的仍是官方确认链接，
    /// 回调仍然回到元宝已登记的域名，由他们服务端种 cookie。
    private func updateQRCodeIfNeeded() async {
        guard let uuid=await findWeChatQRCodeUUID() else { return }
        guard uuid != lastQRUUID else { return }
        lastQRUUID=uuid

        let confirm="https://open.weixin.qq.com/connect/confirm?uuid=\(uuid)"
        if let image=QrcodeUtil().generateQRCode(from: confirm, scale: 10) {
            qrImage=image
            phase = .qrReady
            debugPrint(.parsing, "[视频号] 已取到微信二维码 uuid（换新码，不复用旧码）")
        } else {
            debugPrint(.parsing, "[视频号] 二维码生成失败")
        }
    }

    /// 有些环境里二维码不是 `connect/qrcode/{uuid}` 链接，而是页面里的 canvas / data-URI 图。
    /// 直接抽那张方形大图，原生放大显示（手机上尤其需要，网页缩放后二维码太小扫不了）。
    private func updateQRImageIfNeeded() async {
        guard qrImage == nil else { return }
        let js="""
        (function(){
          // 把候选图画到临时 canvas 上采样：二维码是黑白混合，纯黑/纯白/透明都不是
          function looksLikeQR(draw, w, h) {
            if (w < 120 || h < 120) return false;
            if (Math.abs(w-h) > Math.max(w,h)*0.25) return false;
            try {
              const size=Math.min(64, w);
              const c=document.createElement('canvas');
              c.width=size; c.height=size;
              const ctx=c.getContext('2d');
              ctx.drawImage(draw, 0, 0, size, size);
              const data=ctx.getImageData(0,0,size,size).data;
              let dark=0, light=0, opaque=0;
              for (let i=0;i<data.length;i+=4) {
                const a=data[i+3];
                if (a < 128) continue;
                opaque++;
                const lum=(data[i]*299+data[i+1]*587+data[i+2]*114)/1000;
                if (lum < 80) dark++;
                else if (lum > 180) light++;
              }
              if (opaque < size*size*0.5) return false;      // 大片透明
              const darkRatio=dark/opaque;
              return darkRatio > 0.08 && darkRatio < 0.8;
            } catch(e) { return false; }
          }

          const candidates=[];
          for (const img of document.querySelectorAll('img')) {
            const w=img.naturalWidth||0, h=img.naturalHeight||0;
            if (!looksLikeQR(img, w, h)) continue;
            candidates.push({w:w, h:h, el:img, kind:'img'});
          }
          for (const canvas of document.querySelectorAll('canvas')) {
            const w=canvas.width||0, h=canvas.height||0;
            if (!looksLikeQR(canvas, w, h)) continue;
            candidates.push({w:w, h:h, el:canvas, kind:'canvas'});
          }
          if (!candidates.length) return '';
          candidates.sort((a,b)=>b.w-a.w);
          const best=candidates[0];
          let src='';
          if (best.kind === 'img') {
            src = best.el.src || '';
          } else {
            try { src = best.el.toDataURL('image/png'); } catch(e) { return ''; }
          }
          return src.startsWith('data:') ? JSON.stringify({w:best.w,h:best.h,src:src}) : '';
        })();
        """
        guard let raw=await evaluate(js), !raw.isEmpty,
              let data=raw.data(using: .utf8),
              let object=try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let src=object["src"] as? String,
              let imageData=Self.decodeDataURL(src),
              let image=PlatformImage(data: imageData)
        else { return }

        qrImage=image
        phase = .qrReady
        debugPrint(.parsing, "[视频号] 已从页面提取二维码图（黑白校验通过，原生显示）")
    }

    /// 二维码常在 `open.weixin.qq.com` 的**跨域 iframe** 里：主文档读不到它的 DOM，
    /// 但可以把 iframe 那块区域用 WKWebView 截图截下来，再原生放大显示。
    private func snapshotQRCodeIfNeeded() async {
        guard qrImage == nil else { return }
        let js="""
        (function(){
          let best=null;
          for (const f of document.querySelectorAll('iframe')) {
            const src=f.src||'';
            const r=f.getBoundingClientRect();
            if (r.width < 120 || r.height < 120) continue;
            const hint=src.includes('open.weixin.qq.com')||src.includes('qrcode')||src.includes('weixin');
            if (!hint) continue;
            if (!best || r.width*r.height > best.w*best.h) {
              best={x:r.x, y:r.y, w:r.width, h:r.height, src:src.slice(0,160)};
            }
          }
          return best ? JSON.stringify(best) : '';
        })();
        """
        guard let raw=await evaluate(js), !raw.isEmpty,
              let data=raw.data(using: .utf8),
              let object=try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let x=object["x"] as? Double, let y=object["y"] as? Double,
              let w=object["w"] as? Double, let h=object["h"] as? Double,
              w >= 120, h >= 120
        else { return }

        let rect=CGRect(x: x, y: y, width: w, height: h)
        let configuration=WKSnapshotConfiguration()
        configuration.rect=rect
        let image: PlatformImage? = await withCheckedContinuation { continuation in
            webView.takeSnapshot(with: configuration) { image, _ in
                continuation.resume(returning: image)
            }
        }
        guard let image, Self.looksLikeQR(image) else { return }

        qrImage=image
        phase = .qrReady
        debugPrint(.parsing, "[视频号] 已从微信 iframe 截图提取二维码（\(Int(w))x\(Int(h))）")
    }

    /// 二维码应该是黑白混合；全黑/全白/大片透明的图直接丢掉
    private static func looksLikeQR(_ image: PlatformImage) -> Bool {
        #if os(iOS)
        guard let cg=image.cgImage else { return false }
        #else
        var rect=CGRect(origin: .zero, size: image.size)
        guard let cg=image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return false }
        #endif
        let size=24
        var pixels=[UInt8](repeating: 0, count: size*size*4)
        guard let space=CGColorSpace(name: CGColorSpace.sRGB),
              let context=CGContext(data: &pixels, width: size, height: size,
                                    bitsPerComponent: 8, bytesPerRow: size*4,
                                    space: space,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return false }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: size, height: size))

        var dark=0, light=0, opaque=0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let alpha=pixels[index+3]
            guard alpha >= 128 else { continue }
            opaque += 1
            let luminance=(Int(pixels[index])*299 + Int(pixels[index+1])*587 + Int(pixels[index+2])*114) / 1000
            if luminance < 80 { dark += 1 } else if luminance > 180 { light += 1 }
        }
        guard opaque >= size*size/2 else { return false }
        let darkRatio=Double(dark) / Double(opaque)
        return darkRatio > 0.08 && darkRatio < 0.8 && light > 0
    }

    /// `data:image/png;base64,xxxx` → Data
    private static func decodeDataURL(_ raw: String) -> Data? {
        guard let comma=raw.firstIndex(of: ",") else { return nil }
        let payload=String(raw[raw.index(after: comma)...])
        return Data(base64Encoded: payload)
    }

    private func findWeChatQRCodeUUID() async -> String? {
        let js="""
        (function(){
          const html=document.documentElement.innerHTML;
          const m=html.match(new RegExp('connect/qrcode/([A-Za-z0-9_-]+)'));
          if (m) return m[1];
          for (const el of document.querySelectorAll('iframe,img')) {
            const src=el.src||'';
            const hit=src.match(new RegExp('connect/qrcode/([A-Za-z0-9_-]+)'));
            if (hit) return hit[1];
          }
          return '';
        })();
        """
        let value=await evaluate(js)
        guard let value, !value.isEmpty else { return nil }
        return value
    }

    private func evaluate(_ js: String) async -> String? {
        await withCheckedContinuation { continuation in
            webView.evaluateJavaScript(js) { value, _ in
                continuation.resume(returning: value as? String)
            }
        }
    }

    /// 复核：带 cookie 请求 `/api/getuserinfo`，200 才算真的登录成功
    private static func isLoggedIn(cookieHeader: String) async -> Bool {
        guard let url=URL(string: "https://yuanbao.tencent.com/api/getuserinfo") else { return false }
        do {
            let response=try await VideoHTTP.get(url,
                                                 ua: VideoHTTP.UA.desktopChrome,
                                                 headers: ["Origin": "https://yuanbao.tencent.com",
                                                           "Referer": "https://yuanbao.tencent.com/",
                                                           "Accept": "application/json"],
                                                 cookies: cookieHeader)
            guard (200..<300).contains(response.status) else {
                debugPrint(.parsing, "[视频号] /api/getuserinfo 校验 status=\(response.status)")
                return false
            }
            // 200 还不够：显式错误体（如 {"error":{"code":...}}）也算未登录
            guard let data=response.body.data(using: .utf8),
                  let object=try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else {
                debugPrint(.parsing, "[视频号] /api/getuserinfo 响应不是 JSON")
                return false
            }
            if object["error"] != nil {
                debugPrint(.parsing, "[视频号] /api/getuserinfo 返回错误体")
                return false
            }
            // 只打字段名（不打值），便于确认登录成功时的结构
            debugPrint(.parsing, "[视频号] /api/getuserinfo 字段=\(object.keys.sorted())")
            return true
        } catch {
            debugPrint(.parsing, "[视频号] 登录校验请求失败: \(error.localizedDescription)")
            return false
        }
    }
}

// MARK: - 弹窗（微信登录可能用 window.open）

extension YuanbaoLoginController: WKUIDelegate {
    nonisolated func webView(_ webView: WKWebView,
                             createWebViewWith configuration: WKWebViewConfiguration,
                             for navigationAction: WKNavigationAction,
                             windowFeatures: WKWindowFeatures) -> WKWebView?
    {
        // WKNavigationAction / WKWebView 都是主线程对象：整段跳回主线程处理
        Task { @MainActor in
            // 不新开窗口，直接在当前 WebView 里加载（否则点「微信登录」毫无反应）
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
        }
        return nil
    }
}

// MARK: - 平台外壳

#if os(iOS)
import UIKit

struct YuanbaoLoginWebView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
#elseif os(macOS)
import AppKit

struct YuanbaoLoginWebView: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> WKWebView { webView }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
#endif

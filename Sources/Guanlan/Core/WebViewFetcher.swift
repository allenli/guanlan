import Foundation
import AppKit
import WebKit

/// 通过隐藏的 WKWebView 以浏览器引擎获取页面。
/// 用于 WSJ 中文等带 JS 反爬、URLSession 直接请求会返回 401/403 的来源。
@MainActor
final class WebViewFetcher: NSObject, WKNavigationDelegate {
    static let shared = WebViewFetcher()

    private struct Session {
        let webView: WKWebView
        let continuation: CheckedContinuation<String, Error>
        let timeoutTask: Task<Void, Never>
        let waitAfterFinish: TimeInterval
    }

    private var sessions: [ObjectIdentifier: Session] = [:]
    private let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    func fetchHTML(
        url: URL,
        timeout: TimeInterval = 20,
        waitAfterFinish: TimeInterval = 2.0
    ) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let configuration = WKWebViewConfiguration()
            configuration.websiteDataStore = .default()
            let webView = WKWebView(
                frame: NSRect(x: 0, y: 0, width: 1200, height: 800),
                configuration: configuration
            )
            webView.customUserAgent = userAgent
            webView.navigationDelegate = self
            let id = ObjectIdentifier(webView)

            let timeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                guard let self, self.sessions[id] != nil else { return }
                self.finish(id: id, result: .failure(HTTPError.timedOut))
            }
            sessions[id] = Session(
                webView: webView,
                continuation: continuation,
                timeoutTask: timeoutTask,
                waitAfterFinish: waitAfterFinish
            )
            webView.load(URLRequest(url: url, timeoutInterval: timeout))
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let id = ObjectIdentifier(webView)
        guard let session = sessions[id] else { return }
        Task { @MainActor [weak self, weak webView] in
            try? await Task.sleep(nanoseconds: UInt64(session.waitAfterFinish * 1_000_000_000))
            guard let self, let webView, self.sessions[id] != nil else { return }
            webView.evaluateJavaScript("document.documentElement.outerHTML") { value, error in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let error {
                        self.finish(id: id, result: .failure(error))
                    } else if let html = value as? String, !html.isEmpty {
                        self.finish(id: id, result: .success(html))
                    } else {
                        self.finish(id: id, result: .failure(HTTPError.emptyResponse))
                    }
                }
            }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(id: ObjectIdentifier(webView), result: .failure(error))
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(id: ObjectIdentifier(webView), result: .failure(error))
    }

    private func finish(id: ObjectIdentifier, result: Result<String, Error>) {
        guard let session = sessions.removeValue(forKey: id) else { return }
        session.timeoutTask.cancel()
        session.webView.stopLoading()
        session.webView.navigationDelegate = nil
        switch result {
        case .success(let html):
            session.continuation.resume(returning: html)
        case .failure(let error):
            session.continuation.resume(throwing: error)
        }
    }
}

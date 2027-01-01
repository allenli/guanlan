import Foundation

// MARK: - HTTP 响应

struct HTTPResponse {
    var data: Data
    var statusCode: Int
    var headers: [String: String]
    var finalURL: URL?
    var requestedURL: String
    var latencyMilliseconds: Int
    var mimeType: String?
    var redirected: Bool

    var isSuccess: Bool { (200..<300).contains(statusCode) }

    var contentType: String {
        headers["content-type"] ?? mimeType ?? ""
    }

    func header(_ name: String) -> String? {
        headers[name.lowercased()]
    }

    /// 部分站点会用 200 + 验证页拦截非浏览器请求。
    var looksLikeBotChallenge: Bool {
        let text = String(TextDecoding.string(from: data, contentType: contentType).lowercased().prefix(3000))
        let markers = [
            "just a moment", "cf-chl", "checking your browser", "enable javascript and cookies",
            "captcha", "verify you are human", "访问验证", "安全验证", "人机验证"
        ]
        return markers.contains { text.contains($0) }
    }
}

// MARK: - HTTP 错误

enum HTTPError: LocalizedError {
    case invalidURL(String)
    case transport(String)
    case timedOut
    case httpStatus(Int, String)
    case emptyResponse
    case insecureTLS(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case let .invalidURL(url): return "无效的网址：\(url)"
        case let .transport(message): return "网络错误：\(message)"
        case .timedOut: return "连接超时"
        case let .httpStatus(code, message): return "服务器返回 HTTP \(code)\(message.isEmpty ? "" : "（\(message)）")"
        case .emptyResponse: return "服务器返回了空内容"
        case let .insecureTLS(message): return "TLS 证书校验失败：\(message)"
        case .cancelled: return "请求已取消"
        }
    }

    /// 面向用户的排查建议。
    var userHint: String {
        switch self {
        case .invalidURL:
            return "请检查网址格式，例如 https://example.com/feed"
        case .transport, .timedOut, .insecureTLS:
            return "当前网络可能限制访问该站点。可在「设置 › 网络」中配置本地代理，或稍后重试。"
        case let .httpStatus(code, _):
            switch code {
            case 401, 403:
                return "服务器拒绝了请求，可能需要登录或更换 User-Agent，也可能存在地区限制。"
            case 404:
                return "订阅地址不存在，可尝试「自动发现」重新探测。"
            case 429:
                return "请求过于频繁，请降低刷新频率后重试。"
            case 451:
                return "该内容因法律或地区原因不可用。"
            default:
                return "服务器暂时不可用，客户端稍后会自动重试。"
            }
        case .emptyResponse:
            return "可尝试更换网络、配置代理，或改用「网页智能解析」模式。"
        case .cancelled:
            return ""
        }
    }

    var isLikelyNetworkBlock: Bool {
        switch self {
        case .transport, .timedOut, .insecureTLS:
            return true
        case let .httpStatus(code, _):
            return code == 403 || code == 451 || code == 407
        default:
            return false
        }
    }
}

// MARK: - HTTP 请求

struct HTTPRequest {
    var url: String
    var method: String = "GET"
    var headers: [String: String] = [:]
    var timeout: TimeInterval?
    var accept: String = "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"

    init(url: String, method: String = "GET") {
        self.url = url
        self.method = method
    }
}

// MARK: - 文本编码

enum TextDecoding {
    /// 根据 BOM、Content-Type、XML 声明与 meta charset 猜测编码。
    static func string(from data: Data, contentType: String?) -> String {
        guard !data.isEmpty else { return "" }

        // BOM
        if data.count >= 3, data[0] == 0xEF, data[1] == 0xBB, data[2] == 0xBF {
            return String(decoding: data.dropFirst(3), as: UTF8.self)
        }
        if data.count >= 4, data[0] == 0xFF, data[1] == 0xFE {
            return String(data: data, encoding: .utf16LittleEndian) ?? String(decoding: data, as: UTF8.self)
        }
        if data.count >= 4, data[0] == 0xFE, data[1] == 0xFF {
            return String(data: data, encoding: .utf16BigEndian) ?? String(decoding: data, as: UTF8.self)
        }

        let head = String(decoding: data.prefix(4096), as: UTF8.self)
        if let charset = detectCharset(in: head, contentType: contentType) {
            let normalized = charset.lowercased()
            if normalized.contains("gb") || normalized.contains("gbk") || normalized.contains("gb2312") || normalized.contains("gb18030") {
                if let string = decode(data, encoding: gb18030Encoding) { return string }
            }
            if normalized.contains("big5") {
                if let string = decode(data, encoding: big5Encoding) { return string }
            }
            if let encoding = stringEncoding(for: normalized), let string = decode(data, encoding: encoding) {
                return string
            }
        }

        if let string = String(data: data, encoding: .utf8) {
            return string
        }
        if let string = decode(data, encoding: gb18030Encoding) {
            return string
        }
        if let string = decode(data, encoding: big5Encoding) {
            return string
        }
        return String(decoding: data, as: UTF8.self)
    }

    static func detectCharset(in head: String, contentType: String?) -> String? {
        if let contentType, let range = contentType.range(of: "charset=", options: [.caseInsensitive]) {
            let charset = String(contentType[range.upperBound...])
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"' ;"))
            if !charset.isEmpty { return charset }
        }
        let lowercased = head.lowercased()
        if let range = lowercased.range(of: "encoding=") {
            let rest = String(head[range.upperBound...])
            let charset = rest.prefix(20).split(whereSeparator: { $0 == "\"" || $0 == "'" || $0 == " " || $0 == "?" || $0 == ">" }).first.map(String.init) ?? ""
            if !charset.isEmpty { return charset }
        }
        if let range = lowercased.range(of: "charset=") {
            let rest = String(head[range.upperBound...])
            let charset = rest.prefix(20).split(whereSeparator: { $0 == "\"" || $0 == "'" || $0 == " " || $0 == ">" || $0 == "/" }).first.map(String.init) ?? ""
            if !charset.isEmpty { return charset }
        }
        return nil
    }

    private static let gb18030Encoding: UInt = CFStringConvertEncodingToNSStringEncoding(
        CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
    )

    private static let big5Encoding: UInt = CFStringConvertEncodingToNSStringEncoding(
        CFStringEncoding(CFStringEncodings.big5.rawValue)
    )

    private static func decode(_ data: Data, encoding: UInt) -> String? {
        NSString(data: data, encoding: encoding) as String?
    }

    private static func decode(_ data: Data, encoding: String.Encoding) -> String? {
        String(data: data, encoding: encoding)
    }

    private static func stringEncoding(for charset: String) -> String.Encoding? {
        switch charset {
        case "utf-8", "utf8": return .utf8
        case "iso-8859-1", "latin1": return .isoLatin1
        case "utf-16", "utf16": return .utf16
        case "shift_jis", "sjis": return .shiftJIS
        case "euc-jp": return .japaneseEUC
        case "windows-1252", "cp1252": return .windowsCP1252
        case "iso-2022-jp": return .iso2022JP
        default: return nil
        }
    }
}

// MARK: - 会话代理认证

private final class NetworkSessionDelegate: NSObject, URLSessionDelegate, URLSessionTaskDelegate {
    var proxyUsername: String?
    var proxyPassword: String?
    var allowInsecureTLS: Bool = false

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        handle(challenge: challenge, completionHandler: completionHandler)
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        handle(challenge: challenge, completionHandler: completionHandler)
    }

    private func handle(
        challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        let method = challenge.protectionSpace.authenticationMethod
        if method == NSURLAuthenticationMethodServerTrust {
            if allowInsecureTLS, let trust = challenge.protectionSpace.serverTrust {
                completionHandler(.useCredential, URLCredential(trust: trust))
            } else {
                completionHandler(.performDefaultHandling, nil)
            }
            return
        }
        if let username = proxyUsername, !username.isEmpty,
           method == NSURLAuthenticationMethodHTTPBasic || method == NSURLAuthenticationMethodHTTPDigest || challenge.protectionSpace.proxyType != nil {
            let credential = URLCredential(user: username, password: proxyPassword ?? "", persistence: .forSession)
            completionHandler(.useCredential, credential)
            return
        }
        completionHandler(.performDefaultHandling, nil)
    }
}

// MARK: - 网络客户端

/// 负责处理代理、自定义 UA、超时、重试与编码的 HTTP 客户端。
final class NetworkClient {
    let settings: NetworkSettings
    private let session: URLSession
    private let delegate: NetworkSessionDelegate

    init(settings: NetworkSettings) {
        self.settings = settings
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = settings.timeoutSeconds
        configuration.timeoutIntervalForResource = settings.timeoutSeconds * 2
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpShouldSetCookies = true
        configuration.httpCookieStorage = HTTPCookieStorage.shared
        configuration.httpAdditionalHeaders = [
            "User-Agent": settings.effectiveUserAgent,
            "Accept-Language": "zh-CN,zh;q=0.9,en-US;q=0.8,en;q=0.7"
        ]
        configuration.waitsForConnectivity = false

        switch settings.proxyMode {
        case .system:
            break
        case .disabled:
            configuration.connectionProxyDictionary = [:]
        case .manual:
            let host = settings.proxyHost.trimmingCharacters(in: .whitespaces)
            if !host.isEmpty, settings.proxyPort > 0 {
                if settings.proxyType == .socks5 {
                    configuration.connectionProxyDictionary = [
                        "SOCKSEnable": 1,
                        "SOCKSProxy": host,
                        "SOCKSPort": settings.proxyPort
                    ]
                } else {
                    configuration.connectionProxyDictionary = [
                        "HTTPEnable": 1,
                        "HTTPProxy": host,
                        "HTTPPort": settings.proxyPort,
                        "HTTPSEnable": 1,
                        "HTTPSProxy": host,
                        "HTTPSPort": settings.proxyPort
                    ]
                }
            }
        }

        let delegate = NetworkSessionDelegate()
        delegate.proxyUsername = settings.proxyUsername
        delegate.proxyPassword = settings.proxyPassword
        delegate.allowInsecureTLS = settings.allowInsecureTLS
        self.delegate = delegate
        self.session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
    }

    deinit {
        session.invalidateAndCancel()
    }

    // MARK: 请求

    func fetch(_ request: HTTPRequest) async throws -> HTTPResponse {
        guard let url = URL(string: request.url), URLTool.isHTTP(request.url) else {
            throw HTTPError.invalidURL(request.url)
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = request.method
        urlRequest.timeoutInterval = request.timeout ?? settings.timeoutSeconds
        urlRequest.setValue(settings.effectiveUserAgent, forHTTPHeaderField: "User-Agent")
        urlRequest.setValue(request.accept, forHTTPHeaderField: "Accept")
        urlRequest.setValue("zh-CN,zh;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")
        urlRequest.setValue("gzip, deflate, br", forHTTPHeaderField: "Accept-Encoding")
        for (key, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: key)
        }

        let start = Date()
        do {
            let (data, response) = try await session.data(for: urlRequest)
            let elapsed = Int(Date().timeIntervalSince(start) * 1000)
            guard let http = response as? HTTPURLResponse else {
                throw HTTPError.transport("收到非 HTTP 响应")
            }
            var headers: [String: String] = [:]
            for (key, value) in http.allHeaderFields {
                headers[String(describing: key).lowercased()] = String(describing: value)
            }
            let finalURL = http.url
            let redirected = finalURL.map { URLTool.dedupeKey($0.absoluteString) != URLTool.dedupeKey(url.absoluteString) } ?? false
            let responseObject = HTTPResponse(
                data: data,
                statusCode: http.statusCode,
                headers: headers,
                finalURL: finalURL,
                requestedURL: request.url,
                latencyMilliseconds: elapsed,
                mimeType: http.mimeType,
                redirected: redirected
            )
            if !(200..<300).contains(http.statusCode) {
                let message = String(data: data.prefix(300), encoding: .utf8).map { HTMLText.plainText($0) } ?? ""
                throw HTTPError.httpStatus(http.statusCode, String(message.prefix(120)))
            }
            if data.isEmpty {
                throw HTTPError.emptyResponse
            }
            return responseObject
        } catch let error as HTTPError {
            throw error
        } catch let error as URLError {
            if error.code == .cancelled { throw HTTPError.cancelled }
            if error.code == .timedOut { throw HTTPError.timedOut }
            if error.code == .serverCertificateUntrusted || error.code == .secureConnectionFailed || error.code == .serverCertificateHasBadDate {
                throw HTTPError.insecureTLS(error.localizedDescription)
            }
            throw HTTPError.transport(error.localizedDescription)
        } catch {
            throw HTTPError.transport(error.localizedDescription)
        }
    }

    /// 带指数退避的重试（仅对网络错误与 5xx/429 重试）。
    func fetchWithRetry(_ request: HTTPRequest, retries: Int? = nil) async throws -> HTTPResponse {
        let maxRetries = max(0, retries ?? settings.retryCount)
        var attempt = 0
        var lastError: Error?
        while attempt <= maxRetries {
            do {
                return try await fetch(request)
            } catch let error as HTTPError {
                lastError = error
                switch error {
                case .cancelled, .invalidURL, .timedOut:
                    throw error
                case let .httpStatus(code, _):
                    if code != 429 && code != 408 && code < 500 {
                        throw error
                    }
                default:
                    break
                }
            } catch {
                lastError = error
            }
            attempt += 1
            if attempt > maxRetries { break }
            try? await Task.sleep(nanoseconds: UInt64(300_000_000 * pow(2.0, Double(attempt - 1))))
        }
        throw lastError ?? HTTPError.transport("请求失败")
    }

    /// 便捷方法：直接获取文本。
    func fetchText(_ request: HTTPRequest) async throws -> (text: String, response: HTTPResponse) {
        let response = try await fetchWithRetry(request)
        let text = TextDecoding.string(from: response.data, contentType: response.contentType)
        return (text, response)
    }
}

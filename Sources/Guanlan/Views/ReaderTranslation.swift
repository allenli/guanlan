import SwiftUI

#if canImport(Translation)
import Translation
#endif

/// 阅读器中的“一键译成简体中文”按钮。
/// 使用 macOS 系统 Translation 框架在本地/系统翻译服务中完成翻译；
/// 首次使用若缺少语言包，系统会提示下载。
@available(macOS 15.0, *)
struct ReaderTranslationControl: View {
    let title: String
    let contentHTML: String
    let isBodyLoading: Bool
    @Binding var showingTranslation: Bool
    let hasTranslation: Bool
    let onTranslated: (TranslatedArticle) -> Void
    let onError: (String) -> Void

    @Environment(\.instrumentAccent) private var accent
    @State private var configuration: TranslationSession.Configuration?
    @State private var isTranslating = false
    @State private var blocks: [TranslationBlock] = []
    @State private var pendingTitle = ""
    @State private var autoAttemptedLength = -1
    @State private var translationDone = 0
    @State private var translationTotal = 0
    @State private var translationToken = UUID()
    @State private var watchdogTask: Task<Void, Never>?
    @State private var autoStartTask: Task<Void, Never>?
    @State private var directTranslationTask: Task<Void, Never>?

    private var labelText: String {
        if isTranslating {
            return translationTotal > 0 ? "译中 \(translationDone)/\(translationTotal)" : "译中"
        }
        if hasTranslation { return showingTranslation ? "原文" : "对照" }
        return "译"
    }

    private var helpText: String {
        if isTranslating { return "正在生成中英对照…" }
        if hasTranslation {
            return showingTranslation ? "仅显示英文原文" : "显示中英对照"
        }
        return "一键翻译为简体中文（中英对照）"
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if isTranslating {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.65)
                        .frame(width: 11, height: 11)
                } else {
                    Image(systemName: showingTranslation ? "text.book.closed" : "character.bubble")
                        .font(.system(size: 9, weight: .medium))
                }
                Text(labelText)
                    .font(InstrumentFont.ui(9.5, weight: .medium))
            }
            .foregroundStyle(showingTranslation ? accent.primary : InstrumentColor.textSecondary)
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(showingTranslation ? accent.primary.opacity(0.12) : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .disabled(isTranslating || contentHTML.isEmpty)
        .help(helpText)
        .onAppear { scheduleAutoStart() }
        .onChange(of: contentHTML) { _, _ in
            scheduleAutoStart()
        }
        .onChange(of: isBodyLoading) { _, _ in
            scheduleAutoStart()
        }
        .onDisappear {
            watchdogTask?.cancel()
            autoStartTask?.cancel()
            directTranslationTask?.cancel()
        }
        .translationTask(configuration) { session in
            await translate(with: session)
        }
    }

    /// 英文文章默认自动生成中英对照；若系统翻译语言包失败，保留英文并允许手动重试。
    private func scheduleAutoStart() {
        guard !isTranslating, !contentHTML.isEmpty else { return }
        autoStartTask?.cancel()
        autoStartTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            autoStartIfNeeded()
        }
    }

    private func autoStartIfNeeded() {
        guard !isBodyLoading else { return }
        guard !isTranslating, !contentHTML.isEmpty else { return }
        let length = contentHTML.count
        guard length != autoAttemptedLength else { return }
        autoAttemptedLength = length
        beginTranslation()
    }

    private func action() {
        if showingTranslation {
            showingTranslation = false
            return
        }
        if hasTranslation {
            showingTranslation = true
            return
        }
        beginTranslation()
    }

    private func beginTranslation() {
        let extracted = ArticleTranslation.blocks(from: contentHTML)
        guard !extracted.isEmpty else {
            onError("没有可翻译的正文内容")
            return
        }
        blocks = extracted
        pendingTitle = title
        translationDone = 0
        translationTotal = 0
        isTranslating = true
        translationToken = UUID()

        if #available(macOS 26.0, *) {
            startDirectTranslation(token: translationToken)
        } else {
            startWatchdog(for: translationToken, seconds: 60)
            configuration = TranslationSession.Configuration(
                source: Locale.Language(identifier: "en"),
                target: Locale.Language(identifier: "zh-Hans")
            )
        }
    }

    @available(macOS 26.0, *)
    private func startDirectTranslation(token: UUID) {
        let blocksSnapshot = blocks
        let titleSnapshot = pendingTitle
        directTranslationTask?.cancel()
        directTranslationTask = Task { @MainActor in
            do {
                let article = try await DirectTranslationService.translate(
                    title: titleSnapshot,
                    blocks: blocksSnapshot
                ) { done, total in
                    guard translationToken == token else { return }
                    translationDone = done
                    translationTotal = total
                }
                guard translationToken == token else { return }
                watchdogTask?.cancel()
                watchdogTask = nil
                isTranslating = false
                translationDone = 0
                translationTotal = 0
                configuration = nil
                onTranslated(article)
                showingTranslation = true
            } catch {
                guard translationToken == token else { return }
                finishWithError("翻译未完成：\(error.localizedDescription)。请确认系统英文到简体中文语言包已安装后重试。", token: token)
            }
        }
    }

    @MainActor
    private func translate(with session: TranslationSession) async {
        // 会话已启动，取消“启动超时”看门狗，改为整体超时。
        watchdogTask?.cancel()
        let token = translationToken
        let blocksSnapshot = blocks
        let titleSnapshot = pendingTitle
        var requests = [TranslationSession.Request(sourceText: titleSnapshot, clientIdentifier: "title")]
        for block in blocksSnapshot where !block.text.isEmpty {
            requests.append(
                TranslationSession.Request(
                    sourceText: block.text,
                    clientIdentifier: String(block.id)
                )
            )
        }

        // 长文章一次提交上百个文本块，系统翻译可能长时间无响应，分块提交。
        let chunkSize = 18
        var chunks: [[TranslationSession.Request]] = []
        var index = 0
        while index < requests.count {
            let end = min(index + chunkSize, requests.count)
            chunks.append(Array(requests[index..<end]))
            index = end
        }
        guard !chunks.isEmpty else {
            finishWithError("没有可翻译的正文内容", token: token)
            return
        }
        translationDone = 0
        translationTotal = chunks.count
        startWatchdog(for: token, seconds: 180)

        do {
            // 保持在 MainActor 上直接调用 TranslationSession；不要放进 TaskGroup，
            // 否则系统翻译会话可能迟迟不返回，按钮会永远停在“译中”。
            // 语言包已安装时 prepareTranslation 可能长时间挂起；直接请求翻译更稳定。
            var translations: [Int: String] = [:]
            var translatedTitle = titleSnapshot
            for (chunkIndex, chunk) in chunks.enumerated() {
                try Task.checkCancellation()
                let responses = try await session.translations(from: chunk)
                guard translationToken == token else { return }
                for response in responses {
                    guard let identifier = response.clientIdentifier else { continue }
                    if identifier == "title" {
                        translatedTitle = response.targetText
                    } else if let blockID = Int(identifier) {
                        translations[blockID] = response.targetText
                    }
                }
                translationDone = chunkIndex + 1
            }

            guard translationToken == token else { return }
            let html = ArticleTranslation.buildHTML(
                blocks: blocksSnapshot,
                translations: translations,
                bilingual: true
            )
            watchdogTask?.cancel()
            isTranslating = false
            translationDone = 0
            translationTotal = 0
            configuration = nil
            onTranslated(TranslatedArticle(title: translatedTitle, contentHTML: html))
            showingTranslation = true
        } catch {
            guard translationToken == token else { return }
            finishWithError("翻译未完成：\(error.localizedDescription)。如系统语言包未安装，请在 系统设置 › 通用 › 语言与地区 中下载英文到简体中文的语言包后重试。", token: token)
        }
    }

    private func startWatchdog(for token: UUID, seconds: Double) {
        watchdogTask?.cancel()
        watchdogTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard translationToken == token, isTranslating else { return }
            finishWithError("翻译服务没有响应（超时）。请确认系统语言包已安装后重试。", token: token)
        }
    }

    private func finishWithError(_ message: String, token: UUID) {
        guard translationToken == token else { return }
        translationToken = UUID()
        watchdogTask?.cancel()
        watchdogTask = nil
        isTranslating = false
        translationDone = 0
        translationTotal = 0
        configuration = nil
        onError(message)
    }
}


#if canImport(Translation)
/// macOS 26+ 可直接创建 TranslationSession，不依赖 SwiftUI translationTask，
/// 避免 prepare/translationTask 在部分系统上长时间挂起。
@available(macOS 26.0, *)
enum DirectTranslationService {
    static func translate(
        title: String,
        blocks: [TranslationBlock],
        onProgress: @MainActor @escaping (Int, Int) -> Void
    ) async throws -> TranslatedArticle {
        let session = TranslationSession(
            installedSource: Locale.Language(identifier: "en"),
            target: Locale.Language(identifier: "zh-Hans")
        )
        var requests = [TranslationSession.Request(sourceText: title, clientIdentifier: "title")]
        for block in blocks where !block.text.isEmpty {
            requests.append(TranslationSession.Request(
                sourceText: block.text,
                clientIdentifier: String(block.id)
            ))
        }

        let chunkSize = 18
        let chunks = stride(from: 0, to: requests.count, by: chunkSize).map {
            Array(requests[$0..<min($0 + chunkSize, requests.count)])
        }
        var translations: [Int: String] = [:]
        var translatedTitle = title

        for (index, chunk) in chunks.enumerated() {
            let responses = try await session.translations(from: chunk)
            for response in responses {
                guard let identifier = response.clientIdentifier else { continue }
                if identifier == "title" {
                    translatedTitle = response.targetText
                } else if let blockID = Int(identifier) {
                    translations[blockID] = response.targetText
                }
            }
            await onProgress(index + 1, chunks.count)
        }

        let html = ArticleTranslation.buildHTML(
            blocks: blocks,
            translations: translations,
            bilingual: true
        )
        return TranslatedArticle(title: translatedTitle, contentHTML: html)
    }
}
#endif

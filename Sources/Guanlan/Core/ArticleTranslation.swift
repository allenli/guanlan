import Foundation

/// 阅读模式的机器翻译数据模型。
/// 只把可读文本块交给系统翻译，图片保留原位置。
struct TranslationBlock: Identifiable, Hashable {
    enum Kind: Hashable {
        case heading(level: Int)
        case paragraph
        case quote
        case listItem
        case image
    }

    var id: Int
    var kind: Kind
    /// 需要翻译的文本；图片块中为图注（可能为空）。
    var text: String
    var imageURL: String?
}

struct TranslatedArticle {
    var title: String
    var contentHTML: String
}

enum ArticleTranslation {
    private static let blockPattern = #"<figure\b[^>]*>[\s\S]*?</figure>|<(p|h[1-6]|li|figcaption|blockquote|pre)\b[^>]*>([\s\S]*?)</\1\s*>|<img\b[^>]*>"#
    private static let imageSourcePattern = #"<img\b[^>]*\bsrc\s*=\s*["']([^"']+)["']"#
    private static let captionPattern = #"<figcaption\b[^>]*>([\s\S]*?)</figcaption>"#

    static func isLikelyEnglish(title: String, contentHTML: String, sourceLanguage: String?) -> Bool {
        let language = sourceLanguage?.lowercased() ?? ""
        if language.hasPrefix("en") { return true }

        let plain = title + " " + HTMLText.plainText(contentHTML)
        let letters = plain.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
        guard letters >= 40 else { return false }
        let latin = plain.unicodeScalars.filter {
            $0.value < 128 && CharacterSet.letters.contains($0)
        }.count
        return Double(latin) / Double(letters) >= 0.65
    }

    /// 从阅读模式 HTML 中按原顺序提取段落、标题、列表、引文和图片。
    static func blocks(from contentHTML: String) -> [TranslationBlock] {
        guard let regex = try? NSRegularExpression(
            pattern: blockPattern,
            options: [.caseInsensitive]
        ) else {
            return fallbackBlocks(from: contentHTML)
        }

        let ns = contentHTML as NSString
        let matches = regex.matches(in: contentHTML, range: NSRange(location: 0, length: ns.length))
        var blocks: [TranslationBlock] = []
        var lastText = ""

        for match in matches {
            let full = ns.substring(with: match.range)
            let lowered = full.lowercased()

            if lowered.hasPrefix("<figure") {
                guard let imageURL = firstGroup(imageSourcePattern, in: full),
                      URLTool.isHTTP(imageURL) else { continue }
                let caption = firstGroup(captionPattern, in: full)
                    .map { HTMLText.plainText($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
                blocks.append(TranslationBlock(id: blocks.count, kind: .image, text: caption, imageURL: imageURL))
                lastText = ""
                continue
            }

            if lowered.hasPrefix("<img") {
                guard let imageURL = firstGroup(imageSourcePattern, in: full),
                      URLTool.isHTTP(imageURL) else { continue }
                blocks.append(TranslationBlock(id: blocks.count, kind: .image, text: "", imageURL: imageURL))
                lastText = ""
                continue
            }

            guard match.numberOfRanges >= 3 else { continue }
            let tag = ns.substring(with: match.range(at: 1)).lowercased()
            if tag == "pre" { continue }
            let inner = ns.substring(with: match.range(at: 2))
            let text = HTMLText.plainText(inner)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard text.count >= 2, text != lastText else { continue }

            let kind: TranslationBlock.Kind
            switch tag {
            case "h1", "h2", "h3", "h4", "h5", "h6":
                kind = .heading(level: Int(tag.dropFirst()) ?? 2)
            case "blockquote":
                kind = .quote
            case "li":
                kind = .listItem
            default:
                kind = .paragraph
            }
            blocks.append(TranslationBlock(id: blocks.count, kind: kind, text: text, imageURL: nil))
            lastText = text
            if blocks.count >= 140 { break }
        }

        if blocks.isEmpty {
            return fallbackBlocks(from: contentHTML)
        }
        return blocks
    }

    /// 将翻译结果重新组装成阅读模式 HTML（保留图片与图注）。
    /// `bilingual == true` 时同时保留英文原文与中文译文，形成中英对照。
    static func buildHTML(
        blocks: [TranslationBlock],
        translations: [Int: String],
        bilingual: Bool = false
    ) -> String {
        var output = ""
        var listItems: [(source: String, translation: String)] = []

        func flushList() {
            guard !listItems.isEmpty else { return }
            output += "<ul>"
            for item in listItems {
                if bilingual {
                    output += "<li><span class=\"bilingual-original\">\(HTMLText.escape(item.source))</span>"
                    if !item.translation.isEmpty {
                        output += "<span class=\"bilingual-translation\">\(HTMLText.escape(item.translation))</span>"
                    }
                    output += "</li>"
                } else {
                    let text = item.translation.isEmpty ? item.source : item.translation
                    output += "<li>\(HTMLText.escape(text))</li>"
                }
            }
            output += "</ul>"
            listItems.removeAll()
        }

        for block in blocks {
            let source = block.text
            let suppliedTranslation = translations[block.id] ?? ""
            let translated = suppliedTranslation.isEmpty ? source : suppliedTranslation
            switch block.kind {
            case .listItem:
                if !source.isEmpty {
                    listItems.append((source, suppliedTranslation))
                }
                continue
            default:
                flushList()
            }

            switch block.kind {
            case .heading(let level):
                guard !translated.isEmpty else { continue }
                let tag = level <= 2 ? "h2" : "h3"
                if bilingual {
                    output += "<\(tag)>\(HTMLText.escape(source))</\(tag)>"
                    if !suppliedTranslation.isEmpty {
                        output += "<p class=\"bilingual-translation bilingual-heading\">\(HTMLText.escape(suppliedTranslation))</p>"
                    }
                } else {
                    output += "<\(tag)>\(HTMLText.escape(translated))</\(tag)>"
                }
            case .paragraph:
                guard !translated.isEmpty else { continue }
                if bilingual {
                    output += "<p class=\"bilingual-original\">\(HTMLText.escape(source))</p>"
                    if !suppliedTranslation.isEmpty {
                        output += "<p class=\"bilingual-translation\">\(HTMLText.escape(suppliedTranslation))</p>"
                    }
                } else {
                    output += "<p>\(HTMLText.escape(translated))</p>"
                }
            case .quote:
                guard !translated.isEmpty else { continue }
                if bilingual {
                    output += "<blockquote><p class=\"bilingual-original\">\(HTMLText.escape(source))</p>"
                    if !suppliedTranslation.isEmpty {
                        output += "<p class=\"bilingual-translation\">\(HTMLText.escape(suppliedTranslation))</p>"
                    }
                    output += "</blockquote>"
                } else {
                    output += "<blockquote><p>\(HTMLText.escape(translated))</p></blockquote>"
                }
            case .image:
                guard let imageURL = block.imageURL else { continue }
                var figure = "<figure class=\"reader-figure\">"
                figure += "<img src=\"\(HTMLText.escape(imageURL, quote: true))\" alt=\"\" loading=\"lazy\" referrerpolicy=\"origin\">"
                if !source.isEmpty || !suppliedTranslation.isEmpty {
                    figure += "<figcaption>"
                    if bilingual {
                        if !source.isEmpty {
                            figure += "<span class=\"bilingual-original\">\(HTMLText.escape(source))</span>"
                        }
                        if !suppliedTranslation.isEmpty {
                            figure += "<span class=\"bilingual-translation\">\(HTMLText.escape(suppliedTranslation))</span>"
                        }
                    } else {
                        figure += HTMLText.escape(translated)
                    }
                    figure += "</figcaption>"
                }
                figure += "</figure>"
                output += figure
            case .listItem:
                break
            }
        }
        flushList()
        return output
    }

    // MARK: - 辅助

    private static func fallbackBlocks(from contentHTML: String) -> [TranslationBlock] {
        let text = HTMLText.plainText(contentHTML)
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 2 }
        return text.prefix(140).enumerated().map { index, value in
            TranslationBlock(id: index, kind: .paragraph, text: value, imageURL: nil)
        }
    }

    private static func firstGroup(_ pattern: String, in string: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let ns = string as NSString
        guard let match = regex.firstMatch(in: string, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges >= 2 else { return nil }
        return ns.substring(with: match.range(at: 1))
    }
}

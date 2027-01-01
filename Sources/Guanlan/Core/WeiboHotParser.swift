import Foundation

/// 解析微博公开热搜接口（https://weibo.com/ajax/side/hotSearch）。
/// 只保留公开趋势词条，过滤接口明确标记的广告与推广话题。
enum WeiboHotParser {
    static func parse(data: Data, source: NewsSource, now: Date = Date()) -> [Article] {
        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let payload = root["data"] as? [String: Any]
        else {
            return []
        }

        var entries: [[String: Any]] = []
        if let official = payload["hotgovs"] as? [[String: Any]] {
            entries.append(contentsOf: official)
        }
        if let realtime = payload["realtime"] as? [[String: Any]] {
            entries.append(contentsOf: realtime)
        }
        guard !entries.isEmpty else { return [] }

        var articles: [Article] = []
        var seen = Set<String>()

        for entry in entries {
            if isAdvertisement(entry) { continue }
            guard let rawWord = (entry["word"] as? String) ?? (entry["word_scheme"] as? String) else { continue }
            let title = cleanWord(rawWord)
            guard title.count >= 2 else { continue }
            guard !AdFilter.isLikelyAdTitle(title) else { continue }

            let externalKey = "weibo-hot-\(title)"
            let id = StableID.articleID(sourceID: source.id, externalKey: externalKey)
            guard seen.insert(id).inserted else { continue }

            let note = (entry["note"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let heat = entry["num"] as? Int
            let category = (entry["flag_desc"] as? String)
                ?? (entry["label_name"] as? String)
                ?? (entry["icon_desc"] as? String)

            var summaryParts: [String] = []
            if let note, !note.isEmpty, note != title {
                summaryParts.append(note)
            }
            if let heat, heat > 0 {
                summaryParts.append("热度 \(formattedHeat(heat))")
            }
            if let category, !category.isEmpty {
                summaryParts.append(category)
            }
            if summaryParts.isEmpty {
                summaryParts.append("微博热搜话题")
            }

            let article = Article(
                id: id,
                sourceID: source.id,
                title: title,
                link: searchURL(for: rawWord),
                summary: summaryParts.joined(separator: " · "),
                contentHTML: nil,
                author: "微博热搜",
                publishedAt: now,
                fetchedAt: now,
                tags: ["微博热搜"],
                paywall: .free,
                wordCount: TextMetrics.wordCount(title + " " + summaryParts.joined(separator: " ")),
                language: "zh-Hans"
            )
            articles.append(article)
        }

        return Array(articles.prefix(source.maxItems))
    }

    private static func isAdvertisement(_ entry: [String: Any]) -> Bool {
        if let value = entry["is_ad"] as? Int, value == 1 { return true }
        if let value = entry["is_ad"] as? Bool, value { return true }
        if let value = entry["topic_ad"] as? Int, value == 1 { return true }
        if let value = entry["topic_ad"] as? Bool, value { return true }
        let text = ((entry["word"] as? String) ?? "") + " " + ((entry["note"] as? String) ?? "")
        let lowercased = text.lowercased()
        let markers = ["广告", "推广", "赞助", "品牌合作", "advertorial", "sponsored"]
        return markers.contains(where: { lowercased.contains($0) })
    }

    private static func cleanWord(_ word: String) -> String {
        var value = word.trimmingCharacters(in: .whitespacesAndNewlines)
        value = value.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func searchURL(for word: String) -> String {
        var components = URLComponents(string: "https://s.weibo.com/weibo")
        components?.queryItems = [URLQueryItem(name: "q", value: word)]
        return components?.url?.absoluteString ?? "https://s.weibo.com/"
    }

    private static func formattedHeat(_ heat: Int) -> String {
        if heat >= 10_000 {
            return String(format: "%.1f 万", Double(heat) / 10_000)
        }
        return "\(heat)"
    }
}

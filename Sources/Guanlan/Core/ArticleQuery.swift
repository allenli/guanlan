import Foundation

/// 按侧栏选择、搜索词、付费过滤与排序规则筛选文章。
enum ArticleQuery {
    static func filter(
        articles: [Article],
        selection: SidebarSelection?,
        searchText: String,
        sort: ArticleSort,
        includePaywalled: Bool,
        sources: [NewsSource],
        now: Date = Date()
    ) -> [Article] {
        let sourceMap = Dictionary(uniqueKeysWithValues: sources.map { ($0.id, $0) })
        let categorySourceIDs: Set<UUID>?
        if case let .category(categoryID)? = selection {
            categorySourceIDs = Set(sources.filter { $0.categoryID == categoryID }.map(\.id))
        } else {
            categorySourceIDs = nil
        }

        let queryTokens = searchText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)

        let startOfToday = Calendar.current.startOfDay(for: now)

        var result = articles.filter { article in
            switch selection {
            case .none:
                break
            case .some(.smart(.all)):
                break
            case .some(.smart(.unread)):
                if article.isRead { return false }
            case .some(.smart(.favorites)):
                if !article.isFavorite { return false }
            case .some(.smart(.today)):
                if article.timelineDate < startOfToday { return false }
            case let .some(.category(categoryID)):
                guard let categorySourceIDs, categorySourceIDs.contains(article.sourceID) else {
                    _ = categoryID
                    return false
                }
            case let .some(.source(sourceID)):
                if article.sourceID != sourceID { return false }
            }

            if !includePaywalled && article.paywall == .paid {
                return false
            }

            if !queryTokens.isEmpty {
                let sourceName = sourceMap[article.sourceID]?.name ?? ""
                let haystack = (article.title + " " + article.summary + " " + (article.author ?? "") + " " + article.tags.joined(separator: " ") + " " + sourceName).lowercased()
                for token in queryTokens where !haystack.contains(token) {
                    return false
                }
            }
            return true
        }

        switch sort {
        case .newest:
            result.sort { lhs, rhs in
                if lhs.timelineDate == rhs.timelineDate { return lhs.title < rhs.title }
                return lhs.timelineDate > rhs.timelineDate
            }
        case .oldest:
            result.sort { lhs, rhs in
                if lhs.timelineDate == rhs.timelineDate { return lhs.title < rhs.title }
                return lhs.timelineDate < rhs.timelineDate
            }
        case .recentlyFetched:
            result.sort { lhs, rhs in
                if lhs.fetchedAt == rhs.fetchedAt { return lhs.timelineDate > rhs.timelineDate }
                return lhs.fetchedAt > rhs.fetchedAt
            }
        case .source:
            result.sort { lhs, rhs in
                let lhsName = sourceMap[lhs.sourceID]?.name ?? ""
                let rhsName = sourceMap[rhs.sourceID]?.name ?? ""
                if lhsName == rhsName { return lhs.timelineDate > rhs.timelineDate }
                return lhsName.localizedStandardCompare(rhsName) == .orderedAscending
            }
        }
        return result
    }

    /// 侧栏角标：所选范围内的未读数。
    static func unreadCount(
        articles: [Article],
        selection: SidebarSelection,
        includePaywalled: Bool,
        sources: [NewsSource],
        now: Date = Date()
    ) -> Int {
        filter(
            articles: articles,
            selection: selection,
            searchText: "",
            sort: .newest,
            includePaywalled: includePaywalled,
            sources: sources,
            now: now
        ).reduce(into: 0) { count, article in
            if !article.isRead { count += 1 }
        }
    }

    /// 用于状态栏的全局统计。
    static func globalCounts(articles: [Article], includePaywalled: Bool) -> (total: Int, unread: Int) {
        var total = 0
        var unread = 0
        for article in articles {
            if !includePaywalled && article.paywall == .paid { continue }
            total += 1
            if !article.isRead { unread += 1 }
        }
        return (total, unread)
    }
}

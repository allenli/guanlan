import Foundation

/// 广告与推广内容过滤。所有内置源共用同一套保守规则，
/// 避免把正常提及“广告行业”的新闻误判为广告。
enum AdFilter {
    /// 强广告标题标记：成对括号、前缀标签、明确的商业合作措辞。
    private static let strongTitleMarkers: [String] = [
        "【广告】", "[广告]", "（广告）", "(广告)",
        "广告｜", "广告 |", "推广｜", "推广 |",
        "赞助内容", "品牌合作", "商业推广", "广告合作",
        "广告主", "本页广告", "推广内容",
        "advertorial", "sponsored content", "sponsored by", "paid content", "paid post"
    ]

    /// 链接中的广告路径/参数特征，只匹配路径片段，避免误伤正常文章 URL。
    private static let linkMarkers: [String] = [
        "/ad/", "/ads/", "/advert/", "/sponsor/", "/promotion/",
        "advertorial", "sponsor=", "ad_channel=ad", "utm_medium=ad"
    ]

    static func isAdvertisement(title: String, link: String, tags: [String] = []) -> Bool {
        let normalizedTitle = title
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if strongTitleMarkers.contains(where: { normalizedTitle.contains($0.lowercased()) }) {
            return true
        }

        let normalizedLink = link.lowercased()
        if linkMarkers.contains(where: { normalizedLink.contains($0) }) {
            return true
        }

        let normalizedTags = tags.map { $0.lowercased() }
        let adTags = ["广告", "推广", "赞助", "商业合作", "advert", "sponsor", "promotion"]
        if normalizedTags.contains(where: { tag in adTags.contains(where: { tag.contains($0) }) }) {
            return true
        }
        return false
    }

    /// 判断标题是否像广告/推广卡片（用于网页列表解析）。
    static func isLikelyAdTitle(_ title: String) -> Bool {
        isAdvertisement(title: title, link: "", tags: [])
    }
}

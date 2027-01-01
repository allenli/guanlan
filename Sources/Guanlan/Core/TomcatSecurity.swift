import Foundation

/// Apache Tomcat 官方安全页解析。
/// 官方页面按“Fixed in Apache Tomcat x.y.z”分节，每节内可能包含多个 CVE。
enum TomcatOfficialParser {
    private static let releasePattern = #"<h3 id="Fixed_in_Apache_Tomcat_([^"]+)">([\s\S]*?)</h3>"#
    private static let vulnerabilityPattern = #"<p><strong>([\s\S]*?)</strong>\s*<a[^>]*name=(CVE-\d{4}-\d+)[^>]*>[\s\S]*?</a>([\s\S]*?)(?=<p><strong>|$)"#

    static func parse(html: String, pageURL: String, source: NewsSource) -> [Article] {
        guard let releaseRegex = try? NSRegularExpression(pattern: releasePattern, options: [.caseInsensitive]),
              let vulnerabilityRegex = try? NSRegularExpression(pattern: vulnerabilityPattern, options: [.caseInsensitive]) else {
            return []
        }

        let ns = html as NSString
        let releaseMatches = releaseRegex.matches(in: html, range: NSRange(location: 0, length: ns.length))
        guard !releaseMatches.isEmpty else { return [] }

        var articles: [Article] = []
        var seenCVE = Set<String>()

        for (index, releaseMatch) in releaseMatches.enumerated() {
            guard releaseMatch.numberOfRanges >= 3 else { continue }
            let version = ns.substring(with: releaseMatch.range(at: 1))
            let headerHTML = ns.substring(with: releaseMatch.range(at: 2))
            let publishedAt = firstGroup(#"<span class="pull-right">([^<]*)</span>"#, in: headerHTML)
                .flatMap { DateParsing.parse($0) }

            let sectionStart = releaseMatch.range.location + releaseMatch.range.length
            let sectionEnd = index + 1 < releaseMatches.count ? releaseMatches[index + 1].range.location : ns.length
            guard sectionEnd > sectionStart else { continue }
            let section = ns.substring(with: NSRange(location: sectionStart, length: sectionEnd - sectionStart))
            let vulnerabilityMatches = vulnerabilityRegex.matches(in: section, range: NSRange(location: 0, length: (section as NSString).length))

            for vulnerabilityMatch in vulnerabilityMatches {
                guard vulnerabilityMatch.numberOfRanges >= 4 else { continue }
                let sectionNS = section as NSString
                let severityTitle = HTMLText.plainText(sectionNS.substring(with: vulnerabilityMatch.range(at: 1)))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let cveID = sectionNS.substring(with: vulnerabilityMatch.range(at: 2)).uppercased()
                let body = HTMLText.plainText(sectionNS.substring(with: vulnerabilityMatch.range(at: 3)))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cveID.isEmpty, !severityTitle.isEmpty, seenCVE.insert(cveID).inserted else { continue }

                let summary = clipped(body.isEmpty ? severityTitle : body, limit: 1200)
                let title = "\(cveID) · \(clipped(severityTitle, limit: 150))"
                let anchor = "Fixed_in_Apache_Tomcat_\(version)"
                let link = "\(pageURL)#\(anchor)"
                let contentHTML = """
                <p><strong>\(HTMLText.escape(severityTitle))</strong></p>
                <p>\(HTMLText.escape(summary))</p>
                <p>修复版本：Apache Tomcat \(HTMLText.escape(version))</p>
                """
                articles.append(Article(
                    id: StableID.articleID(sourceID: source.id, externalKey: "\(version)-\(cveID)"),
                    sourceID: source.id,
                    title: title,
                    link: link,
                    summary: summary,
                    contentHTML: contentHTML,
                    author: "Apache Tomcat Security Team",
                    publishedAt: publishedAt,
                    fetchedAt: Date(),
                    imageURL: nil,
                    tags: ["Tomcat", "CVE"],
                    paywall: .free,
                    wordCount: TextMetrics.wordCount(summary),
                    language: "en"
                ))
            }
        }

        return Array(articles.sorted {
            ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast)
        }.prefix(160))
    }

    private static func firstGroup(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges >= 2 else { return nil }
        return ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func clipped(_ value: String, limit: Int) -> String {
        guard value.count > limit else { return value }
        return String(value.prefix(limit)) + "…"
    }
}

/// NIST NVD 的 Tomcat 关键字检索结果解析，作为 Tomcat 官方公告之外的独立漏洞数据源。
enum NVDTomcatParser {
    static func parse(data: Data, source: NewsSource) -> [Article] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let vulnerabilities = root["vulnerabilities"] as? [[String: Any]] else {
            return []
        }

        var articles: [Article] = []
        var seen = Set<String>()

        for entry in vulnerabilities {
            guard let cve = entry["cve"] as? [String: Any],
                  let cveID = cve["id"] as? String,
                  seen.insert(cveID).inserted else { continue }

            let descriptions = cve["descriptions"] as? [[String: Any]] ?? []
            let description = descriptions.first(where: { ($0["lang"] as? String) == "en" })?["value"] as? String
                ?? descriptions.first?["value"] as? String
                ?? ""
            guard description.lowercased().contains("tomcat") else { continue }

            var publishedAt: Date?
            if let raw = cve["published"] as? String {
                publishedAt = DateParsing.parse(raw)
            }
            let normalizedDescription = description
                .replacingOccurrences(of: "\r", with: "\n")
                .components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            let title = "\(cveID) · \(normalizedDescription.prefix(130))"
            let contentHTML = "<p>\(HTMLText.escape(normalizedDescription))</p>"
            articles.append(Article(
                id: StableID.articleID(sourceID: source.id, externalKey: cveID),
                sourceID: source.id,
                title: title,
                link: "https://nvd.nist.gov/vuln/detail/\(cveID)",
                summary: normalizedDescription,
                contentHTML: contentHTML,
                author: "NIST NVD",
                publishedAt: publishedAt,
                fetchedAt: Date(),
                imageURL: nil,
                tags: ["Tomcat", "CVE", "NVD"],
                paywall: .free,
                wordCount: TextMetrics.wordCount(normalizedDescription),
                language: "en"
            ))
        }

        return Array(articles.sorted {
            ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast)
        }.prefix(source.maxItems))
    }
}

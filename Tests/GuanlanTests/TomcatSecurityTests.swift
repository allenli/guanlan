import XCTest
@testable import Guanlan

final class TomcatSecurityTests: XCTestCase {
    func testOfficialParser() {
        let source = NewsSource(
            name: "Apache Tomcat 官方安全公告",
            homepage: "https://tomcat.apache.org/security.html",
            kind: .tomcatOfficial,
            categoryID: SeedData.CategoryID.security,
            language: "en",
            maxItems: 120
        )
        let html = """
        <h3 id="Fixed_in_Apache_Tomcat_11.0.30"><span class="pull-right">2026-11-16</span> Fixed in Apache Tomcat 11.0.30</h3>
        <div class="text">
        <p><strong>Critical: Cluster TLS-PSK configured to use TLS 1.3 does not validate peer</strong>
        <a href="https://cve.mitre.org/cgi-bin/cvename.cgi?name=CVE-2026-133325" rel="nofollow">CVE-2026-133325</a></p>
        <p>A key exchange without entity authentication vulnerability in Apache Tomcat allowed an unauthenticated node to join a cluster.</p>
        <p>Affects: 11.0.0-M1 to 11.0.29</p>
        <p><strong>Low: Incorrect security-role-ref</strong>
        <a href="https://cve.mitre.org/cgi-bin/cvename.cgi?name=CVE-2026-106012" rel="nofollow">CVE-2026-106012</a></p>
        <p>An incorrect Authorization vulnerability in Apache Tomcat.</p>
        </div>
        """
        let articles = TomcatOfficialParser.parse(
            html: html,
            pageURL: "https://tomcat.apache.org/security-11.html",
            source: source
        )
        XCTAssertEqual(articles.count, 2)
        XCTAssertTrue(articles.allSatisfy { $0.sourceID == source.id })
        XCTAssertTrue(articles.contains { $0.title.contains("CVE-2026-133325") })
        XCTAssertTrue(articles.contains { $0.link.contains("#Fixed_in_Apache_Tomcat_11.0.30") })
        XCTAssertTrue(articles.allSatisfy { $0.publishedAt != nil })
    }

    func testNVDTomcatParser() {
        let source = NewsSource(
            name: "Tomcat 漏洞 · NVD",
            homepage: "https://nvd.nist.gov/",
            kind: .nvdTomcat,
            categoryID: SeedData.CategoryID.security,
            language: "en",
            maxItems: 60
        )
        let json = """
        {"vulnerabilities": [
          {"cve": {"id": "CVE-2026-95517", "published": "2026-11-19T22:19:56.293",
            "descriptions": [{"lang": "en", "value": "Multiple vulnerabilities exist in Apache Tomcat EncryptInterceptor."}]}},
          {"cve": {"id": "CVE-2026-99999", "published": "2026-11-20T00:00:00.000",
            "descriptions": [{"lang": "en", "value": "Unrelated product vulnerability."}]}}
        ]}
        """
        let articles = NVDTomcatParser.parse(data: Data(json.utf8), source: source)
        XCTAssertEqual(articles.count, 1)
        XCTAssertTrue(articles.first?.title.contains("CVE-2026-95517") == true)
        XCTAssertEqual(articles.first?.link, "https://nvd.nist.gov/vuln/detail/CVE-2026-95517")
    }
}

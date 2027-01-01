# 变更日志

本文件记录观澜的公开版本变更。格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循语义化版本（SemVer）。

> 说明：观澜在 1.17.0 之前为内部迭代版本，未公开发布 Git 历史；1.17.0 是首个公开版本。

## [1.17.0] - 2027-01-01

首个公开开源版本，基于内部 1.16.2 整理。

### Added

- Apache License 2.0 许可、`NOTICE`、隐私说明、安全策略、贡献指南、行为准则、路线图与 GitHub Issue/PR 模板；
- macOS GitHub Actions CI：单元测试、App 构建、可复现打包与校验和验证；
- `scripts/package_app.sh` / `package_zip.py`：生成 UTF-8 文件名、无 AppleDouble 的发布 zip 与 SHA-256；
- GitHub 安全基线文档：分支/Tag 保护、Secret Scanning/Push Protection、Dependabot、CodeQL、Private Vulnerability Reporting 的配置清单；
- `scripts/verify_release.sh` / `verify_release.py`：统一校验版本、SHA-256、zip UTF-8 与禁止条目、必要文件、ad-hoc 签名与 Git 跟踪卫生；CI 与 README 复用；
- `.github/release.yml`：GitHub Release Notes 分类配置；
- 代理密码迁移至 macOS 钥匙串（Keychain），不再写入 `library.json`；旧资料库启动时自动迁移并清除明文；
- 资料库权限收紧：文件 0600、目录 0700；
- 设置页新增“清除站点数据与缓存”（WebKit 数据 + Cookie/URL 缓存）与“清除已保存的代理密码”入口；
- 隐私与安全说明：代理密码、WebKit Cookie/缓存、ATS/TLS 选项、无遥测与本地数据删除方式。

### Changed

- 测试夹具全部替换为合成/最小化数据，移除真实新闻正文、第三方站点配置与公开联系方式；
- 公开身份策略：保留作者 `Allen` 署名，移除公开个人邮箱；安全联系使用 GitHub Private Vulnerability Reporting（PVR），Git 提交使用账号 noreply；
- README 补充下载/安装、ad-hoc 签名与 Gatekeeper 说明、第三方内容/截图版权声明、隐私与安全链接；
- 项目版本号升级为 `1.17.0`；
- 安全设置：保留全局 ATS 以支持用户自定义源与 WebView；`allowInsecureTLS` 继续默认关闭并在设置中明确警示；
- 保留公开开发者工具 `--probe`，在文档中说明用途与输出内容边界；
- 保留公开的 CERNET 桂林节点/高校安全预警源及其 ATS 例外，并在 README/隐私文档中如实说明来源。

### Security

- 代理密码不再以明文持久化到 `library.json`；
- 资料库文件与目录权限收紧；
- 移除真实网页测试夹具中的第三方配置/联系方式与版权正文；
- 增加 Git 忽略规则（证书、密钥、`.env`、本地资料库、日志、构建产物）与 `.gitattributes`；
- 发布包去除 AppleDouble `._*` 元数据，修复中文文件名编码兼容性，并生成 SHA-256 校验和。

### Fixed

- 网页列表日期解析不再把标题中的未来日期误当发布时间；修复旧资料库中的未来日期并清理异常历史日期；
- 修复 `https:https://…` 图片地址与 InfoQ 模板摘要显示问题（内部 1.16.x 已包含）；
- 旧资料库代理密码迁移与本地权限修复。

### Removed

- 真实新闻 HTML/RSS 测试夹具（不再包含在公开仓库中）；
- README 中与 Apache-2.0 冲突的“仅用于个人学习”限制性许可措辞。

---

## 维护约定

- 每个公开版本更新本文件与 GitHub Release Notes；
- 安全修复在私密 Advisory 中完成后，再在“Security”小节以不泄露利用细节的方式记录；
- 破坏性变更在版本号与升级说明中明确标注。

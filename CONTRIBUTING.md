# 参与贡献

感谢你关注观澜！本项目是一个本地优先的 macOS 原生新闻阅读器，欢迎通过 Issue、PR 与文档改进参与。

## 行为准则

参与本项目即表示你同意遵守 [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)。请保持尊重、就事论事，不发布他人隐私、凭据或受版权保护的完整新闻内容。

## 开发流程（GitHub-first）

1. **先建 Issue**：描述问题、复现场景或功能需求；安全问题请按 [SECURITY.md](SECURITY.md) 私密报告，不要公开发布漏洞细节。
2. **创建短生命周期分支**：从 `main` 拉出 `feat/...`、`fix/...`、`docs/...` 或 `chore/...`。
3. **小步提交**：推荐 [Conventional Commits](https://www.conventionalcommits.org/)：
   - `feat:` 新功能
   - `fix:` 修复
   - `docs:` 文档
   - `refactor:` 重构
   - `test:` 测试
   - `chore:` 构建/工具
   - `security:` 安全修复（不要在提交信息中泄露未修复细节）
4. **PR 必须通过 CI**：macOS 构建、单元测试、打包与卫生检查；PR 模板中的检查项需逐项确认。
5. **维护者审核后 Squash Merge**；变更写入 `CHANGELOG.md` 并在合适的 Milestone 中跟踪。
6. **发布**：首个公开版本及后续版本按 [RELEASE_CHECKLIST 流程](docs/) 与维护者清单执行；发布由维护者手动批准。

## 本地开发

环境要求：macOS 14+、Swift 5.9+ 工具链；运行 XCTest 需要完整 Xcode。

```bash
# Debug 构建
swift build

# 单元测试（需要完整 Xcode）
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift test

# 生成 .app（ad-hoc 签名）
./scripts/build_app.sh release

# 生成发布 zip 与 SHA-256
./scripts/package_app.sh release

# 校验发布包/签名/仓库卫生
./scripts/verify_release.sh
```

- 本项目当前无第三方 SwiftPM 依赖；新增依赖需先在 Issue 中说明必要性、许可证与供应链影响。
- 测试应可离线运行；不得在单元测试中访问真实新闻站点或依赖网络。
- 测试夹具必须是合成/最小化数据，不含真实新闻正文、第三方配置、联系方式或凭据。
- UI/交互修改请附截图或录屏说明；不要在截图中暴露个人阅读历史、代理凭据或私人订阅源。
- 参与本文档即表示你同意你的贡献按 Apache-2.0 许可纳入本项目（无需额外 CLA）。

## 编码约定

- 保持 SwiftUI + 原生 macOS 风格；沿用项目的 DesignSystem 与可访问性/键盘快捷键习惯。
- 阅读模式输出必须经过 `HTMLText.sanitize` / 已有白名单渲染；不要引入任意脚本执行。
- 不得实现或协助绕过付费墙、登录、验证码、DRM 或访问控制；新增数据源只使用公开 RSS/网页/公开接口。
- 不引入遥测、分析、广告 SDK 或隐藏上报；所有网络请求应可在代码中审计。
- 代理密码等凭据不得写入 `library.json`、日志或测试夹具；使用 `ProxyCredentialStore`（Keychain）。
- 修改默认源、权限、隐私或网络行为时，同步更新 `PRIVACY.md`、`SECURITY.md`、README 与 `CHANGELOG.md`。
- 不要在代码、测试、文档、commit 或 Issue 中提交真实 API Key、Cookie、Token、证书或用户资料库。

## PR 检查清单

- [ ] 已关联 Issue 或说明背景；
- [ ] `swift test` 全部通过（请记录测试数量）；
- [ ] `./scripts/package_app.sh release` 可成功生成 zip 与校验和（涉及构建/打包时）；
- [ ] 未新增真实新闻内容/夹具、个人隐私、凭据或不可再分发素材；
- [ ] 隐私/安全/许可/第三方内容影响已评估并更新文档；
- [ ] 已更新 `CHANGELOG.md`（用户可见变更）；
- [ ] 未包含 `.build`、`dist`、`.DS_Store`、`library.json` 或签名凭据；
- [ ] 已遵守 [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)。

## 报告问题与安全漏洞

- 一般 Bug/功能建议：GitHub Issues（使用模板，勿贴私人数据/凭据）。
- 安全漏洞：请使用 GitHub Private Vulnerability Reporting，见 [SECURITY.md](SECURITY.md)。

## 许可

提交贡献即表示你同意该贡献按 [Apache License 2.0](LICENSE) 授权。第三方新闻内容、图片、商标仍归其原权利人所有，不在本项目许可范围内。

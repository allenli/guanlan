import SwiftUI

struct GuanlanCommands: Commands {
    @ObservedObject var model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("关于观澜") {
                model.sheet = .about
            }
        }

        CommandGroup(replacing: .newItem) {
            Button("添加订阅源…") {
                model.sheet = .addSource
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
        }

        CommandGroup(after: .toolbar) {
            Divider()
            Button("刷新所有新闻源") {
                model.refreshAll()
            }
            .keyboardShortcut("r", modifiers: .command)
            .disabled(model.isRefreshing)

            Button("检测新闻源可用性") {
                model.checkAllHealth()
            }
            .disabled(model.isCheckingHealth)

            Button("搜索文章") {
                model.focusSearch()
            }
            .keyboardShortcut("f", modifiers: .command)

            Button("全部标为已读") {
                model.markAllDisplayedRead()
            }
            .keyboardShortcut("a", modifiers: [.command, .shift])

            Divider()

            Button("新闻源管理…") {
                model.sheet = .manageSources
            }
            .keyboardShortcut("m", modifiers: [.command, .shift])

            Button(model.isSidebarVisible ? "隐藏侧栏" : "显示侧栏") {
                model.isSidebarVisible.toggle()
            }
            .keyboardShortcut("s", modifiers: [.command, .option])

            Button("分类管理…") {
                model.sheet = .manageCategories
            }

            Button("新闻源诊断…") {
                model.sheet = .diagnostics
            }
            .keyboardShortcut("d", modifiers: [.command, .option])
        }

        CommandMenu("阅读") {
            Button("上一篇") {
                model.selectPreviousArticle()
            }
            .keyboardShortcut("[", modifiers: .command)

            Button("下一篇") {
                model.selectNextArticle()
            }
            .keyboardShortcut("]", modifiers: .command)

            Divider()

            Button(favoriteTitle) {
                if let article = model.selectedArticle {
                    model.toggleFavorite(article)
                }
            }
            .keyboardShortcut("d", modifiers: .command)
            .disabled(model.selectedArticle == nil)

            Button(readTitle) {
                if let article = model.selectedArticle {
                    model.markRead(!article.isRead, article: article)
                }
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .disabled(model.selectedArticle == nil)

            Button("打开原文") {
                if let article = model.selectedArticle {
                    model.openOriginal(article)
                }
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])
            .disabled(model.selectedArticle == nil)

            Button("复制文章链接") {
                if let article = model.selectedArticle {
                    model.copyLink(article)
                }
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])
            .disabled(model.selectedArticle == nil)

            Divider()

            Button(model.readerMode == .reader ? "切换到原网页" : "切换到阅读模式") {
                model.readerMode = model.readerMode == .reader ? .original : .reader
            }
            .keyboardShortcut("p", modifiers: [.command, .shift])
            .disabled(model.selectedArticle == nil)

            Button("刷新当前正文") {
                if let article = model.selectedArticle {
                    Task { await model.loadBody(for: article, force: true) }
                }
            }
            .disabled(model.selectedArticle == nil)
        }
    }

    private var favoriteTitle: String {
        guard let article = model.selectedArticle else { return "收藏" }
        return article.isFavorite ? "取消收藏" : "收藏"
    }

    private var readTitle: String {
        guard let article = model.selectedArticle else { return "标为已读" }
        return article.isRead ? "标为未读" : "标为已读"
    }
}

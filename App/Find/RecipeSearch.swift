import CookFlowCore
import Foundation
import WebKit

/// Finds a real recipe for a dish on the web, for the AI to prepare.
protocol RecipeSearching: Sendable {
    /// The best recipe not in `skipping`, or nil. `onReading` gets the site being read.
    func recipe(for dish: String, skipping: Set<String>, onReading: @escaping @MainActor (String) -> Void) async -> SourceRecipe?
}

/// Searches the way a person would, on a page nobody sees, and reads the first results
/// that have a written recipe. Sites that turn the app away are left alone.
///
/// Chinese recipes come from mainland China: first from Douguo, whose own search works
/// there and whose pages may be read, then from a general search, simplified pages only.
struct WebRecipeSearch: RecipeSearching {
    /// Pages read for one search at most.
    private static let most = 6

    func recipe(for dish: String, skipping: Set<String>, onReading: @escaping @MainActor (String) -> Void) async -> SourceRecipe? {
        let app = AppLanguage.current
        var seen = skipping
        for source in Self.sources(for: dish, app: app) {
            let links = await source.links().filter { !seen.contains($0.absoluteString) }.prefix(Self.most)
            seen.formUnion(links.map(\.absoluteString))
            // Two at a time: quick, without opening every site when the first one is good.
            for pair in stride(from: links.startIndex, to: links.endIndex, by: 2).map({ links[$0..<min($0 + 2, links.endIndex)] }) {
                guard !Task.isCancelled else { return nil }
                await onReading(Self.siteName(pair[pair.startIndex]))
                let found = await withTaskGroup(of: (Int, SourceRecipe?).self) { group in
                    for (index, link) in pair.enumerated() {
                        group.addTask { (index, await Self.read(link, for: dish, app: app, skipping: skipping)) }
                    }
                    return await group.reduce(into: [Int: SourceRecipe]()) { $0[$1.0] = $1.1 }
                }
                if let best = found.keys.min() { return found[best] }
            }
        }
        return nil
    }

    /// A place to search, and how to get its links, best first.
    enum Source: Equatable {
        case douguo(String)
        case web(String)

        var url: URL? {
            switch self {
            case .douguo(let dish): URL(string: "https://m.douguo.com/caipu/")?.appending(path: dish)
            case .web(let words): URL(string: "https://duckduckgo.com/")?.appending(queryItems: [URLQueryItem(name: "q", value: words)])
            }
        }

        func links() async -> [URL] {
            guard let url else { return [] }
            switch self {
            case .douguo(let dish):
                guard let page = try? await RecipePageReader(timeout: 8).open(url) else { return [] }
                return WebRecipeSearch.douguoLinks(html: page.html, url: page.url, dish: dish)
            case .web: return await WebRecipeSearch.links(on: url)
            }
        }
    }

    /// Tried in turn, in the app's language, so the recipe comes back in it.
    static func sources(for dish: String, app: AppLanguage) -> [Source] {
        guard app.isChinese else { return [.web("\(dish) recipe"), .web("how to make \(dish)")] }
        let web = Source.web("\(dish) 做法")
        // Douguo knows dishes by their Chinese names only.
        return AppLanguage.typed(dish) == .chinese ? [.douguo(DishName.key(dish)), web] : [web]
    }

    /// Douguo's results for the dish, plainest name first: "胡萝卜炒肉（奶奶的味道版）" before
    /// "玉米豌豆胡萝卜炒肉".
    static func douguoLinks(html: String, url: URL, dish: String) -> [URL] {
        var found: [(url: URL, extra: Int)] = []
        for match in html.matches(of: /<a\s[^>]*href="(\/cookbook\/[0-9]+\.html)[^"]*"[^>]*>(.*?)<\/a>/.dotMatchesNewlines()) {
            guard let name = match.2.firstMatch(of: /alt="([^"]*)"/), let link = URL(string: String(match.1), relativeTo: url)?.absoluteURL,
                  !found.contains(where: { $0.url == link }) else { continue }
            // Campaign tags (#…#) and remarks in brackets aren't part of the dish's name.
            let plain = RecipePageReader.decode(String(name.1)).replacing(/#[^#]*#|（[^）]*）|\([^)]*\)|的做法$/, with: "")
            guard DishName.isTitle(plain, for: dish) else { continue }
            found.append((link, DishName.key(plain).count - DishName.key(dish).count))
        }
        return found.enumerated().sorted { ($0.element.extra, $0.offset) < ($1.element.extra, $1.offset) }.map(\.element.url)
    }

    /// The recipe on a result, or on the first page it lists for this dish: some results
    /// are a site's own list of recipes.
    private static func read(_ link: URL, for dish: String, app: AppLanguage, skipping: Set<String>) async -> SourceRecipe? {
        let reader = RecipePageReader(timeout: 8)
        guard let page = try? await reader.open(link) else { return nil }
        if let recipe = RecipePageReader.recipe(html: page.html, url: page.url) { return usable(recipe, for: dish, app: app, skipping: skipping) }
        var tried = 0
        for (link, title) in RecipePageReader.links(html: page.html, url: page.url) where title.count < 80 && DishName.isTitle(title, for: dish) && !skipping.contains(link.absoluteString) {
            guard tried < 2, !Task.isCancelled else { return nil }
            tried += 1
            if let recipe = (try? await reader.recipe(from: link)).flatMap({ usable($0, for: dish, app: app, skipping: skipping) }) { return recipe }
        }
        return nil
    }

    /// The recipe, if it is whole, in the app's language and for this dish.
    static func usable(_ found: SourceRecipe, for dish: String, app: AppLanguage, skipping: Set<String> = []) -> SourceRecipe? {
        guard !skipping.contains(found.url?.absoluteString ?? "") else { return nil }
        // "像这样" and "材料如图" are captions of photos that aren't shown.
        let steps = found.steps.filter { !($0.count <= 8 && $0.contains(/如图|如圖|像这样|像這樣|^完成|准备材料|准备食材/)) }
        // "【腌制部分】：" is a heading in the list, not something to buy.
        let ingredients = found.ingredients.filter { !$0.contains(/^\s*[【\[][^】\]]*[】\]]\s*[:：]?\s*$|[:：]\s*$/) }
        guard ingredients.count >= 3, steps.count >= 2 else { return nil }
        // Opening a ready-made packet isn't the recipe the cook asked for.
        guard !ingredients.contains(where: { $0.contains(/料理包|调料包|料包/) }) else { return nil }
        guard (AppLanguage.typed(steps.joined())?.isChinese ?? false) == app.isChinese else { return nil }
        // Pages from Taiwan and Hong Kong use other words and measures than the mainland.
        guard !app.isChinese || !AppLanguage.isTraditional(steps.joined()) else { return nil }
        // A name in the other language can't be compared; the search already matched it.
        let sameLanguage = AppLanguage.typed(dish).map { $0.isChinese == app.isChinese } ?? true
        guard !sameLanguage || DishName.isTitle(found.title, for: dish) else { return nil }
        var recipe = found
        // Pages dress up their titles; the cook's own name for the dish is the clear one.
        recipe.title = sameLanguage ? dish.prefix(1).uppercased() + dish.dropFirst() : found.title
        recipe.ingredients = ingredients
        recipe.steps = steps
        if let url = found.url, url.host()?.hasSuffix("douguo.com") ?? false { recipe.siteName = siteName(url) }
        return recipe
    }

    /// The links in the results, waiting up to eight seconds for them.
    @MainActor
    fileprivate static func links(on search: URL) async -> [URL] {
        let page = WebPage()
        page.load(URLRequest(url: search, timeoutInterval: 8))
        defer { page.stopLoading() }
        var before = 0
        for _ in 0..<32 {
            guard (try? await Task.sleep(for: .milliseconds(250))) != nil else { return [] }
            let found = try? await page.callJavaScript("return [...document.querySelectorAll('a[data-testid=\"result-title-a\"]')].map(a => a.href)")
            let links = (found as? [String] ?? []).compactMap(URL.init(string:)).filter { $0.scheme == "https" && !isLeftOut($0) }
            // The list grows while it loads; it is whole when it stops growing.
            if links.count >= 3, links.count == before { return links }
            before = links.count
        }
        return []
    }

    /// Videos, and Chinese pages from outside the mainland.
    private static func isLeftOut(_ url: URL) -> Bool {
        let host = url.host() ?? ""
        return host.hasSuffix(".tw") || host.hasSuffix(".hk")
            || ["youtube.com", "youtu.be", "bilibili.com", "tiktok.com", "instagram.com", "facebook.com", "duckduckgo.com"].contains { host.hasSuffix($0) }
    }

    private static func siteName(_ url: URL) -> String {
        let host = url.host() ?? ""
        if host.hasSuffix("douguo.com") { return "豆果美食" }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

/// No web: for tests and previews.
struct FixedRecipeSearch: RecipeSearching {
    var recipes: [String: SourceRecipe] = [:]

    func recipe(for dish: String, skipping: Set<String>, onReading: @escaping @MainActor (String) -> Void) async -> SourceRecipe? {
        guard let recipe = recipes[dish], !skipping.contains(recipe.url?.absoluteString ?? "") else { return nil }
        await onReading(recipe.siteName)
        return recipe
    }
}

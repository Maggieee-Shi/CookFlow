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
struct WebRecipeSearch: RecipeSearching {
    /// Pages read for one search at most.
    private static let most = 6

    func recipe(for dish: String, skipping: Set<String>, onReading: @escaping @MainActor (String) -> Void) async -> SourceRecipe? {
        let app = AppLanguage.current
        var seen = skipping
        for search in Self.searches(for: dish, app: app) {
            let links = await Self.links(on: search).filter { !seen.contains($0.absoluteString) }.prefix(Self.most)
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

    /// Searches to try in turn, in the app's language, so the recipe comes back in it.
    /// Chinese is searched in Traditional characters and with Taiwan's names, because the
    /// sites that let apps read them are there.
    static func searches(for dish: String, app: AppLanguage) -> [URL] {
        var words = ["\(dish) recipe", "how to make \(dish)"]
        if app.isChinese {
            let name = AppLanguage.chineseTraditional.inOwnCharacters(DishName.taiwanName(DishName.key(dish)))
            words = ["\(name) 食譜", "\(name) 做法"]
        }
        return words.compactMap { query in
            var parts = URLComponents(string: "https://duckduckgo.com/")
            parts?.queryItems = [URLQueryItem(name: "q", value: query)]
            return parts?.url
        }
    }

    /// The recipe with the app's characters, if it is whole, in the app's language and
    /// for this dish.
    static func usable(_ found: SourceRecipe, for dish: String, app: AppLanguage, skipping: Set<String> = []) -> SourceRecipe? {
        guard !skipping.contains(found.url?.absoluteString ?? "") else { return nil }
        // "像这样" and "材料如图" are captions of photos that aren't shown.
        let steps = found.steps.filter { !($0.count <= 8 && $0.contains(/如图|如圖|像这样|像這樣|^完成|准备材料|準備材料/)) }
        guard found.ingredients.count >= 3, steps.count >= 2 else { return nil }
        guard (AppLanguage.typed(steps.joined())?.isChinese ?? false) == app.isChinese else { return nil }
        // A name in the other language can't be compared; the search already matched it.
        let sameLanguage = AppLanguage.typed(dish).map { $0.isChinese == app.isChinese } ?? true
        guard !sameLanguage || DishName.isTitle(found.title, for: dish) else { return nil }
        var recipe = found
        // Pages dress up their titles; the cook's own name for the dish is the clear one.
        recipe.title = sameLanguage ? dish.prefix(1).uppercased() + dish.dropFirst() : app.inOwnCharacters(found.title)
        recipe.ingredients = found.ingredients.map(app.inOwnCharacters)
        recipe.steps = steps.map(app.inOwnCharacters)
        return recipe
    }

    /// The links in the results, waiting up to eight seconds for them.
    @MainActor
    private static func links(on search: URL) async -> [URL] {
        let page = WebPage()
        page.load(URLRequest(url: search, timeoutInterval: 8))
        defer { page.stopLoading() }
        var before = 0
        for _ in 0..<32 {
            guard (try? await Task.sleep(for: .milliseconds(250))) != nil else { return [] }
            let found = try? await page.callJavaScript("return [...document.querySelectorAll('a[data-testid=\"result-title-a\"]')].map(a => a.href)")
            let links = (found as? [String] ?? []).compactMap(URL.init(string:)).filter { $0.scheme == "https" && !isVideo($0) }
            // The list grows while it loads; it is whole when it stops growing.
            if links.count >= 3, links.count == before { return links }
            before = links.count
        }
        return []
    }

    private static func isVideo(_ url: URL) -> Bool {
        ["youtube.com", "youtu.be", "bilibili.com", "tiktok.com", "instagram.com", "facebook.com", "duckduckgo.com"].contains { url.host()?.hasSuffix($0) ?? false }
    }

    private static func siteName(_ url: URL) -> String {
        let host = url.host() ?? ""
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

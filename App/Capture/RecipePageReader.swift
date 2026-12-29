import CookFlowCore
import Foundation

/// Gets the recipe behind a pasted link.
protocol RecipePageReading: Sendable {
    func recipe(from url: URL) async throws -> SourceRecipe
}

enum RecipePageError: LocalizedError, Equatable {
    /// The site didn't answer, or turned the app away.
    case notOpened
    /// The page is there, but there's no recipe written on it (often a video).
    case noRecipe

    var errorDescription: String? {
        switch self {
        case .notOpened: String(localized: "Couldn't open that link. Copy the recipe text and paste it instead.")
        case .noRecipe: String(localized: "There's no written recipe on this page. If it's in a video's caption, copy the caption and paste it.")
        }
    }
}

/// Reads the recipe on a web page in its author's words: the schema.org Recipe data most
/// recipe sites embed, or else the lines under "Ingredients" and "Method".
struct RecipePageReader: RecipePageReading {
    var timeout: TimeInterval = 15

    func recipe(from url: URL) async throws -> SourceRecipe {
        let page = try await open(url)
        guard let recipe = Self.recipe(html: page.html, url: page.url) else { throw RecipePageError.noRecipe }
        return recipe
    }

    func open(_ url: URL) async throws -> (html: String, url: URL) {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { throw RecipePageError.notOpened }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 27_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? false,
              let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else { throw RecipePageError.notOpened }
        return (html, response.url ?? url)
    }

    /// Links on a page to others of the same site, with their words: a site's own list of
    /// recipes for a dish.
    static func links(html: String, url: URL) -> [(url: URL, title: String)] {
        html.matches(of: /<a\s([^>]*)>(.*?)<\/a>/.dotMatchesNewlines().ignoresCase()).compactMap { match in
            guard let path = match.output.1.firstMatch(of: /href\s*=\s*["']([^"'#]+)/.ignoresCase()),
                  let link = URL(string: decode(String(path.output.1)), relativeTo: url)?.absoluteURL, link.host() == url.host(), link != url else { return nil }
            let label = match.output.1.firstMatch(of: /aria-label\s*=\s*"([^"]*)"/.ignoresCase()).map { decode(String($0.output.1)) }
            let words = visibleText(String(match.output.2)).split(whereSeparator: \.isNewline).joined(separator: " ")
            return (link, words.isEmpty ? label ?? "" : words)
        }
    }

    /// Nil unless the page has both ingredients and steps.
    static func recipe(html: String, url: URL) -> SourceRecipe? {
        var recipe = structured(html) ?? headed(visibleText(html), title: title(html))
        recipe?.url = url
        recipe?.siteName = siteName(html, url: url)
        guard let recipe, recipe.isComplete else { return nil }
        return recipe
    }

    /// The first `http(s)` link in a short text, so "Mapo tofu https://…" from another
    /// app's share button works too. Nil for longer texts that only mention a link.
    static func link(in text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count < 600, text.split(whereSeparator: \.isNewline).count <= 4,
              let match = text.firstMatch(of: /https?:\/\/[^\s"'<>，。）)]+/.ignoresCase()),
              let url = URL(string: String(match.output)), url.host() != nil else { return nil }
        return url
    }

    // MARK: schema.org

    private static func structured(_ html: String) -> SourceRecipe? {
        let pattern = /<script[^>]*application\/ld\+json[^>]*>(.*?)<\/script>/.dotMatchesNewlines().ignoresCase()
        for match in html.matches(of: pattern) {
            // Some sites put bare line breaks inside strings, which JSON doesn't allow.
            let text = String(match.output.1.map { $0.isNewline || $0 == "\t" ? " " : $0 })
            guard let data = text.data(using: .utf8), let json = try? JSONSerialization.jsonObject(with: data),
                  let recipe = findRecipe(in: json).map(source), recipe.isComplete else { continue }
            return recipe
        }
        return nil
    }

    private static func findRecipe(in json: Any) -> [String: Any]? {
        if let dict = json as? [String: Any] {
            let types = (dict["@type"] as? [String]) ?? [dict["@type"] as? String ?? ""]
            if types.contains(where: { $0 == "Recipe" || $0.hasSuffix("/Recipe") }) { return dict }
            for key in ["@graph", "mainEntity", "mainEntityOfPage", "itemListElement"] {
                if let inner = dict[key], let found = findRecipe(in: inner) { return found }
            }
        }
        if let array = json as? [Any] {
            for item in array { if let found = findRecipe(in: item) { return found } }
        }
        return nil
    }

    private static func source(_ recipe: [String: Any]) -> SourceRecipe {
        let yields = (recipe["recipeYield"] as? [Any]) ?? [recipe["recipeYield"] ?? ""]
        let servings = yields.lazy.compactMap { String(describing: $0).firstMatch(of: /\d+/).flatMap { Int($0.output) } }.first { (1...24).contains($0) }
        return SourceRecipe(
            title: clean(recipe["name"] as? String ?? ""), servings: servings,
            ingredients: (recipe["recipeIngredient"] as? [String] ?? recipe["ingredients"] as? [String] ?? []).map(clean).filter { !$0.isEmpty },
            steps: instructions(recipe["recipeInstructions"]).map(clean).filter { !$0.isEmpty }
        )
    }

    private static func instructions(_ value: Any?) -> [String] {
        if let text = value as? String {
            // One long text: a step per line, or per paragraph of HTML.
            let lines = visibleText(text).split(whereSeparator: \.isNewline).map(String.init)
            return lines.count == 1 ? numbered(lines[0]) : lines
        }
        if let dict = value as? [String: Any] {
            if let section = dict["itemListElement"] { return instructions(section) }
            return [dict["text"] as? String ?? dict["name"] as? String ?? ""]
        }
        return (value as? [Any] ?? []).flatMap { item in (item as? String).map { [$0] } ?? instructions(item) }
    }

    /// "1、切肉。2、下锅。" on one line: a step per number, as long as they count up.
    static func numbered(_ line: String) -> [String] {
        guard line.hasPrefix("1、") || line.hasPrefix("1.") else { return [line] }
        let mark = line.hasPrefix("1、") ? "、" : "."
        var steps: [String] = [], rest = line.dropFirst(2)
        while let next = rest.range(of: "\(steps.count + 2)\(mark)") {
            steps.append(String(rest[..<next.lowerBound]))
            rest = rest[next.upperBound...]
        }
        return steps + [String(rest)]
    }

    private static func clean(_ text: String) -> String {
        visibleText(visibleText(text)).split(whereSeparator: \.isNewline).joined(separator: " ")
    }

    // MARK: Pages without data

    /// The lines after an "Ingredients" heading, and after a "Method" heading.
    private static func headed(_ text: String, title: String) -> SourceRecipe? {
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        guard let start = lines.lastIndex(where: { PlainTextRecipeParser.heading($0) == .ingredients }),
              let method = lines[start...].firstIndex(where: { PlainTextRecipeParser.heading($0) == .steps }), method - start <= 40 else { return nil }
        // Steps are sentences; the first run of short lines after them is the rest of the page.
        var steps: [String] = [], short = 0
        for line in lines[(method + 1)...].prefix(60) {
            let isSentence = line.count >= (DishName.isCompact(line) ? 8 : 25)
            short = isSentence ? 0 : short + 1
            if isSentence { steps.append(PlainTextRecipeParser.withoutStepNumber(line)) }
            if short >= 3, !steps.isEmpty { break }
        }
        return SourceRecipe(title: title, ingredients: lines[(start + 1)..<method].filter { $0.count < 120 }, steps: Array(steps.prefix(25)))
    }

    private static func title(_ html: String) -> String {
        let raw = meta("og:title", in: html) ?? html.firstMatch(of: /<title[^>]*>(.*?)<\/title>/.dotMatchesNewlines().ignoresCase()).map { String($0.output.1) } ?? ""
        return clean(raw).components(separatedBy: " | ")[0].components(separatedBy: " - ")[0]
    }

    private static func siteName(_ html: String, url: URL) -> String {
        let name = clean(meta("og:site_name", in: html) ?? "")
        if !name.isEmpty, name.count <= 40 { return name }
        let host = url.host() ?? ""
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    private static func meta(_ property: String, in html: String) -> String? {
        for match in html.prefix(200_000).matches(of: /<meta\s[^>]*>/.ignoresCase()) {
            let tag = match.output
            guard tag.contains("\"\(property)\"") || tag.contains("'\(property)'") else { continue }
            if let content = tag.firstMatch(of: /content\s*=\s*"([^"]*)"/.ignoresCase()) ?? tag.firstMatch(of: /content\s*=\s*'([^']*)'/.ignoresCase()) {
                return String(content.output.1)
            }
        }
        return nil
    }

    /// Strips scripts, styles and tags, and decodes common entities.
    static func visibleText(_ html: String) -> String {
        var text = html
        text = text.replacing(/<(script|style|noscript)[^>]*>.*?<\/\1>/.dotMatchesNewlines().ignoresCase(), with: " ")
        text = text.replacing(/<(br|\/p|\/li|\/h\d|\/div)[^>]*>/.ignoresCase(), with: "\n")
        text = text.replacing(/<[^>]+>/, with: " ")
        text = decode(text)
        return text.split(whereSeparator: \.isNewline)
            .map { $0.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ") }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    static func decode(_ text: String) -> String {
        let named = [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&nbsp;", " "), ("&frac12;", "½"), ("&frac14;", "¼"), ("&frac34;", "¾"),
                     ("&deg;", "°"), ("&ndash;", "–"), ("&mdash;", "—"), ("&rsquo;", "’"), ("&lsquo;", "‘"), ("&rdquo;", "”"), ("&ldquo;", "“"), ("&amp;", "&")]
            .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
        return named.replacing(/&#(x?)([0-9a-fA-F]{1,6});/) { match in
            UInt32(match.output.2, radix: match.output.1.isEmpty ? 10 : 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? ""
        }
    }
}

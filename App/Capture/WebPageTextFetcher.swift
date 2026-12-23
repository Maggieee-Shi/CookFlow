import Foundation

/// Gets the recipe text behind a pasted link.
protocol LinkTextFetching: Sendable {
    func text(from url: URL) async throws -> String
}

struct LinkFetchError: LocalizedError, Equatable {
    var errorDescription: String? { String(localized: "Couldn't open that link. Copy the recipe text and paste it instead.") }
}

/// Downloads the page and pulls out the recipe: the schema.org Recipe data most recipe
/// sites embed, or else the page's visible text.
struct WebPageTextFetcher: LinkTextFetching {
    static let maxCharacters = 8_000

    func text(from url: URL) async throws -> String {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { throw LinkFetchError() }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 27_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? false,
              let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else { throw LinkFetchError() }
        let text = Self.extract(html: html)
        guard !text.isEmpty else { throw LinkFetchError() }
        return String(text.prefix(Self.maxCharacters))
    }

    /// The recipe as plain text: structured data first, visible text otherwise.
    static func extract(html: String) -> String {
        recipeFromStructuredData(html) ?? visibleText(html)
    }

    /// Finds a schema.org `Recipe` in `<script type="application/ld+json">` blocks.
    static func recipeFromStructuredData(_ html: String) -> String? {
        let pattern = /<script[^>]*application\/ld\+json[^>]*>(.*?)<\/script>/.dotMatchesNewlines().ignoresCase()
        for match in html.matches(of: pattern) {
            guard let data = String(match.output.1).data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) else { continue }
            if let recipe = findRecipe(in: json) { return format(recipe) }
        }
        return nil
    }

    private static func findRecipe(in json: Any) -> [String: Any]? {
        if let dict = json as? [String: Any] {
            let type = dict["@type"]
            if (type as? String) == "Recipe" || (type as? [String])?.contains("Recipe") == true { return dict }
            if let graph = dict["@graph"] { return findRecipe(in: graph) }
        }
        if let array = json as? [Any] {
            for item in array { if let found = findRecipe(in: item) { return found } }
        }
        return nil
    }

    private static func format(_ recipe: [String: Any]) -> String {
        var lines: [String] = []
        if let name = recipe["name"] as? String { lines.append(name) }
        if let yield = recipe["recipeYield"] { lines.append("Serves \(String(describing: (yield as? [Any])?.first ?? yield))") }
        let ingredients = recipe["recipeIngredient"] as? [String] ?? []
        if !ingredients.isEmpty { lines.append("Ingredients"); lines += ingredients.map(decode) }
        let steps = instructionTexts(recipe["recipeInstructions"])
        if !steps.isEmpty {
            lines.append("Method")
            lines += steps.enumerated().map { "\($0.offset + 1). \(decode($0.element))" }
        }
        return lines.joined(separator: "\n")
    }

    private static func instructionTexts(_ value: Any?) -> [String] {
        if let text = value as? String { return text.split(whereSeparator: \.isNewline).map(String.init) }
        guard let items = value as? [Any] else { return [] }
        return items.flatMap { item -> [String] in
            if let text = item as? String { return [text] }
            if let dict = item as? [String: Any] {
                if let text = dict["text"] as? String { return [text] }
                if let section = dict["itemListElement"] { return instructionTexts(section) }
            }
            return []
        }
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
        [("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&nbsp;", " "), ("&frac12;", "½"), ("&frac14;", "¼"), ("&frac34;", "¾")]
            .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }
}

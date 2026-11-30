import CookFlowCore

/// Guesses the aisle for an ingredient the recipe didn't place, from words in its name.
public enum AisleGuesser {
    /// Checked in order; the first list with a matching word or phrase wins. Sauces,
    /// stocks and pastes come before meat and dairy so "chicken stock" and
    /// "fish sauce" land in pantry.
    private static let rules: [(AisleSection, [String])] = [
        (.frozen, ["frozen", "ice cream"]),
        (.produce, ["bell pepper", "chili pepper", "chilli pepper", "green pepper", "sweet pepper"]),
        (.pantry, ["sauce", "paste", "stock", "broth", "powder", "oil", "vinegar", "noodle", "flour", "starch", "wine",
                   "ground", "dried", "canned", "coconut milk", "peanut butter", "black pepper", "white pepper",
                   "peppercorn", "bouillon", "pepper"]),
        (.meat, ["pork", "beef", "chicken", "lamb", "duck", "bacon", "ham", "sausage", "turkey", "mince", "steak",
                 "fish", "salmon", "shrimp", "prawn", "cod", "tuna", "squid", "crab", "mussel", "clam", "belly", "rib", "thigh", "breast", "wing"]),
        (.dairy, ["milk", "butter", "cream", "cheese", "yogurt", "yoghurt", "egg"]),
        (.produce, ["tofu", "onion", "scallion", "garlic", "ginger", "tomato", "potato", "carrot", "bell pepper", "chili", "chilli",
                    "lettuce", "cabbage", "bok choy", "spinach", "broccoli", "cucumber", "mushroom", "eggplant", "aubergine",
                    "zucchini", "courgette", "celery", "lemon", "lime", "apple", "banana", "cilantro", "coriander", "basil",
                    "mint", "parsley", "chive", "leek", "shallot", "bean sprout", "avocado", "corn", "pea", "bean", "herb"]),
        (.pantry, ["soy", "sugar", "salt", "rice", "pasta", "doubanjiang", "honey", "spice", "cumin", "cinnamon",
                   "star anise", "sesame", "msg", "curry", "ketchup", "mayo", "mustard", "oat", "nut", "peanut", "cashew", "almond"]),
    ]

    public static func aisle(for name: String) -> AisleSection {
        let padded = " \(UnitNormalizer.nameKey(name)) "
        for (aisle, words) in rules where words.contains(where: { padded.contains(" \($0) ") }) {
            return aisle
        }
        return .other
    }
}

import CookFlowCore
import FoundationModels

/// How a dish is mainly cooked. The small on-device model sorts dishes into these well,
/// but forgets steps and their order, so each one has an outline to follow.
@Generable(description: "How a dish is mainly cooked")
enum Technique: String, CaseIterable {
    case searedOrGrilledMeat, friedRice, stirFry, braiseOrStew, soup, noodles, pasta, roast
    case deepFried, curry, steamed, plainRice, salad, baking, eggs, panFriedFish, other
}

@Generable(description: "The main ingredient of a dish")
enum MainIngredient: String, CaseIterable {
    case beefOrLamb, pork, poultry, fish, shellfish, eggs, tofuOrBeans, vegetables, starch, other

    var isMeat: Bool { [.beefOrLamb, .pork, .poultry].contains(self) }
    var isAnimal: Bool { isMeat || self == .fish || self == .shellfish }
}

@Generable(description: "What a dish is")
struct DishKind {
    @Guide(description: "How it's mainly cooked. friedRice is cooked rice fried in a pan: fried rice, 炒饭, チャーハン, nasi goreng. searedOrGrilledMeat is steak, chops, Thai crying tiger or barbecue.")
    var technique: Technique

    @Guide(description: "Its main ingredient; starch for rice, noodles, pasta or bread")
    var main: MainIngredient
}

/// One step an experienced cook would not skip. The model rewrites the words for the dish
/// and in the cook's language; the order and timing are kept as they are here.
struct Stage: Sendable {
    var brief: String
    var done: String
    var why = ""
    var minutes: Int
    var hands: Int
    var gear: EquipmentKind?
    /// Done hours before, and the shorter way for the day itself.
    var quick = ""
    var quickMinutes = 45
    /// Can happen at the same time as the step before it.
    var alongside = false
    var canWait = 0

    var isAhead: Bool { !quick.isEmpty }
}

extension Technique {
    func outline(main: MainIngredient) -> [Stage] {
        let sauce = Stage(brief: "Mix [sauce] in a small bowl.", done: "the sugar and starch have dissolved", minutes: 3, hands: 3, alongside: true)
        switch self {
        case .searedOrGrilledMeat:
            return [
                Stage(brief: "Pat the meat dry with paper towels, rub salt all over it, and leave it uncovered on a rack in the fridge overnight.", done: "the surface feels dry and tacky", why: "a wet surface steams and cannot brown", minutes: 600, hands: 5,
                      quick: "Pat the meat dry, salt it, and leave it out for 45 minutes. Dry it again before cooking."),
                Stage(brief: "Mix [marinade], coat the meat and leave it 30 minutes.", done: "the meat is evenly coated", why: "longer makes the surface wet and soft", minutes: 30, hands: 5),
                Stage(brief: "For the dipping sauce, mix [dip].", done: "it tastes sharp, salty and a little sweet", minutes: 8, hands: 8, alongside: true),
                Stage(brief: "Wipe everything off the meat and pat it dry again with paper towels.", done: "a paper towel comes away dry", why: "wet marinade steams and its sugar burns", minutes: 2, hands: 2),
                Stage(brief: "Heat a heavy pan or grill on high for 4 minutes.", done: "a drop of water skitters and is gone at once", why: "a pan that isn't hot enough boils the meat", minutes: 4, hands: 1, gear: .burner, alongside: true),
                Stage(brief: "Add oil and lay the meat in. Sear without moving it, 3 minutes a side for a 2.5 cm steak.", done: main == .poultry || main == .pork ? "it is deep brown and cooked through: 74 C for poultry, 63 C for pork" : "it has a deep brown crust and reads 52 C for medium-rare", why: "moving it too soon tears the crust", minutes: 7, hands: 7, gear: .burner),
                Stage(brief: "Rest the meat on a board for 5 minutes, then slice it thinly against the grain.", done: "the juices stay in the slices", why: "cut hot, the juices run out", minutes: 7, hands: 2, canWait: 5),
            ]
        case .friedRice:
            return [
                Stage(brief: "Cook the rice, spread it on a tray and chill it uncovered in the fridge for 4 hours or overnight.", done: "the grains are cold, dry and separate", why: "warm wet rice turns to mush", minutes: 240, hands: 5,
                      quick: "Cook the rice with a little less water, spread it thin on a tray and freeze it for 20 minutes.", quickMinutes: 50),
                Stage(brief: "Break up the cold rice by hand. Dice [vegetable+aromatic] small and even, and beat the eggs.", done: "there are no clumps left", why: "once the wok is hot there is no time to cut", minutes: 10, hands: 10),
            ] + (main.isAnimal || main == .other ? [
                Stage(brief: "Mix the diced meat or seafood with 1 tsp soy sauce and 1 tsp cornstarch and leave it 10 minutes.", done: "no liquid is left in the bowl", why: "it keeps the pieces juicy", minutes: 10, hands: 2, alongside: true),
            ] : []) + [
                Stage(brief: "Heat the wok on high, add oil, scramble the eggs softly and take them out.", done: "the eggs are just set and still shiny", why: "they finish cooking in the rice", minutes: 2, hands: 2, gear: .wok),
            ] + (main.isAnimal || main == .other ? [
                Stage(brief: "Add oil and fry the meat or seafood in one layer until cooked through, then take it out.", done: "it is browned with no pink left", why: "left in, it turns dry", minutes: 4, hands: 4, gear: .wok),
            ] : []) + [
                Stage(brief: "Add oil, fry [aromatic] for 15 seconds, then add the rice. Press out clumps and toss on high for 3 minutes.", done: "the grains jump in the wok", why: "high heat dries the rice instead of steaming it", minutes: 4, hands: 4, gear: .wok),
                Stage(brief: "Pour the soy sauce round the edge of the wok, season, return the eggs and the rest, toss for 1 minute and finish with scallions.", done: "every grain is evenly coloured", minutes: 2, hands: 2, gear: .wok, canWait: 5),
            ]
        case .stirFry:
            return [
                Stage(brief: main.isAnimal ? "Slice the meat or seafood thinly, against the grain if it is meat. Mix with soy sauce, cornstarch and a little oil and leave it 15 minutes." : "Wash the vegetables and dry them very well. Cut them to the same size, with thick stems apart from leaves.", done: main.isAnimal ? "no liquid is left in the bowl" : "no water drips from them", why: main.isAnimal ? "the starch keeps it tender" : "water cools the wok and they stew", minutes: main.isAnimal ? 20 : 8, hands: 8),
            ] + (main.isAnimal ? [
                Stage(brief: "Wash and dry the vegetables, cut them to the same size, and chop [aromatic].", done: "no water drips from them", why: "water cools the wok and they stew", minutes: 8, hands: 8, alongside: true),
            ] : []) + [sauce,
                Stage(brief: "Heat the wok on high until it just smokes, then add the oil.", done: "a wisp of smoke rises", why: "a hot wok stops food sticking", minutes: 2, hands: 1, gear: .wok),
            ] + (main.isAnimal ? [
                Stage(brief: "Spread the meat or seafood in one layer, leave it 30 seconds, then stir until cooked, and take it out.", done: "it is browned with no pink left", why: "a crowded wok boils the meat", minutes: 3, hands: 3, gear: .wok),
            ] : []) + [
                Stage(brief: "Fry [aromatic] for 15 seconds. Add thick vegetables first and leaves a minute later, tossing on high.", done: "they are bright and still crisp", why: "garlic burns in seconds", minutes: 3, hands: 3, gear: .wok),
                Stage(brief: "Return everything to the wok, pour in the sauce and toss for 30 seconds.", done: "the sauce is glossy and clings", minutes: 1, hands: 1, gear: .wok, canWait: 2),
            ]
        case .braiseOrStew:
            let long = main == .beefOrLamb ? 150 : main == .pork ? 75 : main.isAnimal ? 35 : 25
            let first = main == .pork
                ? Stage(brief: "Cut the pork into 3 cm cubes. Cover with cold water, bring to a boil for 3 minutes, drain, rinse and dry.", done: "the outside is pale and the rinsing water is clear", why: "the sauce stays clear and clean-tasting", minutes: 15, hands: 7, gear: .burner)
                : Stage(brief: "Cut the main ingredient into large even pieces, pat them dry and season with salt.", done: "the surface is dry", why: "wet pieces steam instead of browning", minutes: 10, hands: 10)
            return [first,
                Stage(brief: "Heat oil in a heavy pot and brown the pieces in batches.", done: "they are golden on two sides", why: "browning gives the sauce its depth", minutes: 10, hands: 10, gear: .burner),
                Stage(brief: "Add [aromatic+spice] and fry 1 minute, then add [sauce+marinade], scraping the pot.", done: "it smells fragrant, not of raw wine", minutes: 3, hands: 3, gear: .burner),
                Stage(brief: "Add hot water or stock just to cover. Cover the pot and simmer gently for \(long) minutes.", done: "a chopstick goes in with no push", why: "gentle heat keeps it tender", minutes: long, hands: 2, gear: .burner),
                Stage(brief: "Uncover, raise the heat and stir until the sauce thickens. Taste and add salt.", done: "the sauce is glossy and coats a spoon", minutes: 8, hands: 6, gear: .burner, canWait: 30),
            ]
        case .soup:
            let long = main == .beefOrLamb || main == .pork ? 90 : main == .poultry ? 45 : 20
            return [
                Stage(brief: "Cut [vegetable], with slow-cooking ones larger.", done: "the pieces are even", minutes: 10, hands: 10),
            ] + (main.isMeat ? [
                Stage(brief: "Cover the meat or bones with cold water, bring to a boil for 3 minutes, drain and rinse.", done: "the rinsing water is clear", why: "it keeps the soup clear", minutes: 12, hands: 4, gear: .burner, alongside: true),
            ] : []) + [
                Stage(brief: "Heat a little oil in the pot and soften [aromatic] on medium.", done: "they are soft and smell sweet", minutes: 5, hands: 4, gear: .burner),
                Stage(brief: "Add the main ingredient, the slow vegetables and cold water or stock. Simmer gently for \(long) minutes and skim.", done: "small bubbles rise and everything is tender", why: "boiling hard makes it cloudy", minutes: long, hands: 4, gear: .burner),
                Stage(brief: "Add the quick-cooking ingredients for the last 3 minutes, then salt to taste and finish with herbs.", done: "it tastes full, not flat", why: "salted early, it gets too salty as it reduces", minutes: 4, hands: 4, gear: .burner, canWait: 20),
            ]
        case .noodles:
            return [
                Stage(brief: "Cut [vegetable+aromatic].", done: "everything is ready by the stove", minutes: 10, hands: 10), sauce,
                Stage(brief: "Cook the main topping in a hot wok or pan until done, then take it out.", done: "it is browned and cooked through", minutes: 5, hands: 5, gear: .wok),
                Stage(brief: "Boil the noodles 1 minute less than the packet says and drain them well.", done: "they are springy with a firm middle", why: "they finish cooking in the sauce or broth", minutes: 6, hands: 2, gear: .burner, alongside: true),
                Stage(brief: "Fry [aromatic] 15 seconds on high, add noodles, topping and sauce, and toss under 2 minutes. For noodle soup, pour the hot broth over instead.", done: "the noodles are glossy with no sauce left in the pan", minutes: 3, hands: 3, gear: .wok, canWait: 2),
            ]
        case .pasta:
            return [
                Stage(brief: "Bring a large pot of water to a boil and add 10 g salt a litre.", done: "it boils hard and tastes like light broth", why: "it is the only chance to season the pasta itself", minutes: 10, hands: 1, gear: .burner),
                Stage(brief: "Make the sauce from [aromatic+sauce+vegetable+dairy+spice] over medium heat. For egg and cheese sauces, only mix them in a bowl.", done: "it smells fragrant and nothing has burned", minutes: 12, hands: 10, gear: .burner, alongside: true),
                Stage(brief: "Boil the pasta 2 minutes less than the packet says. Keep a cup of its water, then drain.", done: "it has a thin white core when bitten", why: "it finishes cooking in the sauce", minutes: 9, hands: 2, gear: .burner),
                Stage(brief: "Toss the pasta with the sauce and a splash of its water. For egg and cheese sauces, do this off the heat.", done: "the sauce is glossy and clings", why: "starch in the water binds the sauce; eggs scramble on heat", minutes: 2, hands: 2, gear: .burner, canWait: 2),
            ]
        case .roast:
            let long = main == .poultry ? 70 : main.isMeat ? 90 : main == .fish ? 15 : 35
            return (main.isMeat ? [
                Stage(brief: "Pat the meat dry, salt it all over and leave it uncovered in the fridge overnight.", done: "the skin or surface feels dry", why: "dry skin crisps, wet skin steams", minutes: 600, hands: 8,
                      quick: "Pat the meat very dry, salt it, and leave it out for 45 minutes."),
            ] : []) + [
                Stage(brief: "Heat the oven fully to 200 C.", done: "the oven says it is ready", why: "a cool oven dries food before it browns", minutes: 15, hands: 1, gear: .oven),
                Stage(brief: "Cut the vegetables to one size. Coat everything with [oil+spice+aromatic+marinade] and spread it with space between.", done: "nothing overlaps", why: "a crowded pan steams", minutes: 10, hands: 10, alongside: true),
                Stage(brief: "Roast for \(long) minutes, turning the pan once.", done: main == .poultry ? "the thickest part reads 74 C and the juices are clear" : "it is deep golden at the edges", minutes: long, hands: 2, gear: .oven),
                Stage(brief: "Rest it 10 minutes before cutting.", done: "the juices stay in when you cut", minutes: 12, hands: 2, canWait: 15),
            ]
        case .deepFried:
            return [
                Stage(brief: "Cut the main ingredient evenly, pat it very dry and season it.", done: "the surface is dry", why: "water makes the oil spit and the coating slip", minutes: 10, hands: 10),
                Stage(brief: "Coat the pieces: flour, then beaten egg, then crumbs, or the batter of this dish. Leave them 5 minutes.", done: "no bare spots show", why: "resting helps the coating hold", minutes: 12, hands: 8),
                Stage(brief: "Heat 4 cm of oil in a deep pot to 170 C.", done: "a crumb sizzles and rises at once", minutes: 8, hands: 2, gear: .burner, alongside: true),
                Stage(brief: "Fry in small batches, turning once, until golden.", done: main.isMeat ? "it is golden and 74 C in the middle" : "it is golden and floats", why: "too many at once cools the oil and makes them greasy", minutes: 10, hands: 10, gear: .burner),
                Stage(brief: "Drain on a rack, salt at once, and serve with its sauce.", done: "it still crackles when tapped", minutes: 2, hands: 2, canWait: 5),
            ]
        case .curry:
            return [
                Stage(brief: "Cut the main ingredient and vegetables, and chop [aromatic].", done: "the pieces are even", minutes: 12, hands: 12),
                Stage(brief: "Fry the onions slowly in oil until deep golden. For Thai curry, boil thick coconut cream until its oil separates instead.", done: "they are the colour of caramel, or oil shines on the cream", why: "this is where the flavour comes from", minutes: 12, hands: 8, gear: .burner),
                Stage(brief: "Add [aromatic+spice] and fry 2 minutes, stirring.", done: "it smells fragrant and the oil turns red", why: "spices only open up in hot fat", minutes: 2, hands: 2, gear: .burner),
                Stage(brief: "Add the main ingredient and stir until coated, then the liquid. Simmer gently for \(main == .beefOrLamb ? 90 : 25) minutes.", done: "it is tender and cooked through", minutes: main == .beefOrLamb ? 92 : 28, hands: 5, gear: .burner),
                Stage(brief: "Taste and balance it with salt, something sour and a little sugar, then finish with herbs.", done: "no one taste stands out", minutes: 2, hands: 2, gear: .burner, canWait: 30),
            ]
        case .steamed:
            return [
                Stage(brief: "Pat the main ingredient dry and season it. For fish, rub it with salt and put ginger under and over it.", done: "it is evenly seasoned", why: "it takes away strong smells", minutes: 8, hands: 8), sauce,
                Stage(brief: "Bring the water under the steamer to a full boil before anything goes in.", done: "steam pours out hard", why: "a slow start makes it soggy", minutes: 8, hands: 1, gear: .steamer),
                Stage(brief: "Steam on high with the lid shut, 9 minutes for a 600 g fish, less for thinner pieces.", done: "it is just firm and cooked through", why: "every peek lets the heat out", minutes: 10, hands: 1, gear: .steamer),
                Stage(brief: "Pour off the cloudy liquid, add fresh scallion and ginger, pour over very hot oil and then the sauce.", done: "the scallion sizzles", minutes: 2, hands: 2, canWait: 3),
            ]
        case .plainRice:
            return [
                Stage(brief: "Rinse the rice in cold water three or four times and drain it.", done: "the water runs nearly clear", why: "loose starch makes it gluey", minutes: 3, hands: 3),
                Stage(brief: "Add 1.2 times as much water as rice and soak 15 minutes.", done: "the grains have turned white", why: "soaked rice cooks evenly", minutes: 15, hands: 1),
                Stage(brief: "Cook the rice, covered, without opening the lid.", done: "the water is gone", minutes: 25, hands: 0, gear: .riceCooker),
                Stage(brief: "Leave it covered for 10 minutes, then fluff it from the bottom.", done: "the grains are separate", why: "the top and bottom even out", minutes: 11, hands: 1, canWait: 60),
            ]
        case .salad:
            return [
                Stage(brief: "Cook anything that must be cooked, then let it cool.", done: "it is cool to the touch", why: "warm food wilts the leaves", minutes: 15, hands: 5, gear: .burner),
                Stage(brief: "Wash the leaves and vegetables, dry them completely, and cut them.", done: "no water is left in the bowl", why: "dressing slides off wet leaves", minutes: 10, hands: 10, alongside: true),
                Stage(brief: "For the dressing, mix [sauce+dip+oil].", done: "it tastes a little too strong by itself", minutes: 4, hands: 4),
                Stage(brief: "Toss just before eating, a little dressing at a time.", done: "every leaf shines and none sits in a puddle", why: "dressed early, it goes limp", minutes: 2, hands: 2),
            ]
        case .baking:
            return [
                Stage(brief: "Heat the oven to 175 C, line the tin, and weigh everything.", done: "the oven says it is ready", minutes: 15, hands: 6, gear: .oven),
                Stage(brief: "Mix [wet+dairy+oil], or beat the butter and sugar if this recipe starts so.", done: "it is smooth, or pale and fluffy", minutes: 6, hands: 6, alongside: true),
                Stage(brief: "Add [dry] and mix only until combined.", done: "no dry flour shows", why: "more mixing makes it tough", minutes: 3, hands: 3),
                Stage(brief: "Fill the tin and bake about 35 minutes.", done: "a skewer comes out clean and the top springs back", why: "opening the door early makes it sink", minutes: 35, hands: 2, gear: .oven),
                Stage(brief: "Cool 10 minutes in the tin, then on a rack.", done: "it is no longer hot underneath", why: "cut hot, it crumbles", minutes: 30, hands: 1, canWait: 120),
            ]
        case .eggs:
            return [
                Stage(brief: "Cut and cook [vegetable+aromatic] first, then take them off the heat.", done: "they are soft with no water left", why: "wet fillings make eggs watery", minutes: 8, hands: 8, gear: .burner),
                Stage(brief: "Beat the eggs with a pinch of salt just before cooking.", done: "no streaks of white show", minutes: 2, hands: 2),
                Stage(brief: "Cook the eggs in oil or butter on medium-low, stirring gently, then add the rest.", done: "they are set but still shiny", why: "they keep cooking on the plate", minutes: 4, hands: 4, gear: .burner, canWait: 2),
            ]
        case .panFriedFish:
            return [
                Stage(brief: "Pat the fish very dry, skin above all, and salt it just before cooking.", done: "a paper towel comes away dry", why: "wet skin sticks and tears", minutes: 5, hands: 5), sauce,
                Stage(brief: "Heat the pan on medium-high, then add oil.", done: "the oil shimmers", minutes: 3, hands: 1, gear: .burner),
                Stage(brief: "Lay the fish skin side down, press 10 seconds, and cook 5 minutes without moving it.", done: "it lets go of the pan by itself", why: "forcing it tears the skin", minutes: 5, hands: 3, gear: .burner),
                Stage(brief: "Turn it, cook 1 to 2 minutes more, and finish with the sauce or lemon.", done: "it flakes and is just opaque in the middle", minutes: 2, hands: 2, gear: .burner, canWait: 3),
            ]
        case .other:
            return [
                Stage(brief: "Measure, wash and cut [main+vegetable+aromatic].", done: "everything is ready", minutes: 12, hands: 12),
                Stage(brief: "Season or marinate the main ingredient, and pat dry anything that should brown.", done: "it is evenly seasoned", minutes: 10, hands: 4),
                Stage(brief: "Heat the pan, pot or oven fully and cook the main ingredient on medium-high for about 15 minutes.", done: "it is cooked through", minutes: 15, hands: 10, gear: .burner),
                Stage(brief: "Add the remaining ingredients in the order they cook, slowest first.", done: "everything is tender", minutes: 10, hands: 8, gear: .burner),
                Stage(brief: "Taste, correct the salt, and finish the dish.", done: "it tastes full, not flat", minutes: 2, hands: 2, canWait: 10),
            ]
        }
    }
}

/// What an ingredient is for, so each step can name its own.
@Generable(description: "What an ingredient is for in the dish")
enum IngredientUse: String, CaseIterable {
    case main, vegetable, aromatic, spice, marinade, sauce, dip, oil, dairy, dry, wet, garnish
}

extension Stage {
    /// Puts the dish's own ingredients in place of slots like `[sauce+dip]`. Nil when the
    /// step is only about ingredients the dish doesn't have, like a marinade.
    func filled(with ingredients: [GeneratedDishIngredient]) -> Stage? {
        var stage = self
        var missing = false
        func fill(_ text: String) -> String {
            text.replacing(/\[([a-z+]+)\]/) { match in
                let uses = match.output.1.split(separator: "+").compactMap { IngredientUse(rawValue: String($0)) }
                let names = ingredients.filter { uses.contains($0.use) }.map { $0.item.amountAndName }
                if names.isEmpty { missing = true }
                return names.isEmpty ? uses.contains(.aromatic) ? "the garlic and other aromatics" : "the seasonings" : names.joined(separator: ", ")
            }
        }
        stage.brief = fill(brief)
        if missing, brief.hasPrefix("Mix [") || brief.hasPrefix("For the dipping") { return nil }
        if let main = ingredients.first(where: { $0.use == .main })?.item.name {
            for general in ["the main ingredient", "the meat or seafood", "the meat or bones", "the diced meat or seafood", "the pork", "the meat", "the fish"] {
                stage.brief = stage.brief.replacing(general, with: main)
                stage.quick = stage.quick.replacing(general, with: main)
            }
        }
        return stage
    }
}

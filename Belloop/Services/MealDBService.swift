import Foundation

// MARK: - Models
struct IngredientInfo: Sendable {
    let name: String   // what the user sees
    let keyword: String   // english keyword
    var categories: [String] = []   // OFF categories, from general to specific
    let daysLeft: Int

    // products expiring sooner count more
    var weight: Int {
        switch daysLeft {
        case ...0: 5
        case 1: 4
        case 2...3: 3
        default: 1
        }
    }
}

struct Recipe: Identifiable, Hashable, Sendable {
    let id: String
    var title: String
    let imageURL: URL?
    var ingredients: [String]
    var steps: [String]
    let sourceURL: URL?
    let usedProducts: [String]   // which of the chosen products it uses
    var pantryProducts: [String] = []   // other pantry products it also uses
    let missingCount: Int   // more or less what's missing
    let complexity: Complexity   // calculated on the english text
    let area: String?   // cuisine, to mix the results
    let category: String?   // category, used for sweet/savory
    var hasSweetIngredients = false   // SweetRule, calculated on the english text
}

// sweet = TheMealDB category "Dessert", or a recipe from a few other categories whose
// ingredients say it's sweet (SweetRule). the category alone wasn't enough: poffertjes and the
// fruit and cream cheese pastries are filed under "Breakfast", so they showed up under Savory.
// SweetSplit decides which recipes the ingredients can move
enum RecipeType: String, CaseIterable, Identifiable, Sendable {
    case all, savory, sweet
    var id: Self { self }

    // mayBeSweet: from SweetSplit. without it only desserts are sweet
    func matches(_ recipe: Recipe, mayBeSweet: Set<String>) -> Bool {
        let isDessert = recipe.category?.caseInsensitiveCompare("Dessert") == .orderedSame
        let isSweet = isDessert || (recipe.hasSweetIngredients && mayBeSweet.contains(recipe.id))
        switch self {
        case .all: return true
        case .sweet: return isSweet
        case .savory: return !isSweet
        }
    }
}

// MARK: - Sweet or savory, from the ingredients
// sweet = nothing savory in it, and something clearly sweet or a real amount of sugar.
// "has sugar" isn't enough: teriyaki, caramel pork and pad thai have it too, and bread has a
// spoon of it for the yeast. "has cinnamon" isn't either: lamb tagine
enum SweetRule {
    // the only categories it's used for. meat and fish are never sweet, and none of the
    // 100 "Vegetarian" recipes was (checked on all of TheMealDB, January 2027)
    static let categories = ["Breakfast", "Side", "Miscellaneous", "Pasta", "Starter", "Vegan"]

    // the ingredients a sweet recipe almost always has one of: TheMealDB gives the recipes of
    // each one without downloading them. it has 72 names like these ("Golden Caster Sugar",
    // "Medjool Dates"...), one request each: these 8 find all the sweet recipes of the categories
    // above. a new one they don't find stays under Savory
    static let commonIngredients = ["Sugar", "Caster Sugar", "Brown Sugar", "Icing Sugar",
                                    "Vanilla", "Vanilla Extract", "Cinnamon", "Raisins"]

    // the words of a list, in the same form as the words of an ingredient. without this "molasses",
    // "hummus" and "asparagus" never matched: the ingredient loses its final s, the list kept it
    private static func words(_ list: [String]) -> Set<String> {
        Set(list.flatMap { IngredientMatcher.orderedTokens($0) })
    }

    // "cardomom" isn't a typo of ours: TheMealDB writes it both ways, and hveder (Danish
    // cardamom buns) has this one
    private static let sweet = words([
        "vanilla", "chocolate", "cocoa", "cacao", "icing", "condensed", "jam", "marmalade", "caramel", "cinnamon",
        "cardamom", "cardomom",
        "raisin", "sultana", "apricot", "date", "cherry", "strawberry", "raspberry", "blackberry", "blueberry"
    ])
    private static let sugars = words(["sugar", "honey", "syrup", "molasses", "treacle", "jaggery"])
    private static let savory = words([
        "onion", "shallot", "scallion", "garlic", "leek", "chive", "tomato", "passata",
        "pepper", "peppercorn", "chilli", "chili", "chillies", "jalapeno", "scotch", "paprika", "cumin", "turmeric", "curry", "masala",
        "mustard", "stock", "bouillon", "broth", "vinegar", "soy", "worcestershire", "mayonnaise", "miso", "tahini", "hummus",
        "beef", "pork", "chicken", "lamb", "turkey", "duck", "veal", "goat", "mincemeat", "bacon", "ham", "sausage",
        "chorizo", "prosciutto", "salami",
        "fish", "salmon", "haddock", "cod", "codfish", "tuna", "prawn", "shrimp", "squid", "crab", "anchovy",
        "parsley", "coriander", "cilantro", "basil", "thyme", "rosemary", "oregano", "dill", "sage", "tarragon",
        "cheese", "cheddar", "mozzarella", "parmesan", "feta", "gruyère", "brie",
        "cabbage", "sauerkraut", "celery", "cucumber", "lettuce", "aubergine", "eggplant", "courgette", "broccoli",
        "spinach", "mushroom", "asparagus", "olive", "caper", "bean", "lentil", "chickpea", "pea"
    ])

    static func isSweet(_ ingredients: [(name: String, measure: String)]) -> Bool {
        var hasSweet = false
        var hasYeast = false
        var sugar = 0.0
        for (name, measure) in ingredients {
            let words = Set(IngredientMatcher.orderedTokens(name))
            if isSavory(words) { return false }
            if !words.isDisjoint(with: sweet) { hasSweet = true }
            if words.contains("yeast") { hasYeast = true }
            // not sugar snap peas
            if !words.isDisjoint(with: sugars), !words.contains("snap") { sugar += grams(measure) }
        }
        // 50 g: a spoon or two is seasoning. with yeast it's bread dough (challah has 70 g)
        return hasSweet || (sugar >= 50 && !hasYeast)
    }

    // a few names have a savory word but aren't: cream cheese is in the pastries, torrijas are
    // fried in olive oil, sticky rice cake has mung bean paste, and there's "vanilla bean paste"
    private static func isSavory(_ words: Set<String>) -> Bool {
        if words.contains("oil") || words.contains("vanilla") { return false }
        if words.isSuperset(of: ["cream", "cheese"]) || words.isSuperset(of: ["bean", "paste"]) { return false }
        return !words.isDisjoint(with: savory)
    }

    // "6 tablespoons", "1 1/2 cups", "¾ cup", "750g" -> grams of sugar, more or less.
    // no number or a unit it doesn't know ("To serve", "Pinch") = 0
    static func grams(_ measure: String) -> Double {
        var text = measure.lowercased()
        for (symbol, fraction) in [("½", " 1/2"), ("¼", " 1/4"), ("¾", " 3/4")] {
            text = text.replacingOccurrences(of: symbol, with: fraction)
        }
        guard let match = text.trimmingCharacters(in: .whitespaces)
            .firstMatch(of: /^(?:(\d+)\s+)?(?:(\d+)\/(\d+)|(\d+(?:\.\d+)?))[^a-z]*([a-z]*)/) else { return 0 }
        var amount = match.1.flatMap { Double($0) } ?? 0
        if let top = match.2.flatMap({ Double($0) }), let bottom = match.3.flatMap({ Double($0) }), bottom > 0 {
            amount += top / bottom
        } else if let number = match.4.flatMap({ Double($0) }) {
            amount += number
        }
        let unit = match.5
        if unit.hasPrefix("cup") { return amount * 200 }
        if unit.hasPrefix("tb") || unit.hasPrefix("tablesp") { return amount * 12.5 }
        if unit.hasPrefix("ts") || unit.hasPrefix("teasp") { return amount * 4 }
        if unit.hasPrefix("kg") { return amount * 1000 }
        if unit.hasPrefix("oz") || unit.hasPrefix("ounce") { return amount * 28 }
        if unit.hasPrefix("lb") || unit.hasPrefix("pound") { return amount * 454 }
        return ["g", "gr", "gram", "grams", "ml"].contains(String(unit)) ? amount : 0
    }
}

// which recipes the ingredients can move to Sweet. one for each recipe sheet, decided once:
// Savory and Sweet always use the same answer, so a recipe is in one list and never in both or none.
// empty (a list failed, or wasn't here in time for Savory) = only desserts are sweet, like in 1.0
actor SweetSplit {
    private var decided: Set<String>?

    // called as soon as the sheet opens, so the lists load next to the other requests
    nonisolated func start() {
        Task { _ = try? await MealDBCatalog.shared.mayBeSweet() }
    }

    // Savory never waits for the lists: it takes them only if they're already here
    func recipeIDs(waiting: Bool) async -> Set<String> {
        if let decided { return decided }
        let loaded = waiting ? try? await MealDBCatalog.shared.mayBeSweet()
                             : await MealDBCatalog.shared.loadedMayBeSweet
        if let decided { return decided }   // the other list decided in the meantime
        let ids = loaded ?? []
        decided = ids
        return ids
    }
}

// the recipes found, or why there are none
struct RecipeSearchResult: Sendable {
    enum EmptyReason: Sendable {
        case network   // no connection
        case noKnownIngredient   // no recipe uses these products
        case noneOfType   // recipes exist but not sweet/savory as chosen
    }

    var recipes: [Recipe] = []
    // products not used by any recipe, we show them so the user knows why
    var unusedProducts: [String] = []
    var emptyReason: EmptyReason? = nil
}

// difficulty, guessed from number of ingredients and steps
enum Complexity: Int, Comparable, Hashable, Sendable {
    case easy, medium, elaborate

    static func < (lhs: Complexity, rhs: Complexity) -> Bool { lhs.rawValue < rhs.rawValue }

    static func rate(ingredients: Int, characters: Int) -> Complexity {
        if ingredients <= 9 && characters <= 1000 { return .easy }
        if ingredients <= 13 && characters <= 2000 { return .medium }
        return .elaborate
    }
}

// MARK: - TheMealDB ingredient list (downloaded once)
actor MealDBCatalog {
    static let shared = MealDBCatalog()
    private var cached: [String]?
    private var cachedDesserts: Set<String>?
    // recipes per ingredient, so Refresh and Sweet/Savory don't ask the server again
    private var byIngredient: [String: [MealDBService.MealSummary]] = [:]

    func recipes(with ingredient: String) -> [MealDBService.MealSummary]? { byIngredient[ingredient] }
    func store(_ meals: [MealDBService.MealSummary], for ingredient: String) { byIngredient[ingredient] = meals }

    // recipes already downloaded, so Refresh and Sweet/Savory don't download them again
    private var details: [String: [String: String?]] = [:]

    func detail(_ id: String) -> [String: String?]? { details[id] }
    func store(_ meal: [String: String?], id: String) { details[id] = meal }

    // recipes that aren't desserts but may be sweet: in one of SweetRule's categories AND with one
    // of its common ingredients (46 recipes instead of 171). their ingredients are checked later,
    // when they're downloaded. 14 small lists, once. if one fails they all count as failed,
    // and the next recipe sheet tries again
    private(set) var loadedMayBeSweet: Set<String>?
    private var loadingMayBeSweet: Task<Set<String>, Error>?

    func mayBeSweet() async throws -> Set<String> {
        if let loadedMayBeSweet { return loadedMayBeSweet }
        let task = loadingMayBeSweet ?? Task { try await MealDBService.mayBeSweet() }
        loadingMayBeSweet = task
        defer { loadingMayBeSweet = nil }
        let ids = try await task.value
        loadedMayBeSweet = ids
        return ids
    }

    // ids of all desserts, also downloaded once
    func dessertIDs() async throws -> Set<String> {
        if let cachedDesserts { return cachedDesserts }
        guard let url = URL(string: MealDBService.base + "/filter.php?c=Dessert") else { return [] }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }

        struct Response: Decodable {
            struct Entry: Decodable { let idMeal: String }
            let meals: [Entry]?
        }
        let ids = Set(try JSONDecoder().decode(Response.self, from: data).meals?.map(\.idMeal) ?? [])
        cachedDesserts = ids
        return ids
    }

    func ingredientNames() async throws -> [String] {
        if let cached { return cached }
        guard let url = URL(string: MealDBService.base + "/list.php?i=list") else { return [] }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }

        struct Response: Decodable {
            struct Entry: Decodable { let strIngredient: String }
            let meals: [Entry]?
        }
        let names = try JSONDecoder().decode(Response.self, from: data).meals?.map(\.strIngredient) ?? []
        cached = names
        return names
    }
}

// MARK: - Matching: "whole milk" -> "Milk"
// the ingredient can be more general than the product ("whole milk" -> Milk),
// never more specific: "bars" isn't "Mars Bar", "corn" isn't "Creamed Corn".
// before, a word inside a longer ingredient was accepted too, and with TheMealDB's list that gave
// sodas -> Bicarbonate Of Soda, vegetables -> Vegetable Oil, juices -> Lemon Juice, cereal bars -> Mars Bar
enum IngredientMatcher {
    // the keyword first, then the OFF categories (most specific first)
    static func catalogName(for info: IngredientInfo, in catalog: [String]) -> String? {
        let fromCategories = info.categories.reversed().lazy.compactMap { categoryMatch(for: $0, in: catalog) }
        // eaten or drunk as it is: only its own category counts, if it's an ingredient by name
        if isReadyToEat(info) { return fromCategories.first }
        return bestMatch(for: info.keyword, in: catalog) ?? fromCategories.first
    }

    // Open Food Facts files every drink under "Beverages", snacks (bars, biscuits, crisps, sweets)
    // under "Snacks", ready meals under "Meals" and dessert cups under "Desserts", the same way in
    // every language (like "Pastas" below). you eat or drink those as they are, so they only get
    // recipes when their own category is an ingredient by name: "Dark chocolates" -> Dark Chocolate,
    // "Coconut milks" -> Coconut Milk. a drink made with blood orange juice isn't an orange,
    // cereal bars aren't a Mars Bar, chocolate corn cakes aren't corn and chocolate
    private static let readyToEat: Set<String> = ["beverages", "snacks", "meals", "desserts"]

    static func isReadyToEat(_ info: IngredientInfo) -> Bool {
        info.categories.contains { readyToEat.contains($0) }
    }

    private static let stopwords: Set<String> = ["of", "and", "the", "with", "in", "a", "for"]

    private struct Entry {
        let name: String
        let tokens: Set<String>
        let last: String?   // the main word: "tomato" in "Grape Tomatoes"

        init(_ name: String) {
            let ordered = IngredientMatcher.orderedTokens(name)
            self.name = name
            tokens = Set(ordered)
            last = ordered.last
        }
    }

    static func bestMatch(for keyword: String, in catalog: [String]) -> String? {
        let entries = catalog.map(Entry.init)

        // exact match
        if let exact = same(orderedTokens(keyword), in: entries) { return exact.name }

        // "hazelnut spread with cocoa" is a spread, so only the first part counts
        let ordered = orderedTokens(mainPart(of: keyword))
        guard let head = ordered.last else { return nil }
        if let exact = same(ordered, in: entries) { return exact.name }

        // the keyword contains the ingredient ("whole milk" has "milk"), longest one wins.
        // same main word though: "whole milk" -> milk is fine, but "basil pesto" isn't basil
        let key = Set(ordered)
        let inside = entries.filter { !$0.tokens.isEmpty && $0.tokens.isSubset(of: key) && $0.last == head }
        return inside.max(by: { $0.tokens.count < $1.tokens.count })?.name
        // nothing more: an ingredient that only contains the keyword is a guess
        // (in a test with 168 names typed by hand: corn -> Creamed Corn, artichokes -> Jerusalem
        // Artichokes). better to skip the product, or let the title search try (pesto, beans)
    }

    // the same words with the same main word: "chocolate milk" isn't "Milk Chocolate"
    private static func same(_ ordered: [String], in entries: [Entry]) -> Entry? {
        guard let last = ordered.last else { return nil }
        let key = Set(ordered)
        return entries.first { $0.tokens == key && $0.last == last }
    }

    private static func mainPart(of keyword: String) -> String {
        var text = " " + keyword.lowercased() + " "
        // don't split on "and": "cocoa and hazelnut spread" is still a spread
        for separator in [" with ", " in ", ",", "(", " - ", " – "] {
            if let range = text.range(of: separator) { text = String(text[..<range.lowerBound]) + " " }
        }
        return text
    }

    // for OFF categories: exact matches only ("semi skimmed milks" -> Semi-skimmed Milk).
    // categories are too broad to guess from: "bars" became Mars Bar, "sodas" Bicarbonate Of Soda
    static func categoryMatch(for category: String, in catalog: [String]) -> String? {
        same(orderedTokens(mainPart(of: category)), in: catalog.map(Entry.init))?.name
    }

    // MARK: Pasta
    // In TheMealDB every pasta shape is its own ingredient (Rigatoni, Penne Rigate, Spaghetti...)
    // with only a few recipes each, so "Rigatoni De Cecco" found nothing savory.
    // But a carbonara works with rigatoni or bucatini, so pasta looks at TheMealDB's whole
    // "Pasta" category. Both sides come from the databases, no word lists in the code:
    // Open Food Facts puts every pasta product in "Pastas" (pasta sauces are in another category)
    static func isPasta(_ info: IngredientInfo) -> Bool {
        info.categories.contains("pastas")
    }

    // same words only ("rigatoni" -> "Rigatoni"), nothing looser
    static func exactMatch(for keyword: String, in catalog: [String]) -> String? {
        same(orderedTokens(keyword), in: catalog.map(Entry.init))?.name
    }

    // if it's not an ingredient, maybe we can find it in recipe titles
    static func titleTerm(keyword: String) -> String? {
        // only one word like pesto or tahini: two words matched random titles
        let words = orderedTokens(keyword)
        guard words.count == 1, keyword.count >= 4 else { return nil }
        return keyword
    }

    // a title search for "biscuits" finds Anzac biscuits and Mamoul (Eid biscuits): those
    // recipes make biscuits, they don't use them. it's the main word of the title (or of the part
    // in brackets) that says what you're making. "Spaghetti with pesto" and "Pesto Pasta" use pesto,
    // "Basil Pesto" makes it
    static func titleMakes(_ title: String, term: String) -> Bool {
        guard let key = orderedTokens(term).last else { return false }
        let parts = title.split(whereSeparator: { "()[],".contains($0) })
        return parts.contains { orderedTokens(mainPart(of: String($0))).last == key }
    }

    static func orderedTokens(_ text: String) -> [String] {
        text.lowercased()
            .split(whereSeparator: { !$0.isLetter })
            .map(String.init)
            .filter { $0.count > 1 && !stopwords.contains($0) }
            .map(stem)
    }

    // simple plural -> singular (eggs, tomatoes, berries)
    // nonisolated: only string work, so it can run anywhere
    nonisolated private static func stem(_ word: String) -> String {
        if word.hasSuffix("ies"), word.count > 4 { return String(word.dropLast(3)) + "y" }
        if word.hasSuffix("oes") { return String(word.dropLast(2)) }
        if word.hasSuffix("s"), !word.hasSuffix("ss") { return String(word.dropLast()) }
        return word
    }
}

// MARK: - TheMealDB
// key "1" is only for development and learning: an app on the App Store needs the
// supporter key (themealdb.com/api.php). The repo is public, so the key isn't in the code:
// put it in Belloop/Resources/Secrets.plist (key "MealDBKey"). That file is in .gitignore,
// Xcode adds it to the app by itself. Without it the app uses "1"
enum MealDBService {
    nonisolated static let base: String = {
        let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist")
        let secrets = url.flatMap { NSDictionary(contentsOf: $0) }
        let key = (secrets?["MealDBKey"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "1"
        return "https://www.themealdb.com/api/json/v1/\(key)"
    }()

    struct MealSummary: Decodable, Hashable, Sendable {
        let idMeal: String
        let strMeal: String
    }
    private struct FilterResponse: Decodable { let meals: [MealSummary]? }
    private struct LookupResponse: Decodable { let meals: [[String: String?]]? }

    // Finds recipes for the chosen products.
    // A recipe must use at least one chosen product (that's the main focus).
    // Then it gets extra points if it also uses other things in the pantry,
    // and loses points for every ingredient the user would have to buy.
    // Recipes already shown are skipped so Refresh gives new ones.
    static func recipes(for ingredients: [IngredientInfo], pantry: [IngredientInfo] = [],
                        type: RecipeType = .all, split: SweetSplit = SweetSplit(),
                        excluding shown: Set<String> = [], limit: Int = 8) async -> RecipeSearchResult {
        guard let catalog = try? await MealDBCatalog.shared.ingredientNames(), !catalog.isEmpty else {
            return RecipeSearchResult(emptyReason: .network)
        }

        // 1. find the TheMealDB ingredient for each chosen product,
        // and if nothing works, search the word in recipe titles
        var groups: [String: [IngredientInfo]] = [:]
        var pending: [Lookup] = []
        var unused: [String] = []
        for info in ingredients.sorted(by: { $0.weight > $1.weight }).prefix(8) {
            if IngredientMatcher.isPasta(info) {
                // the whole Pasta category, and the recipe must have some kind of pasta in it
                pending.append(Lookup(infos: [info], category: pastaCategory))
                // the exact shape too, it can find recipes filed under Beef or Seafood
                if let shape = IngredientMatcher.exactMatch(for: info.keyword, in: catalog) {
                    groups[shape, default: []].append(info)
                }
            } else if let match = IngredientMatcher.catalogName(for: info, in: catalog) {
                groups[match, default: []].append(info)
            } else if !IngredientMatcher.isReadyToEat(info), let term = IngredientMatcher.titleTerm(keyword: info.keyword) {
                // not for drinks and snacks: "cola" or "biscuits" in a title isn't the same thing
                pending.append(Lookup(infos: [info], ingredient: nil, title: term))
            } else {
                unused.append(info.name)
            }
        }
        let lookups = pending + groups.map { Lookup(infos: $0.value, ingredient: $0.key, title: nil) }
        guard !lookups.isEmpty else {
            return RecipeSearchResult(unusedProducts: unused, emptyReason: .noKnownIngredient)
        }

        // the rest of the pantry: only products that are real TheMealDB ingredients,
        // the most urgent first, max 12 so we don't send too many requests
        var pantryGroups: [String: [String]] = [:]   // ingredient -> product names
        let choosingPasta = lookups.contains { $0.category == pastaCategory }
        for info in pantry.sorted(by: { $0.weight > $1.weight }) {
            if IngredientMatcher.isPasta(info) {
                if !choosingPasta { pantryGroups[pastaKey, default: []].append(info.name) }
                continue
            }
            guard let match = IngredientMatcher.catalogName(for: info, in: catalog), groups[match] == nil else { continue }
            guard pantryGroups[match] != nil || pantryGroups.count < 12 else { continue }
            pantryGroups[match, default: []].append(info.name)
        }

        // 2. one request per ingredient, all at the same time (free key = 1 ingredient per request).
        // nil = request failed, [] = no recipes
        // the keys are copied first: async let runs at the same time, so it can't read a var that may change
        let pantryKeys = Array(pantryGroups.keys)
        async let selectedAnswers = fetch(lookups)
        async let pantryAnswers = fetchPantry(pantryKeys)
        let answers = await selectedAnswers
        let pantryLists = await pantryAnswers

        // which pantry ingredients each recipe uses
        var pantryHits: [String: Set<String>] = [:]
        for (ingredient, ids) in pantryLists {
            for id in ids { pantryHits[id, default: []].insert(ingredient) }
        }

        // 3. score
        var scored: [String: Scored] = [:]
        var failedRequests = 0
        // a product can have two searches (Pasta + Rigatoni): it's unused only if both found nothing
        var answered: Set<String> = []
        var found: Set<String> = []
        for (index, answer) in answers {
            let lookup = lookups[index]
            guard var meals = answer else { failedRequests += 1; continue }
            // found by title: only recipes that use the thing, not the ones that make it
            if let term = lookup.title {
                meals = meals.filter { !IngredientMatcher.titleMakes($0.strMeal, term: term) }
            }
            answered.formUnion(lookup.infos.map(\.name))
            if !meals.isEmpty { found.formUnion(lookup.infos.map(\.name)) }
            for meal in meals {
                var entry = scored[meal.idMeal, default: Scored()]
                // once per product, even if two searches found the same recipe (Pasta + Rigatoni)
                for info in lookup.infos where !entry.used.contains(info.name) {
                    entry.score += info.weight
                    entry.used.insert(info.name)
                }
                let key = lookup.ingredient ?? lookup.title ?? lookup.category ?? ""
                entry.have.insert(key)
                if let category = lookup.category {
                    entry.chosenCategories.insert(category)
                } else {
                    entry.chosenKeys.insert(key)
                    entry.exact = true   // TheMealDB lists the product itself (Rigatoni), not just its category
                }
                scored[meal.idMeal] = entry
            }
        }
        unused.append(contentsOf: answered.subtracting(found).sorted())
        for id in scored.keys {
            guard let hits = pantryHits[id] else { continue }
            scored[id]?.have.formUnion(hits)
            scored[id]?.pantry = Set(hits.flatMap { pantryGroups[$0] ?? [] })
        }
        let finalScores = scored
        var all = finalScores.map { Candidate(id: $0.key, scored: $0.value) }
        guard !all.isEmpty else {
            let reason: RecipeSearchResult.EmptyReason = failedRequests == answers.count ? .network : .noKnownIngredient
            return RecipeSearchResult(unusedProducts: unused, emptyReason: reason)
        }

        // sweet/savory filter before downloading details, with the dessert ids.
        // if that list fails we filter later by category.
        // Sweet also takes the recipes that may be sweet: they're picked and downloaded together
        // with the desserts (24 in all), and the ones that aren't sweet are dropped in step 5
        let maybe = type == .sweet ? await split.recipeIDs(waiting: true) : []
        if type != .all, let desserts = try? await MealDBCatalog.shared.dessertIDs() {
            all = all.filter { type == .sweet ? desserts.contains($0.id) || maybe.contains($0.id)
                                              : !desserts.contains($0.id) }
        }
        guard !all.isEmpty else {
            return RecipeSearchResult(unusedProducts: unused, emptyReason: .noneOfType)
        }

        // 4. random pick, but higher score = more chances. so Refresh is always different.
        // take 3x so mix() can drop the complicated ones. old recipes only if there aren't enough new ones
        // recipes with the exact product (Rigatoni) are picked first, then the rest of the category (Pasta)
        let wanted = limit * 3
        func pick(_ pool: [Candidate], count: Int) -> [Candidate] {
            let exact = weightedSample(pool.filter(\.scored.exact), count: count)
            return exact + weightedSample(pool.filter { !$0.scored.exact }, count: count - exact.count)
        }
        var picked = pick(all.filter { !shown.contains($0.id) }, count: wanted)
        if picked.count < limit {
            picked += pick(all.filter { shown.contains($0.id) }, count: wanted - picked.count)
        }
        let candidates = picked

        let details = await withTaskGroup(of: Recipe?.self, returning: [Recipe].self) { group in
            for candidate in candidates {
                let scored = candidate.scored
                group.addTask {
                    guard let recipe = try? await detail(id: candidate.id, used: scored.used.sorted(),
                                                         pantry: scored.pantry.sorted(), haveCount: scored.have.count)
                    else { return nil }
                    // double check: the recipe really has the chosen product in it
                    // a recipe from the Pasta category is a pasta dish, TheMealDB says so
                    if let category = recipe.category, scored.chosenCategories.contains(category) { return recipe }
                    return uses(recipe, any: scored.chosenKeys) ? recipe : nil
                }
            }
            var out: [Recipe] = []
            for await recipe in group { if let recipe { out.append(recipe) } }
            return out
        }

        // 5. mix and sort
        let mayBeSweet = type == .all ? [] : await split.recipeIDs(waiting: false)
        let matching = details.filter { type.matches($0, mayBeSweet: mayBeSweet) }
        let exactIDs = Set(finalScores.filter { $0.value.exact }.keys)
        let recipes = mix(matching, scores: finalScores.mapValues(\.score), exact: exactIDs, limit: limit)
        guard !recipes.isEmpty else {
            return RecipeSearchResult(unusedProducts: unused,
                                      emptyReason: details.isEmpty ? .network : .noneOfType)
        }
        return RecipeSearchResult(recipes: recipes, unusedProducts: unused)
    }

    // search by ingredient, or by title if that's all we have
    private struct Lookup: Sendable {
        let infos: [IngredientInfo]
        var ingredient: String? = nil
        var title: String? = nil
        var category: String? = nil
    }

    // nonisolated: plain constants, read inside the parallel requests
    nonisolated private static let pastaCategory = "Pasta"
    // pantry key for "any pasta"
    nonisolated private static let pastaKey = "category:Pasta"

    private static func fetch(_ lookups: [Lookup]) async -> [(Int, [MealSummary]?)] {
        await withTaskGroup(of: (Int, [MealSummary]?).self, returning: [(Int, [MealSummary]?)].self) { group in
            for (index, lookup) in lookups.enumerated() {
                group.addTask {
                    if let ingredient = lookup.ingredient {
                        return (index, try? await search(ingredient: ingredient))
                    }
                    if let title = lookup.title {
                        return (index, try? await search(title: title))
                    }
                    if let category = lookup.category {
                        return (index, try? await search(category: category))
                    }
                    return (index, [])
                }
            }
            var all: [(Int, [MealSummary]?)] = []
            for await entry in group { all.append(entry) }
            return all
        }
    }

    // recipe ids for each pantry ingredient (a failed request just counts as none)
    private static func fetchPantry(_ ingredients: [String]) async -> [String: Set<String>] {
        await withTaskGroup(of: (String, Set<String>).self, returning: [String: Set<String>].self) { group in
            for ingredient in ingredients {
                group.addTask {
                    let meals: [MealSummary]
                    if ingredient == pastaKey {
                        meals = (try? await search(category: pastaCategory)) ?? []
                    } else {
                        meals = (try? await search(ingredient: ingredient)) ?? []
                    }
                    return (ingredient, Set(meals.map(\.idMeal)))
                }
            }
            var all: [String: Set<String>] = [:]
            for await (ingredient, ids) in group { all[ingredient] = ids }
            return all
        }
    }

    // MARK: Random pick + mix
    private struct Scored: Sendable {
        var score = 0                  // weights of the chosen products it uses
        var used: Set<String> = []     // chosen products it uses
        var pantry: Set<String> = []   // other pantry products it uses
        var have: Set<String> = []     // its ingredients the user already has
        var chosenKeys: Set<String> = []   // the ingredient names (or title words) it was found with
        var chosenCategories: Set<String> = []   // or the TheMealDB category (Pasta)
        var exact = false   // found by the product itself, these go first
    }

    // true if one of the keys is in the recipe's ingredients or title (English text, before translation)
    // nonisolated: it only reads text, and it's called inside the parallel downloads
    nonisolated private static func uses(_ recipe: Recipe, any keys: Set<String>) -> Bool {
        let ingredients = recipe.ingredients.joined(separator: " | ").lowercased()
        let title = recipe.title.lowercased()
        return keys.contains { key in
            let k = key.lowercased()
            return !k.isEmpty && (ingredients.contains(k) || title.contains(k))
        }
    }
    private struct Candidate: Sendable { let id: String; let scored: Scored }

    // weighted random sampling (Efraimidis-Spirakis, found it online):
    // key = u^(1/w), highest keys win. chosen products count double, pantry ones help a bit
    private static func weightedSample(_ candidates: [Candidate], count: Int) -> [Candidate] {
        guard count > 0 else { return [] }
        return candidates
            .map { candidate -> (Candidate, Double) in
                let points = Double(candidate.scored.score * 2 + candidate.scored.pantry.count)
                let weight = max(1, points * points)
                return (candidate, pow(Double.random(in: 0.000_001...1), 1 / weight))
            }
            .sorted { $0.1 > $1.1 }
            .prefix(count)
            .map(\.0)
    }

    // ranking: chosen products matter most, then other pantry products,
    // and every ingredient to buy costs a point. elaborate recipes only if nothing else is left.
    // max 2 per cuisine so the list isn't all Italian
    private static func mix(_ recipes: [Recipe], scores: [String: Int], exact: Set<String>, limit: Int) -> [Recipe] {
        func fit(_ recipe: Recipe) -> Int {
            5 * (scores[recipe.id] ?? 0) + 2 * recipe.pantryProducts.count - recipe.missingCount
        }
        func better(_ a: Recipe, _ b: Recipe) -> Bool {
            // recipes with the exact product on top, then the others (any pasta)
            let ea = exact.contains(a.id), eb = exact.contains(b.id)
            if ea != eb { return ea }
            let fa = fit(a), fb = fit(b)
            if fa != fb { return fa > fb }
            if a.complexity != b.complexity { return a.complexity < b.complexity }   // then easier
            return a.missingCount < b.missingCount   // then less to buy
        }
        let byPriority = recipes.sorted(by: better)

        var chosen: [Recipe] = []
        var perArea: [String: Int] = [:]
        for recipe in byPriority where chosen.count < limit && recipe.complexity != .elaborate {
            let areaCount = recipe.area.map { perArea[$0, default: 0] } ?? 0
            guard areaCount < 2 else { continue }
            chosen.append(recipe)
            if let area = recipe.area { perArea[area, default: 0] += 1 }
        }
        // not enough simple ones: fill with the best of what's left
        for recipe in byPriority where chosen.count < limit && !chosen.contains(recipe) {
            chosen.append(recipe)
        }
        return chosen.sorted(by: better)
    }

    // MARK: Endpoints
    static func search(ingredient: String) async throws -> [MealSummary] {
        let formatted = ingredient.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "_")
        if let saved = await MealDBCatalog.shared.recipes(with: formatted) { return saved }
        guard let encoded = formatted.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "\(base)/filter.php?i=\(encoded)") else { return [] }
        let data = try await fetch(url)
        // when there are no results the API returns something weird, so just empty
        let meals = (try? JSONDecoder().decode(FilterResponse.self, from: data))?.meals ?? []
        await MealDBCatalog.shared.store(meals, for: formatted)
        return meals
    }

    // all the recipes of a category, e.g. Pasta (saved like the ingredients)
    static func search(category: String) async throws -> [MealSummary] {
        let cacheKey = "category:" + category.lowercased()
        if let saved = await MealDBCatalog.shared.recipes(with: cacheKey) { return saved }
        guard var comps = URLComponents(string: "\(base)/filter.php") else { return [] }
        comps.queryItems = [URLQueryItem(name: "c", value: category)]
        guard let url = comps.url else { return [] }
        let data = try await fetch(url)
        let meals = (try? JSONDecoder().decode(FilterResponse.self, from: data))?.meals ?? []
        await MealDBCatalog.shared.store(meals, for: cacheKey)
        return meals
    }

    // see MealDBCatalog.mayBeSweet. every one of these lists has recipes, so an empty one is an error too
    static func mayBeSweet() async throws -> Set<String> {
        try await withThrowingTaskGroup(of: (isCategory: Bool, ids: [String]).self) { group in
            for category in SweetRule.categories {
                group.addTask { (true, try await search(category: category).map(\.idMeal)) }
            }
            for ingredient in SweetRule.commonIngredients {
                group.addTask { (false, try await search(ingredient: ingredient).map(\.idMeal)) }
            }
            // Sweet waits for these: with a bad connection, better the desserts alone than a long spinner
            group.addTask {
                try await Task.sleep(for: .seconds(10))
                throw URLError(.timedOut)
            }
            defer { group.cancelAll() }

            var inCategories: Set<String> = []
            var withIngredients: Set<String> = []
            for _ in 0..<(SweetRule.categories.count + SweetRule.commonIngredients.count) {
                guard let list = try await group.next(), !list.ids.isEmpty else { throw URLError(.badServerResponse) }
                if list.isCategory { inCategories.formUnion(list.ids) } else { withIngredients.formUnion(list.ids) }
            }
            return inCategories.intersection(withIngredients)
        }
    }

    // recipes with the word in the title
    static func search(title: String) async throws -> [MealSummary] {
        guard var comps = URLComponents(string: "\(base)/search.php") else { return [] }
        comps.queryItems = [URLQueryItem(name: "s", value: title)]
        guard let url = comps.url else { return [] }
        let data = try await fetch(url)
        return (try? JSONDecoder().decode(FilterResponse.self, from: data))?.meals ?? []
    }

    static func detail(id: String, used: [String], pantry: [String] = [], haveCount: Int = 0) async throws -> Recipe? {
        let meal: [String: String?]
        if let saved = await MealDBCatalog.shared.detail(id) {
            meal = saved
        } else {
            guard let url = URL(string: "\(base)/lookup.php?i=\(id)") else { return nil }
            let data = try await fetch(url)
            guard let found = try JSONDecoder().decode(LookupResponse.self, from: data).meals?.first else { return nil }
            await MealDBCatalog.shared.store(found, id: id)
            meal = found
        }

        func value(_ key: String) -> String? {
            guard let raw = meal[key] ?? nil else { return nil }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }

        var ingredients: [String] = []
        var parts: [(name: String, measure: String)] = []
        for i in 1...20 {
            guard let ingredient = value("strIngredient\(i)") else { continue }
            let measure = value("strMeasure\(i)") ?? ""
            parts.append((ingredient, measure))
            ingredients.append("\(measure) \(ingredient)".trimmingCharacters(in: .whitespaces))
        }

        let stepList = steps(from: value("strInstructions") ?? "")

        return Recipe(
            id: id,
            title: value("strMeal") ?? "",
            imageURL: value("strMealThumb").flatMap(URL.init(string:)),
            ingredients: ingredients,
            steps: stepList,
            sourceURL: (value("strSource") ?? value("strYoutube")).flatMap(URL.init(string:)),
            usedProducts: used,
            pantryProducts: pantry,
            missingCount: max(0, ingredients.count - max(haveCount, used.count)),
            complexity: .rate(ingredients: ingredients.count, characters: stepList.joined().count),
            area: value("strArea").flatMap { $0.caseInsensitiveCompare("Unknown") == .orderedSame ? nil : $0 },
            category: value("strCategory"),
            hasSweetIngredients: SweetRule.isSweet(parts)
        )
    }

    // MARK: Helpers
    private static func fetch(_ url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    // split the instructions into steps and remove lines like "STEP 1"
    private static func steps(from text: String) -> [String] {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { line in
                !line.isEmpty &&
                line.range(of: #"^(step\s*)?\d+[.:)]?$"#, options: [.regularExpression, .caseInsensitive]) == nil
            }
    }
}

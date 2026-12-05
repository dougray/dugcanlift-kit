import Foundation

/// The aisle a shopping-list line goes under. Ten fixed aisles, in display
/// order (`allCases`), with the approved headings (`title`).
///
/// The rule lives here, in the Kotlin kit's `ShoppingAisle` and in the web's
/// `cook/web/aisles.js`, and all three are tested against
/// `data/aisles-cases.json`, written by hand before any matcher. `table` is
/// `aisles.js`'s table entry for entry, and `ShoppingAisleTests` reads that
/// file to prove it. Change the table in all three or none. Spec: LIFT
/// superproject `2026-11-11-recipe-features-from-recime-design.md`, section 3.
///
/// - A unit of can, cans, jar, jars, tin or tins is `.canned`, checked first.
/// - Otherwise the name is NFC-normalized, lowercased and split on runs of
///   anything that is not a letter or a digit. A table phrase matches a
///   contiguous run of those words, an input word matching a table word when
///   equal, or equal after dropping a trailing "s" or "es".
/// - The match with the most words wins; a tie goes to the one that starts
///   latest (the head noun of "chicken stock" is "stock"). No match is `.other`.
/// - "Other is fine, a wrong aisle is not": a word that could mean two aisles
///   ("beans", "tuna", "peppers") stays out of the table.
///
/// Derived, never stored: no aisle reaches a store, a backup or a plan link,
/// so the table can improve without a migration.
public enum ShoppingAisle: String, CaseIterable, Codable, Sendable {
    case produce, meat, dairy, bakery, frozen, canned, pantry, spices, drinks, other

    /// The heading, approved 2026-11-30. "Pantry" without the spec's parenthesis.
    public var title: String {
        switch self {
        case .produce: return kitText("Produce")
        case .meat: return kitText("Meat & seafood")
        case .dairy: return kitText("Dairy & eggs")
        case .bakery: return kitText("Bakery")
        case .frozen: return kitText("Frozen")
        case .canned: return kitText("Canned & jarred")
        case .pantry: return kitText("Pantry")
        case .spices: return kitText("Spices")
        case .drinks: return kitText("Drinks")
        case .other: return kitText("Other")
        }
    }

    /// Parsed units that make a line canned, whatever its name.
    public static let cannedUnits: [String] = ["can", "cans", "jar", "jars", "tin", "tins"]

    /// Whether a parsed unit is a can, jar or tin.
    public static func isCannedUnit(_ unit: String?) -> Bool {
        guard let unit else { return false }
        return cannedUnits.contains(unit.lowercased())
    }

    /// The aisle for a parsed item name and, when there is one, its parsed unit.
    public static func aisle(for name: String, unit: String? = nil) -> ShoppingAisle {
        if isCannedUnit(unit) { return .canned }
        let input = words(name).map { Array($0.unicodeScalars) }
        var best: ShoppingAisle?
        var bestLength = 0
        var bestStart = -1
        for phrase in phrases {
            let n = phrase.words.count
            guard n >= bestLength, n <= input.count else { continue }
            var start = input.count - n
            while start >= 0 {
                if n == bestLength && start <= bestStart { break }
                if (0..<n).allSatisfy({ wordMatches(input[start + $0], phrase.words[$0]) }) {
                    best = phrase.aisle
                    bestLength = n
                    bestStart = start
                    break
                }
                start -= 1
            }
        }
        return best ?? .other
    }

    /// The aisle of a derived line: `.other` unless some ingredient behind it
    /// had a parsed item; `.canned` when any had a can or jar unit; otherwise
    /// the line's key through `aisle(for:)`. What `ShoppingList.build` stamps.
    public static func aisle(forKey key: String, ingredients: [RecipeIngredient]) -> ShoppingAisle {
        let parsed = ingredients.filter { $0.item != nil }
        if parsed.isEmpty { return .other }
        if parsed.contains(where: { isCannedUnit($0.unit) }) { return .canned }
        return aisle(for: key)
    }

    /// What an added line's text reads as.
    public struct AddedItem: Equatable, Sendable {
        public var item: String
        public var unit: String?

        public init(item: String, unit: String?) {
            self.item = item
            self.unit = unit
        }
    }

    /// What an added line's text reads as, or nil. First `IngredientParser`
    /// on the whole text ("2 lemons"); then the shape Add ingredients writes,
    /// "Name, amounts" (`ShoppingList.addedItemText`, "Chicken thigh, 600 g"):
    /// the text before the first comma, trimmed of spaces, when the parser
    /// reads a quantity from the rest put in front of it ("600 g Chicken
    /// thigh"); the unit is the one that parse finds. Without the second step
    /// every line Add ingredients writes would be Other, because the parser
    /// reads a quantity only at the start of a line.
    public static func addedItem(_ text: String) -> AddedItem? {
        let whole = IngredientParser.parse(text, sortOrder: 0)
        if let item = whole.item { return AddedItem(item: item, unit: whole.unit) }
        guard let comma = text.firstIndex(of: ",") else { return nil }
        let name = text[..<comma].trimmingCharacters(in: [" "])
        guard !name.isEmpty else { return nil }
        let rest = String(text[text.index(after: comma)...])
        let turned = IngredientParser.parse(rest + " " + name, sortOrder: 0)
        guard turned.item != nil, turned.qty != nil else { return nil }
        return AddedItem(item: name, unit: turned.unit)
    }

    /// The aisle of an added line's text; `.other` when it reads as nothing.
    public static func aisle(forAddedText text: String) -> ShoppingAisle {
        guard let read = addedItem(text) else { return .other }
        return aisle(for: read.item, unit: read.unit)
    }

    /// Items under their aisles, in display order, each aisle keeping its
    /// items in their incoming order. An aisle with nothing in it is left out.
    public static func grouped<Item>(_ items: [Item],
                                     by aisleOf: (Item) -> ShoppingAisle) -> [(aisle: ShoppingAisle, items: [Item])] {
        var buckets: [ShoppingAisle: [Item]] = [:]
        for item in items { buckets[aisleOf(item), default: []].append(item) }
        return allCases.compactMap { aisle in
            guard let items = buckets[aisle], !items.isEmpty else { return nil }
            return (aisle: aisle, items: items)
        }
    }

    /// Shopping lines under their aisles, by each line's own `aisle`.
    public static func grouped(_ lines: [ShoppingListLine]) -> [(aisle: ShoppingAisle, lines: [ShoppingListLine])] {
        grouped(lines, by: { $0.aisle }).map { (aisle: $0.aisle, lines: $0.items) }
    }

    // MARK: - Matching

    /// NFC, lowercased, split on anything not a letter (L*) or digit (N*), by
    /// Unicode scalar, as JavaScript's `/[^\p{L}\p{N}]+/u` splits.
    static func words(_ name: String) -> [String] {
        var out: [String] = []
        var current = String.UnicodeScalarView()
        for scalar in name.precomposedStringWithCanonicalMapping.lowercased().unicodeScalars {
            if isWordScalar(scalar) {
                current.append(scalar)
            } else if !current.isEmpty {
                out.append(String(current))
                current = String.UnicodeScalarView()
            }
        }
        if !current.isEmpty { out.append(String(current)) }
        return out
    }

    private static func isWordScalar(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .decimalNumber, .letterNumber, .otherNumber:
            return true
        default:
            return false
        }
    }

    /// Equal, or equal less a trailing "s" or "es", by scalar (never by
    /// Swift's canonical equivalence), so it agrees with the other builds.
    private static func wordMatches(_ input: [Unicode.Scalar], _ word: [Unicode.Scalar]) -> Bool {
        if input == word { return true }
        if input.count == word.count + 1, input.last == "s", Array(input.dropLast()) == word { return true }
        return input.count == word.count + 2 && Array(input.suffix(2)) == ["e", "s"]
            && Array(input.dropLast(2)) == word
    }

    private static let phrases: [(words: [[Unicode.Scalar]], aisle: ShoppingAisle)] =
        table.map { (words: $0.key.split(separator: " ").map { Array($0.unicodeScalars) }, aisle: $0.value) }

    /// One phrase an entry: words in their base form, lowercase, NFC, one space
    /// between. A phrase only an irregular plural reaches ("berries") is written
    /// out. `cook/web/aisles.js`'s table, entry for entry.
    static let table: [String: ShoppingAisle] = [
        // Produce
        "apple": .produce,
        "apricot": .produce,
        "artichoke": .produce,
        "arugula": .produce,
        "asparagus": .produce,
        "aubergine": .produce,
        "avocado": .produce,
        "banana": .produce,
        "basil": .produce,
        "bean sprout": .produce,
        "beet": .produce,
        "beetroot": .produce,
        "bell pepper": .produce,
        "berries": .produce,
        "berry": .produce,
        "blackberries": .produce,
        "blackberry": .produce,
        "blueberries": .produce,
        "blueberry": .produce,
        "bok choy": .produce,
        "broccoli": .produce,
        "broccolini": .produce,
        "cabbage": .produce,
        "cantaloupe": .produce,
        "capsicum": .produce,
        "carrot": .produce,
        "cauliflower": .produce,
        "cauliflower rice": .produce,
        "celery": .produce,
        "chard": .produce,
        "cherries": .produce,
        "cherry": .produce,
        "chile": .produce,
        "chili": .produce,
        "chilli": .produce,
        "chive": .produce,
        "chives": .produce,
        "cilantro": .produce,
        "collard": .produce,
        "corn": .produce,
        "courgette": .produce,
        "cranberries": .produce,
        "cranberry": .produce,
        "cucumber": .produce,
        "dill": .produce,
        "eggplant": .produce,
        "endive": .produce,
        "fennel": .produce,
        "fig": .produce,
        "fresh herb": .produce,
        "fresh oregano": .produce,
        "fresh rosemary": .produce,
        "fresh sage": .produce,
        "fresh thyme": .produce,
        "fruit": .produce,
        "garlic": .produce,
        "garlic clove": .produce,
        "ginger": .produce,
        "grape": .produce,
        "grapefruit": .produce,
        "green bean": .produce,
        "green pepper": .produce,
        "habanero": .produce,
        "jalapeno": .produce,
        "jalapeño": .produce,
        "kale": .produce,
        "kiwi": .produce,
        "leek": .produce,
        "lemon": .produce,
        "lemon juice": .produce,
        "lemongrass": .produce,
        "lettuce": .produce,
        "lime": .produce,
        "lime juice": .produce,
        "mango": .produce,
        "melon": .produce,
        "mint": .produce,
        "mushroom": .produce,
        "mustard green": .produce,
        "nectarine": .produce,
        "okra": .produce,
        "onion": .produce,
        "orange": .produce,
        "papaya": .produce,
        "parsley": .produce,
        "parsnip": .produce,
        "pea": .produce,
        "peach": .produce,
        "pear": .produce,
        "pineapple": .produce,
        "plantain": .produce,
        "plum": .produce,
        "poblano": .produce,
        "pomegranate": .produce,
        "potato": .produce,
        "pumpkin": .produce,
        "radish": .produce,
        "raspberries": .produce,
        "raspberry": .produce,
        "red pepper": .produce,
        "romaine": .produce,
        "salad": .produce,
        "scallion": .produce,
        "serrano": .produce,
        "shallot": .produce,
        "snap pea": .produce,
        "snow pea": .produce,
        "spinach": .produce,
        "sprout": .produce,
        "squash": .produce,
        "strawberries": .produce,
        "strawberry": .produce,
        "tomato": .produce,
        "turnip": .produce,
        "vegetable": .produce,
        "watercress": .produce,
        "watermelon": .produce,
        "yam": .produce,
        "yellow pepper": .produce,
        "zucchini": .produce,
        // Meat & seafood
        "bacon": .meat,
        "beef": .meat,
        "bratwurst": .meat,
        "brisket": .meat,
        "calamari": .meat,
        "chicken": .meat,
        "chorizo": .meat,
        "clam": .meat,
        "cod": .meat,
        "crab": .meat,
        "duck": .meat,
        "fish": .meat,
        "haddock": .meat,
        "halibut": .meat,
        "ham": .meat,
        "kielbasa": .meat,
        "lamb": .meat,
        "lobster": .meat,
        "meatball": .meat,
        "mince": .meat,
        "mussel": .meat,
        "mutton": .meat,
        "octopus": .meat,
        "oyster": .meat,
        "pancetta": .meat,
        "pepperoni": .meat,
        "pork": .meat,
        "prawn": .meat,
        "prosciutto": .meat,
        "salami": .meat,
        "salmon": .meat,
        "sausage": .meat,
        "scallop": .meat,
        "shrimp": .meat,
        "sirloin": .meat,
        "snapper": .meat,
        "squid": .meat,
        "steak": .meat,
        "swordfish": .meat,
        "tilapia": .meat,
        "trout": .meat,
        "tuna steak": .meat,
        "turkey": .meat,
        "veal": .meat,
        "venison": .meat,
        // Dairy & eggs
        "brie": .dairy,
        "butter": .dairy,
        "buttermilk": .dairy,
        "cheddar": .dairy,
        "cheese": .dairy,
        "cream": .dairy,
        "creamer": .dairy,
        "creme fraiche": .dairy,
        "crème fraîche": .dairy,
        "egg": .dairy,
        "feta": .dairy,
        "gouda": .dairy,
        "gruyere": .dairy,
        "gruyère": .dairy,
        "half and half": .dairy,
        "halloumi": .dairy,
        "kefir": .dairy,
        "margarine": .dairy,
        "mascarpone": .dairy,
        "milk": .dairy,
        "mozzarella": .dairy,
        "parmesan": .dairy,
        "parmigiano": .dairy,
        "pecorino": .dairy,
        "provolone": .dairy,
        "ricotta": .dairy,
        "yoghurt": .dairy,
        "yogurt": .dairy,
        // Bakery
        "bagel": .bakery,
        "baguette": .bakery,
        "bread": .bakery,
        "bread roll": .bakery,
        "brioche": .bakery,
        "bun": .bakery,
        "ciabatta": .bakery,
        "croissant": .bakery,
        "dinner roll": .bakery,
        "flatbread": .bakery,
        "focaccia": .bakery,
        "muffin": .bakery,
        "naan": .bakery,
        "pita": .bakery,
        "sourdough": .bakery,
        "tortilla": .bakery,
        // Frozen
        "edamame": .frozen,
        "filo": .frozen,
        "frozen": .frozen,
        "frozen berries": .frozen,
        "frozen berry": .frozen,
        "frozen blueberries": .frozen,
        "frozen blueberry": .frozen,
        "frozen broccoli": .frozen,
        "frozen cauliflower rice": .frozen,
        "frozen chicken": .frozen,
        "frozen corn": .frozen,
        "frozen fish": .frozen,
        "frozen fruit": .frozen,
        "frozen mango": .frozen,
        "frozen mixed vegetable": .frozen,
        "frozen pea": .frozen,
        "frozen raspberries": .frozen,
        "frozen shrimp": .frozen,
        "frozen spinach": .frozen,
        "frozen strawberries": .frozen,
        "frozen strawberry": .frozen,
        "frozen vegetable": .frozen,
        "frozen yogurt": .frozen,
        "gelato": .frozen,
        "ice": .frozen,
        "ice cream": .frozen,
        "phyllo": .frozen,
        "popsicle": .frozen,
        "puff pastry": .frozen,
        "sorbet": .frozen,
        // Canned & jarred
        "adobo": .canned,
        "anchovies": .canned,
        "anchovy": .canned,
        "apple sauce": .canned,
        "applesauce": .canned,
        "artichoke heart": .canned,
        "baked bean": .canned,
        "bamboo shoot": .canned,
        "black bean": .canned,
        "broth": .canned,
        "butter bean": .canned,
        "can diced tomato": .canned,
        "can tomato": .canned,
        "canned": .canned,
        "canned chicken": .canned,
        "canned corn": .canned,
        "canned diced tomato": .canned,
        "canned fruit": .canned,
        "canned green bean": .canned,
        "canned mushroom": .canned,
        "canned pea": .canned,
        "canned peach": .canned,
        "canned pear": .canned,
        "canned pineapple": .canned,
        "canned pumpkin": .canned,
        "canned salmon": .canned,
        "canned tomato": .canned,
        "cannellini bean": .canned,
        "caper": .canned,
        "chickpea": .canned,
        "chili bean": .canned,
        "coconut cream": .canned,
        "coconut milk": .canned,
        "condensed milk": .canned,
        "cranberry sauce": .canned,
        "crushed tomato": .canned,
        "evaporated milk": .canned,
        "fire roasted tomato": .canned,
        "garbanzo bean": .canned,
        "jarred": .canned,
        "kidney bean": .canned,
        "marinara": .canned,
        "marinara sauce": .canned,
        "navy bean": .canned,
        "olive": .canned,
        "passata": .canned,
        "pasta sauce": .canned,
        "pickle": .canned,
        "pinto bean": .canned,
        "pumpkin puree": .canned,
        "refried bean": .canned,
        "roasted red pepper": .canned,
        "salsa": .canned,
        "sardine": .canned,
        "sauerkraut": .canned,
        "soup": .canned,
        "stock": .canned,
        "sun dried tomato": .canned,
        "tinned": .canned,
        "tinned tomato": .canned,
        "tomato paste": .canned,
        "tomato puree": .canned,
        "tomato sauce": .canned,
        "water chestnut": .canned,
        "white bean": .canned,
        // Pantry
        "agave": .pantry,
        "almond": .pantry,
        "almond butter": .pantry,
        "apple butter": .pantry,
        "baking powder": .pantry,
        "baking soda": .pantry,
        "barley": .pantry,
        "bouillon": .pantry,
        "bread crumb": .pantry,
        "breadcrumb": .pantry,
        "bulgur": .pantry,
        "cashew": .pantry,
        "cashew butter": .pantry,
        "cereal": .pantry,
        "chip": .pantry,
        "chocolate": .pantry,
        "cocoa": .pantry,
        "cocoa butter": .pantry,
        "coconut flake": .pantry,
        "cookie": .pantry,
        "cooking spray": .pantry,
        "cooking wine": .pantry,
        "corn flake": .pantry,
        "corn starch": .pantry,
        "cornflakes": .pantry,
        "cornmeal": .pantry,
        "cornstarch": .pantry,
        "couscous": .pantry,
        "cracker": .pantry,
        "cream of tartar": .pantry,
        "curry paste": .pantry,
        "desiccated coconut": .pantry,
        "dressing": .pantry,
        "dried": .pantry,
        "dried apricot": .pantry,
        "dried bean": .pantry,
        "dried cherries": .pantry,
        "dried cranberries": .pantry,
        "dried cranberry": .pantry,
        "dried fruit": .pantry,
        "dried mango": .pantry,
        "dried mushroom": .pantry,
        "dry bean": .pantry,
        "farro": .pantry,
        "fettuccine": .pantry,
        "flaxseed": .pantry,
        "flour": .pantry,
        "fusilli": .pantry,
        "gelatin": .pantry,
        "granola": .pantry,
        "grits": .pantry,
        "hazelnut": .pantry,
        "hoisin": .pantry,
        "honey": .pantry,
        "jam": .pantry,
        "jelly": .pantry,
        "jerky": .pantry,
        "ketchup": .pantry,
        "lentil": .pantry,
        "linguine": .pantry,
        "macadamia": .pantry,
        "macaroni": .pantry,
        "marshmallow": .pantry,
        "mayo": .pantry,
        "mayonnaise": .pantry,
        "milk powder": .pantry,
        "mirin": .pantry,
        "molasses": .pantry,
        "mustard": .pantry,
        "noodle": .pantry,
        "nut": .pantry,
        "nut butter": .pantry,
        "oat": .pantry,
        "oatmeal": .pantry,
        "oil": .pantry,
        "olive oil": .pantry,
        "orzo": .pantry,
        "panko": .pantry,
        "pasta": .pantry,
        "peanut": .pantry,
        "peanut butter": .pantry,
        "pecan": .pantry,
        "pectin": .pantry,
        "penne": .pantry,
        "pistachio": .pantry,
        "polenta": .pantry,
        "popcorn": .pantry,
        "powdered milk": .pantry,
        "pretzel": .pantry,
        "protein powder": .pantry,
        "prune": .pantry,
        "quinoa": .pantry,
        "raisin": .pantry,
        "ramen": .pantry,
        "rice": .pantry,
        "rice wine": .pantry,
        "rigatoni": .pantry,
        "sauce": .pantry,
        "seed": .pantry,
        "sesame": .pantry,
        "shortening": .pantry,
        "shredded coconut": .pantry,
        "soba": .pantry,
        "spaghetti": .pantry,
        "split pea": .pantry,
        "sriracha": .pantry,
        "starch": .pantry,
        "stevia": .pantry,
        "stock cube": .pantry,
        "sugar": .pantry,
        "syrup": .pantry,
        "tahini": .pantry,
        "tamari": .pantry,
        "udon": .pantry,
        "vanilla": .pantry,
        "vinegar": .pantry,
        "walnut": .pantry,
        "worcestershire": .pantry,
        "yeast": .pantry,
        // Spices
        "allspice": .spices,
        "anise": .spices,
        "bay leaf": .spices,
        "bay leaves": .spices,
        "black pepper": .spices,
        "caraway seed": .spices,
        "cardamom": .spices,
        "cayenne": .spices,
        "celery seed": .spices,
        "chile powder": .spices,
        "chili flake": .spices,
        "chili powder": .spices,
        "chipotle powder": .spices,
        "cinnamon": .spices,
        "clove": .spices,
        "coriander seed": .spices,
        "crushed red pepper": .spices,
        "cumin": .spices,
        "cumin seed": .spices,
        "curry powder": .spices,
        "dried basil": .spices,
        "dried chile": .spices,
        "dried chili": .spices,
        "dried dill": .spices,
        "dried herb": .spices,
        "dried mint": .spices,
        "dried parsley": .spices,
        "dry mustard": .spices,
        "fennel seed": .spices,
        "garam masala": .spices,
        "garlic powder": .spices,
        "ground coriander": .spices,
        "ground ginger": .spices,
        "herbes de provence": .spices,
        "lemon pepper": .spices,
        "mustard powder": .spices,
        "mustard seed": .spices,
        "nutmeg": .spices,
        "onion powder": .spices,
        "oregano": .spices,
        "paprika": .spices,
        "pepper flake": .spices,
        "peppercorn": .spices,
        "red pepper flake": .spices,
        "rosemary": .spices,
        "saffron": .spices,
        "sage": .spices,
        "salt": .spices,
        "seasoning": .spices,
        "spice": .spices,
        "sumac": .spices,
        "thyme": .spices,
        "turmeric": .spices,
        "white pepper": .spices,
        "za atar": .spices,
        // Drinks
        "beer": .drinks,
        "bourbon": .drinks,
        "cider": .drinks,
        "coconut water": .drinks,
        "coffee": .drinks,
        "drink": .drinks,
        "espresso": .drinks,
        "gin": .drinks,
        "ginger ale": .drinks,
        "hot chocolate": .drinks,
        "juice": .drinks,
        "kombucha": .drinks,
        "lemonade": .drinks,
        "mineral water": .drinks,
        "rum": .drinks,
        "seltzer": .drinks,
        "soda": .drinks,
        "sparkling water": .drinks,
        "tea": .drinks,
        "tequila": .drinks,
        "tonic water": .drinks,
        "vermouth": .drinks,
        "vodka": .drinks,
        "whiskey": .drinks,
        "whisky": .drinks,
        "wine": .drinks,
    ]
}

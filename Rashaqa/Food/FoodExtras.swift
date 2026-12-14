import Foundation

/// A portion to pick in one tap: a plate size of a Kuwaiti dish, a number of restaurant items,
/// or servings of a recipe.
struct PortionSize: Codable, Hashable {
    /// "صغير", "وسط", "كبير"
    var name: String
    /// "صحن وسط", "4 حبات", "1 حبة"
    var detail: String
    var grams: Double

    enum CodingKeys: String, CodingKey { case name = "n", detail = "d", grams = "g" }
}

/// The values of one restaurant item as the chain publishes them.
struct ItemValues: Codable, Hashable {
    var kcal: Double
    var p: Double
    var c: Double
    var f: Double
}

/// A Kuwaiti dish with its plate sizes (Resources/kuwait.json, made by tools/gen_food_extra.py).
struct KuwaitiDish: Codable, Identifiable, Hashable {
    var food: Food
    var grp: String
    var grpName: String
    var sizes: [PortionSize]
    var src: String
    var id: String { food.id }
}

/// A restaurant meal (Resources/restaurants.json). All values are approximate.
struct RestaurantItem: Codable, Identifiable, Hashable {
    var food: Food
    var chain: String
    var chainEn: String
    var item: ItemValues
    var sizes: [PortionSize]
    var src: String
    var id: String { food.id }
}

struct RecipeIngredient: Codable, Hashable {
    var n: String
    var g: Double
}

/// A simple high-protein recipe (Resources/recipes.json). `food` is one serving as a food.
struct Recipe: Codable, Identifiable, Hashable {
    var food: Food
    var servings: Int
    var minutes: Int
    var per: ItemValues
    var ingredients: [RecipeIngredient]
    var steps: [String]
    var tags: [String]
    var src: String
    var id: String { food.id }

    var servingGrams: Double { food.unitG ?? 100 }
}

/// One of the extra foods, as the search and the pick sheet use it.
struct ExtraFood: Identifiable, Hashable {
    enum Kind: String { case kuwaiti, restaurant, recipe }

    let food: Food
    let kind: Kind
    /// The chain or the dish group.
    let group: String
    let sizes: [PortionSize]
    let source: String
    var id: String { food.id }

    /// The size picked first: the middle plate, one item, one serving.
    var defaultSize: Int { sizes.count >= 2 ? 1 : 0 }
}

/// The Kuwaiti dishes, restaurant meals and recipes that ship with the app. Loaded once.
final class FoodExtras {
    static let shared = FoodExtras()

    let dishes: [KuwaitiDish]
    let restaurants: [RestaurantItem]
    let recipes: [Recipe]
    let all: [ExtraFood]
    let byId: [String: ExtraFood]
    let dishNote: String
    let restaurantNote: String

    private struct DishFile: Decodable {
        let note: String?
        let dishes: [KuwaitiDish]
    }

    private struct RestaurantFile: Decodable {
        let note: String?
        let items: [RestaurantItem]
    }

    private struct RecipeFile: Decodable {
        let recipes: [Recipe]
    }

    private init() {
        let d: DishFile? = Defaults.load("kuwait")
        let r: RestaurantFile? = Defaults.load("restaurants")
        let rc: RecipeFile? = Defaults.load("recipes")
        dishes = d?.dishes ?? []
        restaurants = r?.items ?? []
        recipes = rc?.recipes ?? []
        dishNote = d?.note ?? ""
        restaurantNote = r?.note ?? ""

        var list: [ExtraFood] = []
        for x in dishes {
            list.append(ExtraFood(food: x.food, kind: .kuwaiti, group: x.grpName, sizes: x.sizes, source: x.src))
        }
        for x in restaurants {
            list.append(ExtraFood(food: x.food, kind: .restaurant, group: x.chain, sizes: x.sizes, source: x.src))
        }
        for x in recipes {
            let g = x.servingGrams
            let sizes = [
                PortionSize(name: "نصف", detail: "نصف حصة", grams: (g / 2).rounded()),
                PortionSize(name: "حصة", detail: "حصة واحدة", grams: g),
                PortionSize(name: "حصتان", detail: "حصتان", grams: g * 2),
            ]
            list.append(ExtraFood(food: x.food, kind: .recipe, group: "وصفات", sizes: sizes, source: x.src))
        }
        all = list
        byId = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    func food(_ id: String) -> Food? { byId[id]?.food }

    func recipe(_ id: String) -> Recipe? { recipes.first { $0.id == id } }

    /// Best matches first, using the same matching as the food search.
    func search(_ query: String) -> [ExtraFood] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let found = FoodDB.search(q, in: all.map { $0.food }, category: nil)
        return found.compactMap { byId[$0.id] }
    }

    /// Dishes in the order of their groups, each group once.
    var dishGroups: [DishGroup] {
        var order: [String] = []
        var map: [String: [KuwaitiDish]] = [:]
        for d in dishes {
            if map[d.grpName] == nil { order.append(d.grpName) }
            map[d.grpName, default: []].append(d)
        }
        return order.map { DishGroup(name: $0, dishes: map[$0] ?? []) }
    }

    /// Restaurant items by chain, in the order of the file.
    var chains: [ChainGroup] {
        var order: [String] = []
        var map: [String: [RestaurantItem]] = [:]
        for r in restaurants {
            if map[r.chain] == nil { order.append(r.chain) }
            map[r.chain, default: []].append(r)
        }
        return order.map { ChainGroup(name: $0, items: map[$0] ?? []) }
    }
}

struct DishGroup: Identifiable {
    let name: String
    let dishes: [KuwaitiDish]
    var id: String { name }
}

struct ChainGroup: Identifiable {
    let name: String
    let items: [RestaurantItem]
    var id: String { name }
}

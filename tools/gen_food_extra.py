#!/usr/bin/env python3
"""Makes the extra food data of the Food section (Rashaqa/Food/FoodExtras.swift):

  Rashaqa/Resources/kuwait.json       Kuwaiti home dishes with three plate sizes
  Rashaqa/Resources/restaurants.json  meals of restaurant chains popular in Kuwait
  Rashaqa/Resources/recipes.json      simple high-protein recipes

Every entry carries a "food" object in the app's Food format (short keys, values per 100 g, or
per 100 ml for drinks) so the app reads it like any other food.

Kuwaiti dishes: there is no complete public composition table for home-cooked Kuwaiti dishes, so
each dish is computed from a typical home recipe (cooked weights) and the composition of its
ingredients from USDA FoodData Central (SR Legacy). They are typical values: the oil, the
meat cut and the rice-to-meat ratio change them from one kitchen to another.

Restaurants: values from the chains' published nutrition information (the Gulf menu where it is
published, else the US or UK menu of the same item). Menus and recipes change and differ between
countries, so every item is marked as approximate ("est"). The source is kept per item.

Recipes: per-serving values computed here from the grams of each ingredient (USDA values).

Run: python3 tools/gen_food_extra.py
"""
import json
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "Rashaqa", "Resources")

USDA = "USDA FoodData Central (SR Legacy) ingredient values"

# Ingredient composition per 100 g: kcal, protein, carbs, fat (USDA FoodData Central, SR Legacy).
ING = {
    "rice_cooked": (130, 2.7, 28.2, 0.3),        # rice, white, long-grain, cooked
    "chicken_skin_roasted": (239, 27.3, 0, 13.6),  # broiler, meat and skin, roasted
    "chicken_breast_cooked": (165, 31.0, 0, 3.6),  # breast, meat only, roasted
    "chicken_breast_raw": (120, 22.5, 0, 2.6),
    "lamb_cooked": (258, 25.6, 0, 16.5),          # lamb leg, lean and fat, roasted
    "beef_ground_90_raw": (176, 20.0, 0, 10.0),
    "grouper_cooked": (118, 24.8, 0, 1.3),        # hamour
    "pompano_cooked": (211, 23.7, 0, 12.1),       # zubaidi
    "shrimp_cooked": (99, 24.0, 0.2, 0.3),
    "oil": (884, 0, 0, 100),
    "ghee": (876, 0.3, 0, 99.5),
    "onion": (40, 1.1, 9.3, 0.1),
    "tomato": (18, 0.9, 3.9, 0.2),
    "tomato_paste": (82, 4.3, 18.9, 0.5),
    "potato_boiled": (87, 1.9, 20.1, 0.1),
    "squash_cooked": (20, 0.9, 4.3, 0.3),
    "carrot": (41, 0.9, 9.6, 0.2),
    "bulgur_cooked": (83, 3.1, 18.6, 0.2),        # also crushed/whole wheat, cooked
    "flour": (364, 10.3, 76.3, 1.0),
    "rice_flour": (366, 6.0, 80.1, 1.4),
    "pasta_cooked": (158, 5.8, 30.9, 0.9),        # vermicelli, cooked
    "sugar": (387, 0, 100, 0),
    "egg": (143, 12.6, 0.7, 9.5),
    "egg_white": (52, 10.9, 0.7, 0.2),
    "milk_whole": (61, 3.2, 4.8, 3.3),
    "milk_low": (42, 3.4, 5.0, 1.0),
    "laban": (61, 3.5, 4.7, 3.3),
    "greek_yogurt": (59, 10.2, 3.6, 0.4),
    "cornstarch": (381, 0.3, 91.3, 0.1),
    "dates": (277, 1.8, 75.0, 0.2),
    "pita": (275, 9.1, 55.7, 1.2),
    "lentils_cooked": (116, 9.0, 20.1, 0.4),
    "lentils_raw": (352, 24.6, 63.4, 1.1),
    "chickpeas_cooked": (164, 8.9, 27.4, 2.6),
    "mung_cooked": (105, 7.0, 19.2, 0.4),
    "tuna_water": (116, 25.5, 0, 0.8),
    "oats": (379, 13.2, 67.7, 6.5),
    "cottage": (81, 10.5, 4.8, 2.3),
    "mozzarella_light": (254, 24.3, 2.8, 15.9),
    "feta": (264, 14.2, 4.1, 21.3),
    "whey": (400, 80.0, 8.0, 6.0),                 # typical whey protein powder label
    "banana": (89, 1.1, 22.8, 0.3),
    "berries": (57, 0.7, 14.5, 0.3),
    "peanut_butter": (588, 25.1, 20.0, 50.4),
    "honey": (304, 0.3, 82.4, 0),
    "almonds": (579, 21.2, 21.6, 49.9),
    "spinach": (23, 2.9, 3.6, 0.4),
    "bell_pepper": (26, 1.0, 6.0, 0.3),
    "tortilla_ww": (306, 9.4, 46.0, 8.0),
    "salmon_raw": (208, 20.4, 0, 13.4),
    "sweet_potato_raw": (86, 1.6, 20.1, 0.1),
    "broccoli": (34, 2.8, 6.6, 0.4),
    "quinoa_cooked": (120, 4.4, 21.3, 1.9),
    "lettuce": (15, 1.4, 2.9, 0.2),
    "cucumber": (15, 0.7, 3.6, 0.1),
    "lemon": (22, 0.4, 6.9, 0.2),
    "garlic": (149, 6.4, 33.1, 0.5),
    "parsley": (36, 3.0, 6.3, 0.8),
    "bread_ww": (247, 13.0, 41.0, 3.4),
    "sago_dry": (358, 0.2, 88.7, 0.02),
    "water": (0, 0, 0, 0),
}


def mix(parts, total=None):
    """Values per 100 g of a mix of (ingredient, grams); `total` is the cooked weight when water is lost."""
    k = p = c = f = 0.0
    weight = 0.0
    for name, g in parts:
        v = ING[name]
        k += v[0] * g / 100
        p += v[1] * g / 100
        c += v[2] * g / 100
        f += v[3] * g / 100
        weight += g
    w = total or weight
    return {"k": round(k / w * 100), "p": round(p / w * 100, 1),
            "cb": round(c / w * 100, 1), "f": round(f / w * 100, 1)}


def plates(s, m, l, unit="صحن"):
    return [
        {"n": "صغير", "d": f"{unit} صغير", "g": s},
        {"n": "وسط", "d": f"{unit} وسط", "g": m},
        {"n": "كبير", "d": f"{unit} كبير", "g": l},
    ]


def pieces(unit_g, counts=(2, 4, 6), word="حبة", words="حبات"):
    names = ("صغير", "وسط", "كبير")
    out = []
    for n, c in zip(names, counts):
        if c == 1:
            label = word
        elif c == 2:
            label = "حبتان"
        else:
            label = f"{c} {words if 3 <= c <= 10 else word}"
        out.append({"n": n, "d": label, "g": unit_g * c, "piece": unit_g})
    return out


# --- Kuwaiti dishes -------------------------------------------------------------------------
# (id, name, english, group, synonyms, parts, cooked total or None, sizes)
DISHES = [
    ("kw-machboos-chicken", "مچبوس دجاج", "Chicken machboos", "rice", "مجبوس مكبوس عيش دجاج رز",
     [("rice_cooked", 600), ("chicken_skin_roasted", 300), ("onion", 60), ("tomato", 60), ("oil", 25)], None,
     plates(250, 350, 500)),
    ("kw-machboos-lamb", "مچبوس لحم", "Lamb machboos", "rice", "مجبوس مكبوس عيش لحم رز",
     [("rice_cooked", 600), ("lamb_cooked", 280), ("onion", 60), ("tomato", 60), ("oil", 15), ("ghee", 10)], None,
     plates(250, 350, 500)),
    ("kw-machboos-fish", "مچبوس سمك (هامور)", "Fish machboos (hamour)", "rice", "مجبوس مكبوس سمك هامور رز",
     [("rice_cooked", 600), ("grouper_cooked", 280), ("onion", 60), ("tomato", 60), ("oil", 30)], None,
     plates(250, 350, 500)),
    ("kw-mutabbaq-zubaidi", "مطبق زبيدي", "Mutabbaq zubaidi", "rice", "مطبق سمك زبيدي رز",
     [("rice_cooked", 600), ("pompano_cooked", 300), ("onion", 40), ("oil", 35)], None,
     plates(250, 350, 500)),
    ("kw-murabyan", "مربين (عيش روبيان)", "Murabyan (shrimp rice)", "rice", "روبيان ربيان مربيان رز",
     [("rice_cooked", 600), ("shrimp_cooked", 250), ("onion", 60), ("tomato", 60), ("oil", 25)], None,
     plates(250, 350, 500)),
    ("kw-mumawwash", "عيش مموش", "Mumawwash rice", "rice", "مموش ماش رز",
     [("rice_cooked", 500), ("mung_cooked", 200), ("shrimp_cooked", 60), ("onion", 60), ("oil", 25)], None,
     plates(200, 300, 450)),
    ("kw-rice-maraq", "عيش ومرق لحم", "Rice with meat stew", "rice", "عيش مرق رز صالونة",
     [("rice_cooked", 300), ("lamb_cooked", 120), ("potato_boiled", 80), ("tomato", 80), ("carrot", 50),
      ("oil", 10), ("water", 200)], None,
     plates(300, 400, 550)),
    ("kw-jareesh", "جريش", "Jareesh", "grain", "جريش لبن دجاج",
     [("bulgur_cooked", 600), ("chicken_breast_cooked", 120), ("onion", 60), ("oil", 25), ("laban", 150),
      ("tomato", 50)], None,
     plates(200, 300, 450)),
    ("kw-harees", "هريس", "Harees", "grain", "هريس قمح دجاج لحم",
     [("bulgur_cooked", 600), ("chicken_breast_cooked", 200), ("ghee", 20)], None,
     plates(200, 300, 450)),
    ("kw-margoog", "مرقوق", "Margoog", "stew", "مرقوق عجين لحم خضار",
     [("flour", 200), ("lamb_cooked", 200), ("squash_cooked", 200), ("potato_boiled", 150), ("carrot", 100),
      ("tomato", 150), ("tomato_paste", 30), ("onion", 80), ("oil", 20), ("water", 600)], None,
     plates(250, 350, 500)),
    ("kw-tashreeb-lamb", "تشريب لحم", "Tashreeb (lamb)", "stew", "تشريب ثريد خبز مرق لحم",
     [("pita", 200), ("lamb_cooked", 200), ("potato_boiled", 150), ("squash_cooked", 150), ("tomato", 150),
      ("onion", 80), ("tomato_paste", 30), ("oil", 20), ("water", 400)], None,
     plates(250, 350, 500)),
    ("kw-tashreeb-chicken", "تشريب دجاج", "Tashreeb (chicken)", "stew", "تشريب ثريد خبز مرق دجاج",
     [("pita", 200), ("chicken_skin_roasted", 220), ("potato_boiled", 150), ("squash_cooked", 150),
      ("tomato", 150), ("onion", 80), ("tomato_paste", 30), ("oil", 15), ("water", 400)], None,
     plates(250, 350, 500)),
    ("kw-saloona-chicken", "صالونة دجاج", "Chicken saloona", "stew", "صالونه مرق دجاج",
     [("chicken_skin_roasted", 250), ("potato_boiled", 200), ("squash_cooked", 150), ("carrot", 100),
      ("tomato", 200), ("tomato_paste", 30), ("onion", 80), ("oil", 20), ("water", 500)], None,
     plates(200, 300, 450)),
    ("kw-saloona-veg", "صالونة خضار", "Vegetable saloona", "stew", "صالونه مرق خضار",
     [("potato_boiled", 250), ("squash_cooked", 250), ("carrot", 150), ("tomato", 250), ("tomato_paste", 30),
      ("onion", 80), ("oil", 20), ("water", 400)], None,
     plates(200, 300, 450)),
    ("kw-daal", "دال (عدس) بالطماط", "Kuwaiti daal", "stew", "دال عدس مرق",
     [("lentils_cooked", 400), ("tomato", 100), ("onion", 60), ("oil", 15), ("water", 100)], None,
     plates(150, 250, 350)),
    ("kw-balaleet", "بلاليط", "Balaleet", "breakfast", "بلاليط شعيرية بيض",
     [("pasta_cooked", 300), ("sugar", 40), ("ghee", 15), ("egg", 100), ("oil", 5)], None,
     plates(150, 200, 300)),
    ("kw-kabab", "كباب كويتي (مقلي)", "Kuwaiti kabab (fried)", "fried", "كباب لحم مقلي رمضان",
     [("beef_ground_90_raw", 400), ("onion", 100), ("flour", 40), ("egg", 50), ("oil", 40)], 520,
     pieces(40, (3, 5, 8))),
    ("kw-sambousa-meat", "سمبوسة لحم (مقلية)", "Meat sambousa (fried)", "fried", "سمبوسه لحم رمضان",
     [("flour", 80), ("water", 40), ("beef_ground_90_raw", 150), ("onion", 50), ("oil", 40)], 330,
     pieces(35, (2, 4, 6))),
    ("kw-sambousa-cheese", "سمبوسة جبن (مقلية)", "Cheese sambousa (fried)", "fried", "سمبوسه جبن رمضان",
     [("flour", 80), ("water", 40), ("feta", 150), ("oil", 40)], 300,
     pieces(30, (2, 4, 6))),
    ("kw-grilled-hamour", "هامور مشوي", "Grilled hamour", "fish", "سمك هامور مشوي",
     [("grouper_cooked", 100), ("oil", 3)], None,
     [{"n": "صغير", "d": "قطعة صغيرة", "g": 120}, {"n": "وسط", "d": "قطعة وسط", "g": 180},
      {"n": "كبير", "d": "قطعة كبيرة", "g": 250}]),
    ("kw-fried-zubaidi", "زبيدي مقلي", "Fried zubaidi", "fish", "سمك زبيدي مقلي",
     [("pompano_cooked", 100), ("oil", 8), ("flour", 5)], None,
     [{"n": "صغير", "d": "سمكة صغيرة", "g": 120}, {"n": "وسط", "d": "سمكة وسط", "g": 180},
      {"n": "كبير", "d": "سمكة كبيرة", "g": 250}]),
    ("kw-luqaimat", "لقيمات", "Luqaimat", "sweet", "لقيمات عوامة دبس رمضان",
     [("flour", 250), ("water", 250), ("sugar", 10), ("oil", 80), ("sugar", 75), ("water", 45)], 560,
     pieces(15, (3, 6, 10))),
    ("kw-khanfaroosh", "خنفروش", "Khanfaroosh", "sweet", "خنفروش حلو",
     [("rice_flour", 150), ("flour", 100), ("egg", 150), ("sugar", 150), ("oil", 70)], 560,
     pieces(30, (1, 2, 4))),
    ("kw-muhallabia", "مهلبية", "Muhallabia", "sweet", "مهلبيه محلبية حلو",
     [("milk_whole", 1000), ("cornstarch", 60), ("sugar", 100)], 1100,
     [{"n": "صغير", "d": "كوب صغير", "g": 120}, {"n": "وسط", "d": "كوب وسط", "g": 180},
      {"n": "كبير", "d": "كوب كبير", "g": 250}]),
    ("kw-gers-ogaili", "قرص عقيلي", "Gers ogaili", "sweet", "قرص عقيلي كيك",
     [("flour", 250), ("egg", 200), ("sugar", 200), ("oil", 120), ("milk_whole", 120)], 800,
     [{"n": "صغير", "d": "قطعة صغيرة", "g": 40}, {"n": "وسط", "d": "قطعة وسط", "g": 70},
      {"n": "كبير", "d": "قطعة كبيرة", "g": 100}]),
    ("kw-saqo", "ساقو", "Saqo (sago pudding)", "sweet", "ساقو ساغو حلو",
     [("sago_dry", 80), ("sugar", 100), ("water", 650), ("oil", 10)], 800,
     [{"n": "صغير", "d": "كوب صغير", "g": 120}, {"n": "وسط", "d": "كوب وسط", "g": 180},
      {"n": "كبير", "d": "كوب كبير", "g": 250}]),
    ("kw-bethith", "بثيث", "Bethith", "sweet", "بثيث تمر طحين",
     [("dates", 300), ("flour", 150), ("ghee", 60)], 500,
     [{"n": "صغير", "d": "ملعقتان كبيرتان", "g": 30}, {"n": "وسط", "d": "نصف كوب", "g": 60},
      {"n": "كبير", "d": "كوب", "g": 120}]),
]

GROUPS = {
    "rice": "أطباق العيش (الرز)",
    "grain": "الهريس والجريش",
    "stew": "المرق والتشريب",
    "breakfast": "الفطور",
    "fish": "السمك",
    "fried": "المقليات (رمضان والعزايم)",
    "sweet": "الحلويات",
}


def kuwait():
    out = []
    for did, name, en, grp, syn, parts, total, sizes in DISHES:
        v = mix(parts, total)
        mid = sizes[1]
        cat = "sweets" if grp == "sweet" else "dishes"
        unit, unit_g = (("حبة", mid["piece"]) if "piece" in mid else (mid["d"], mid["g"]))
        sizes = [{k: v2 for k, v2 in sz.items() if k != "piece"} for sz in sizes]
        food = {"id": did, "n": name, "e": en, "c": cat, **v,
                "u": unit, "g": unit_g, "s": syn, "x": True}
        out.append({
            "food": food,
            "grp": grp,
            "grpName": GROUPS[grp],
            "sizes": sizes,
            "src": "محسوبة من وصفة منزلية معتادة وقيم المكونات في " + USDA,
        })
    return {"note": "قيم تقريبية لكل 100 غ من الطبق كما يُؤكل؛ تختلف حسب الوصفة وكمية الزيت.", "dishes": out}


# --- Restaurants ----------------------------------------------------------------------------
MCD = "McDonald's nutrition (mcdonalds.com, US menu values)"
MCD_ME = "McDonald's Middle East nutrition (McArabia)"
KFC_UK = "KFC UK nutrition guide (kfc.co.uk/nutrition)"
KFC_US = "KFC US nutrition guide (kfc.com/nutrition)"
BK_UK = "Burger King UK nutrition (burgerking.co.uk)"
BK_US = "Burger King US nutrition (bk.com/nutrition-explorer)"
HARDEES = "Hardee's US nutrition values PDF (hardees.com)"
SBUX = "Starbucks US nutrition (starbucks.com/menu), grande 16 fl oz"
SBUX_ME = "Starbucks Middle East menu; estimated from a grande latte with sweetened condensed milk"
TIMS = "Tim Hortons nutrition guide (timhortons.ca)"
SUBWAY = "Subway US nutrition (subway.com), 6-inch on Italian/9-grain bread, standard vegetables"
SHAKE = "Shake Shack nutrition & allergen guide (shakeshack.com)"
FIVE = "Five Guys US nutrition & allergen guide (fiveguys.com)"
JR = "Johnny Rockets nutrition (johnnyrockets.com)"
PH = "Pizza Hut US nutrition (pizzahut.com), medium 12-inch, 1 of 8 slices"
DOM = "Domino's US nutrition (dominos.com), medium 12-inch hand tossed, 1 of 8 slices"
TEXAS = "Church's Texas Chicken US nutrition (churchs.com)"
NANDOS = "Nando's nutrition (nandos.co.uk / nandos.com)"
PFC = "P.F. Chang's menu nutritionals (pfchangs.com/nutrition)"

# (chain_ar, chain_en, id, name_ar, name_en, unit, grams_or_ml, kcal, p, c, f, liquid, source, synonyms)
REST = [
    ("ماكدونالدز", "McDonald's", "mcd-big-mac", "بيج ماك", "Big Mac", "حبة", 211, 550, 25, 45, 30, False, MCD, "بق ماك برجر"),
    ("ماكدونالدز", "McDonald's", "mcd-qpc", "كوارتر باوندر بالجبن", "Quarter Pounder with Cheese", "حبة", 202, 520, 30, 42, 26, False, MCD, "ربع باوند برجر"),
    ("ماكدونالدز", "McDonald's", "mcd-mcchicken", "ماك تشكن", "McChicken", "حبة", 143, 400, 14, 39, 21, False, MCD, "برجر دجاج"),
    ("ماكدونالدز", "McDonald's", "mcd-cheeseburger", "تشيز برجر", "Cheeseburger", "حبة", 114, 300, 15, 32, 13, False, MCD, "برجر جبن"),
    ("ماكدونالدز", "McDonald's", "mcd-mcarabia", "ماك عربية دجاج", "McArabia Chicken", "حبة", 250, 590, 26, 47, 33, False, MCD_ME, "ماك اريبيا عربي"),
    ("ماكدونالدز", "McDonald's", "mcd-nuggets-6", "ماك ناجتس 6 قطع", "Chicken McNuggets 6 pc", "علبة 6 قطع", 96, 250, 14, 15, 15, False, MCD, "ناقتس دجاج"),
    ("ماكدونالدز", "McDonald's", "mcd-filet-o-fish", "فيليه أو فيش", "Filet-O-Fish", "حبة", 142, 390, 16, 39, 19, False, MCD, "سمك برجر"),
    ("ماكدونالدز", "McDonald's", "mcd-fries-m", "بطاطس وسط", "Medium fries", "علبة وسط", 111, 320, 5, 43, 15, False, MCD, "فرايز"),
    ("ماكدونالدز", "McDonald's", "mcd-egg-mcmuffin", "إيغ ماك مافن", "Egg McMuffin", "حبة", 137, 310, 17, 30, 13, False, MCD, "بيض فطور مافن"),
    ("ماكدونالدز", "McDonald's", "mcd-mcflurry-oreo", "ماك فلوري أوريو", "McFlurry Oreo (regular)", "كوب", 285, 510, 12, 80, 16, False, MCD, "ايس كريم آيس"),
    ("كنتاكي", "KFC", "kfc-zinger", "زنجر برجر", "Zinger burger", "حبة", 200, 450, 26, 44, 19, False, KFC_UK, "زنقر برجر دجاج حار"),
    ("كنتاكي", "KFC", "kfc-twister", "تويستر", "Twister wrap", "حبة", 220, 500, 28, 45, 23, False, KFC_UK, "راب دجاج"),
    ("كنتاكي", "KFC", "kfc-breast", "قطعة صدر (أوريجينال)", "Original Recipe breast", "قطعة", 170, 390, 39, 11, 21, False, KFC_US, "دجاج مقلي صدر"),
    ("كنتاكي", "KFC", "kfc-thigh", "قطعة فخذ (أوريجينال)", "Original Recipe thigh", "قطعة", 115, 280, 19, 8, 19, False, KFC_US, "دجاج مقلي فخذ"),
    ("كنتاكي", "KFC", "kfc-popcorn", "بوب كورن تشكن (عادي)", "Popcorn chicken (regular)", "علبة", 100, 285, 18, 18, 16, False, KFC_UK, "دجاج بوبكورن"),
    ("كنتاكي", "KFC", "kfc-coleslaw", "كول سلو", "Coleslaw", "علبة صغيرة", 113, 170, 1, 14, 12, False, KFC_US, "سلطة ملفوف"),
    ("كنتاكي", "KFC", "kfc-fries", "بطاطس (عادي)", "Fries (regular)", "علبة", 100, 250, 3.5, 32, 12, False, KFC_UK, "فرايز"),
    ("برجر كنج", "Burger King", "bk-whopper", "وبر", "Whopper", "حبة", 287, 648, 31, 48, 36, False, BK_UK, "ووبر برجر"),
    ("برجر كنج", "Burger King", "bk-whopper-jr", "وبر جونيور", "Whopper Jr.", "حبة", 150, 330, 14, 28, 18, False, BK_US, "ووبر صغير"),
    ("برجر كنج", "Burger King", "bk-chicken-royale", "تشكن رويال", "Chicken Royale", "حبة", 217, 600, 22, 46, 36, False, BK_UK, "برجر دجاج"),
    ("برجر كنج", "Burger King", "bk-fries-m", "بطاطس وسط", "Medium fries", "علبة وسط", 116, 380, 4, 53, 17, False, BK_US, "فرايز"),
    ("هارديز", "Hardee's", "hardees-thickburger", "ثيك برجر أوريجينال", "Original Thickburger 1/3 lb", "حبة", 310, 820, 39, 56, 51, False, HARDEES, "ثك برجر"),
    ("هارديز", "Hardee's", "hardees-famous-star", "فيموس ستار بالجبن", "Famous Star with Cheese", "حبة", 255, 670, 29, 52, 38, False, HARDEES, "برجر"),
    ("ستاربكس", "Starbucks", "sbux-latte", "كافيه لاتيه (غراندي)", "Caffè Latte grande, 2% milk", "كوب غراندي", 473, 190, 13, 19, 7, True, SBUX, "لاتيه قهوة"),
    ("ستاربكس", "Starbucks", "sbux-cappuccino", "كابتشينو (غراندي)", "Cappuccino grande, 2% milk", "كوب غراندي", 473, 140, 10, 14, 5, True, SBUX, "قهوة"),
    ("ستاربكس", "Starbucks", "sbux-caramel-macchiato", "كراميل ماكياتو (غراندي)", "Caramel Macchiato grande", "كوب غراندي", 473, 250, 10, 35, 7, True, SBUX, "قهوة"),
    ("ستاربكس", "Starbucks", "sbux-mocha", "كافيه موكا (غراندي)", "Caffè Mocha grande, whipped cream", "كوب غراندي", 473, 370, 13, 43, 15, True, SBUX, "موكا قهوة شوكولاتة"),
    ("ستاربكس", "Starbucks", "sbux-caramel-frapp", "كراميل فرابتشينو (غراندي)", "Caramel Frappuccino grande", "كوب غراندي", 473, 380, 5, 54, 16, True, SBUX, "فراب بارد"),
    ("ستاربكس", "Starbucks", "sbux-spanish-latte", "سبانش لاتيه (غراندي)", "Spanish Latte grande", "كوب غراندي", 473, 300, 11, 40, 10, True, SBUX_ME, "اسبانش لاتيه قهوة"),
    ("ستاربكس", "Starbucks", "sbux-butter-croissant", "كرواسون بالزبدة", "Butter croissant", "حبة", 68, 260, 5, 28, 14, False, SBUX, "كرواسان"),
    ("ستاربكس", "Starbucks", "sbux-spinach-feta-wrap", "راب السبانخ والفيتا", "Spinach, Feta & Egg White Wrap", "حبة", 167, 290, 20, 34, 8, False, SBUX, "راب بياض البيض"),
    ("ستاربكس", "Starbucks", "sbux-banana-bread", "كيكة الموز والجوز", "Banana walnut & pecan loaf", "قطعة", 113, 420, 6, 52, 22, False, SBUX, "بنانا بريد"),
    ("ستاربكس", "Starbucks", "sbux-eggs-cheddar-box", "بوكس البيض والجبن (بروتين)", "Eggs & Cheddar Protein Box", "علبة", 230, 470, 23, 40, 24, False, SBUX, "بروتين بوكس"),
    ("تيم هورتنز", "Tim Hortons", "tims-iced-capp", "آيس كاب (وسط)", "Iced Capp medium, with cream", "كوب وسط", 473, 350, 4, 50, 15, True, TIMS, "ايس كاب بارد"),
    ("تيم هورتنز", "Tim Hortons", "tims-double-double", "قهوة دبل دبل (وسط)", "Original Blend double-double, medium", "كوب وسط", 414, 220, 4, 27, 11, True, TIMS, "قهوة كريمة سكر"),
    ("تيم هورتنز", "Tim Hortons", "tims-timbit", "تيمبتس (حبة)", "Timbit (1 piece)", "حبة", 17, 70, 1, 9, 3.5, False, TIMS, "دونات صغيرة"),
    ("تيم هورتنز", "Tim Hortons", "tims-boston-cream", "دونات بوسطن كريم", "Boston Cream donut", "حبة", 92, 250, 4, 37, 9, False, TIMS, "دونات"),
    ("صب واي", "Subway", "subway-turkey-6", "ساب ديك رومي (15 سم)", "Turkey breast 6-inch", "ساندويتش 15 سم", 220, 280, 18, 46, 3.5, False, SUBWAY, "ساندويتش تيركي"),
    ("صب واي", "Subway", "subway-chicken-6", "ساب دجاج مشوي (15 سم)", "Oven roasted chicken 6-inch", "ساندويتش 15 سم", 223, 320, 23, 46, 5, False, SUBWAY, "ساندويتش دجاج"),
    ("صب واي", "Subway", "subway-teriyaki-6", "ساب دجاج ترياكي (15 سم)", "Sweet onion chicken teriyaki 6-inch", "ساندويتش 15 سم", 270, 370, 25, 57, 4.5, False, SUBWAY, "ساندويتش ترياكي"),
    ("صب واي", "Subway", "subway-tuna-6", "ساب تونة (15 سم)", "Tuna 6-inch", "ساندويتش 15 سم", 238, 480, 20, 44, 25, False, SUBWAY, "ساندويتش تونه"),
    ("صب واي", "Subway", "subway-steak-6", "ساب ستيك وجبن (15 سم)", "Steak & cheese 6-inch", "ساندويتش 15 سم", 250, 380, 26, 48, 10, False, SUBWAY, "ساندويتش لحم"),
    ("صب واي", "Subway", "subway-veggie-6", "ساب خضار (15 سم)", "Veggie Delite 6-inch", "ساندويتش 15 سم", 162, 230, 9, 44, 2.5, False, SUBWAY, "ساندويتش خضار"),
    ("شيك شاك", "Shake Shack", "shake-shackburger", "شاك برجر (سنغل)", "ShackBurger single", "حبة", 190, 500, 29, 26, 30, False, SHAKE, "برجر"),
    ("شيك شاك", "Shake Shack", "shake-chicken", "تشكن شاك", "Chicken Shack", "حبة", 220, 550, 33, 34, 31, False, SHAKE, "برجر دجاج"),
    ("شيك شاك", "Shake Shack", "shake-fries", "بطاطس (عادي)", "Fries (regular)", "علبة", 155, 470, 6, 63, 22, False, SHAKE, "فرايز"),
    ("فايف جايز", "Five Guys", "fiveguys-little-hamburger", "ليتل هامبرغر", "Little Hamburger", "حبة", 171, 540, 23, 39, 26, False, FIVE, "برجر صغير فايف قايز"),
    ("فايف جايز", "Five Guys", "fiveguys-hamburger", "هامبرغر (قطعتا لحم)", "Hamburger (2 patties)", "حبة", 265, 840, 39, 39, 43, False, FIVE, "برجر فايف قايز"),
    ("فايف جايز", "Five Guys", "fiveguys-little-cheeseburger", "ليتل تشيز برجر", "Little Cheeseburger", "حبة", 190, 610, 27, 40, 32, False, FIVE, "برجر جبن فايف قايز"),
    ("فايف جايز", "Five Guys", "fiveguys-little-fries", "بطاطس صغيرة", "Little fries", "كوب صغير", 227, 526, 8, 72, 23, False, FIVE, "فرايز فايف قايز"),
    ("جوني روكتس", "Johnny Rockets", "jr-original", "الأوريجينال برجر", "The Original burger", "حبة", 260, 670, 28, 40, 44, False, JR, "برجر جوني روكيتس"),
    ("بيتزا هت", "Pizza Hut", "ph-pan-pepperoni", "بيتزا ببروني بان (شريحة وسط)", "Pan pepperoni, medium slice", "شريحة", 100, 250, 11, 26, 12, False, PH, "بيتزا هت ببروني"),
    ("بيتزا هت", "Pizza Hut", "ph-pan-cheese", "بيتزا جبن بان (شريحة وسط)", "Pan cheese, medium slice", "شريحة", 100, 240, 10, 26, 10, False, PH, "بيتزا هت مارجريتا"),
    ("بيتزا هت", "Pizza Hut", "ph-thin-cheese", "بيتزا جبن رقيقة (شريحة وسط)", "Thin 'N Crispy cheese, medium slice", "شريحة", 70, 190, 8, 20, 8, False, PH, "بيتزا هت ثن"),
    ("دومينوز", "Domino's", "dom-cheese", "بيتزا جبن (شريحة وسط)", "Hand tossed cheese, medium slice", "شريحة", 80, 200, 8, 25, 8, False, DOM, "دومينو بيتزا"),
    ("دومينوز", "Domino's", "dom-pepperoni", "بيتزا ببروني (شريحة وسط)", "Hand tossed pepperoni, medium slice", "شريحة", 85, 230, 10, 25, 10, False, DOM, "دومينو بيتزا"),
    ("تكساس تشكن", "Texas Chicken", "texas-breast", "قطعة صدر (أوريجينال)", "Original chicken breast", "قطعة", 115, 250, 21, 8, 15, False, TEXAS, "دجاج مقلي تكساس"),
    ("تكساس تشكن", "Texas Chicken", "texas-thigh", "قطعة فخذ (أوريجينال)", "Original chicken thigh", "قطعة", 111, 350, 18, 14, 24, False, TEXAS, "دجاج مقلي تكساس"),
    ("تكساس تشكن", "Texas Chicken", "texas-biscuit", "بسكويت بالعسل والزبدة", "Honey butter biscuit", "حبة", 60, 240, 3, 26, 14, False, TEXAS, "بسكت"),
    ("ناندوز", "Nando's", "nandos-quarter-leg", "ربع دجاجة (ورك وفخذ)", "1/4 chicken (leg)", "ربع دجاجة", 160, 280, 31, 0.5, 17, False, NANDOS, "دجاج مشوي بيري"),
    ("ناندوز", "Nando's", "nandos-quarter-breast", "ربع دجاجة (صدر)", "1/4 chicken breast", "ربع دجاجة", 170, 290, 42, 0.5, 13, False, NANDOS, "دجاج مشوي بيري صدر"),
    ("ناندوز", "Nando's", "nandos-chips", "بطاطس بيري بيري (عادي)", "PERi-PERi chips (regular)", "علبة", 180, 450, 7, 69, 18, False, NANDOS, "فرايز"),
    ("ناندوز", "Nando's", "nandos-spicy-rice", "رز بالبهارات (عادي)", "Spicy rice (regular)", "علبة", 200, 280, 5, 55, 4, False, NANDOS, "رز حار"),
    ("بي إف تشانغز", "P.F. Chang's", "pfc-lettuce-wraps", "لفائف الخس بالدجاج (طبق كامل)", "Chang's chicken lettuce wraps (full)", "طبق", 450, 660, 38, 66, 26, False, PFC, "ليتس راب دجاج"),
    ("بي إف تشانغز", "P.F. Chang's", "pfc-mongolian-beef", "لحم منغولي (دون رز)", "Mongolian beef (no rice)", "حصة", 250, 400, 31, 24, 20, False, PFC, "بيف منغوليان"),
]


def restaurants():
    out = []
    for chain, chain_en, rid, name, en, unit, g, kcal, p, c, f, liquid, src, syn in REST:
        k = 100.0 / g
        food = {"id": "rest-" + rid, "n": name, "e": en, "c": "drinks" if liquid else "fast",
                "k": round(kcal * k), "p": round(p * k, 1), "cb": round(c * k, 1), "f": round(f * k, 1),
                "u": unit, "g": g, "s": chain + " " + chain_en + " " + syn, "b": chain_en, "x": True}
        if liquid:
            food["l"] = True
        sizes = [
            {"n": "نصف", "d": "نصف " + unit, "g": round(g / 2, 1)},
            {"n": "واحد", "d": "1 " + unit, "g": g},
            {"n": "اثنان", "d": "2 " + unit, "g": g * 2},
        ]
        out.append({"food": food, "chain": chain, "chainEn": chain_en,
                    "item": {"kcal": kcal, "p": p, "c": c, "f": f},
                    "sizes": sizes, "src": src})
    return {"note": "قيم تقريبية من بيانات التغذية المنشورة للمطاعم؛ قد تختلف في الكويت حسب الوصفة والحجم.",
            "items": out}


# --- Recipes --------------------------------------------------------------------------------
# (id, name, english, servings, minutes, cooked total grams (None = sum), [(ingredient, grams, label)], steps, tags)
RECIPES = [
    ("egg-white-omelette", "أومليت بياض البيض بالسبانخ والجبن", "Egg white omelette with spinach & cheese", 1, 10, None,
     [("egg_white", 200, "بياض 6 بيضات"), ("egg", 50, "بيضة كاملة"), ("spinach", 60, "سبانخ طازجة"),
      ("mozzarella_light", 30, "موزاريلا خفيفة مبشورة"), ("oil", 5, "زيت زيتون")],
     ["خفق البياض مع البيضة الكاملة ورشة ملح وفلفل.",
      "تقليب السبانخ في المقلاة مع الزيت دقيقة حتى تذبل.",
      "صبّ البيض فوق السبانخ على نار هادئة، ثم رشّ الجبن وطيّ الأومليت عند تماسكه."],
     ["فطور", "سريع"]),
    ("protein-overnight-oats", "شوفان البروتين المنقوع", "Protein overnight oats", 1, 5, None,
     [("oats", 50, "شوفان"), ("greek_yogurt", 150, "زبادي يوناني خالي الدسم"), ("milk_low", 120, "حليب قليل الدسم"),
      ("whey", 20, "بروتين واي (نصف مكيال)"), ("berries", 75, "توت"), ("honey", 7, "ملعقة صغيرة عسل")],
     ["خلط الشوفان والزبادي والحليب والبروتين في علبة زجاجية.",
      "إضافة التوت والعسل في الأعلى، ثم إغلاق العلبة.",
      "تركها في الثلاجة ليلة كاملة أو 4 ساعات على الأقل."],
     ["فطور", "تحضير مسبق"]),
    ("lemon-garlic-chicken-rice", "صدر دجاج بالليمون والثوم مع رز", "Lemon garlic chicken with rice", 3, 30, 1000,
     [("chicken_breast_raw", 500, "صدر دجاج نيّ"), ("oil", 15, "زيت زيتون"), ("lemon", 30, "عصير ليمون"),
      ("garlic", 10, "ثوم مهروس"), ("rice_cooked", 450, "رز بسمتي مطبوخ"), ("cucumber", 100, "خيار"),
      ("tomato", 100, "طماط")],
     ["تتبيل الدجاج بالليمون والثوم والزيت والملح والبابريكا 15 دقيقة على الأقل.",
      "شوي الدجاج في مقلاة حارة 6 دقائق لكل جهة حتى ينضج من الداخل.",
      "تقطيعه شرائح وتوزيعه على الرز مع الخيار والطماط."],
     ["غداء", "تحضير مسبق"]),
    ("tuna-chickpea-salad", "سلطة التونة بالحمص", "Tuna & chickpea salad", 2, 10, None,
     [("tuna_water", 240, "علبتا تونة بالماء مصفاة"), ("chickpeas_cooked", 200, "حمص مسلوق"),
      ("cucumber", 150, "خيار"), ("tomato", 150, "طماط"), ("oil", 10, "زيت زيتون"), ("lemon", 20, "عصير ليمون")],
     ["تقطيع الخيار والطماط مكعبات صغيرة.",
      "خلطها مع التونة والحمص.",
      "إضافة الزيت والليمون والملح والكمون، ثم التقليب."],
     ["غداء", "بدون طبخ"]),
    ("protein-energy-balls", "كرات الطاقة بالبروتين والتمر", "Protein date energy balls", 5, 15, None,
     [("oats", 100, "شوفان"), ("peanut_butter", 64, "4 ملاعق كبيرة زبدة فول سوداني"), ("whey", 60, "بروتين واي"),
      ("honey", 42, "ملعقتان كبيرتان عسل"), ("dates", 60, "تمر منزوع النوى مفروم")],
     ["خلط كل المكونات حتى يتماسك الخليط، مع إضافة ملعقة ماء إن جفّ.",
      "تشكيل 10 كرات بحجم حبة الجوز.",
      "حفظها في الثلاجة حتى أسبوع. الحصة كرتان."],
     ["وجبة خفيفة", "تحضير مسبق"]),
    ("greek-yogurt-bowl", "طبق الزبادي اليوناني بالتوت واللوز", "Greek yogurt berry bowl", 1, 3, None,
     [("greek_yogurt", 250, "زبادي يوناني خالي الدسم"), ("berries", 100, "توت أو فراولة"),
      ("almonds", 15, "لوز (حوالي 10 حبات)"), ("honey", 10, "عسل")],
     ["وضع الزبادي في وعاء.",
      "إضافة التوت واللوز المجروش ورشّ العسل."],
     ["وجبة خفيفة", "بدون طبخ"]),
    ("grilled-chicken-kofta", "كفتة الدجاج المشوية", "Grilled chicken kofta", 4, 30, 520,
     [("chicken_breast_raw", 500, "صدر دجاج مفروم"), ("onion", 80, "بصل مبشور ومعصور"),
      ("parsley", 20, "بقدونس مفروم"), ("egg", 50, "بيضة")],
     ["خلط الدجاج المفروم مع البصل والبقدونس والبيضة والملح والبهارات.",
      "تشكيل الخليط أصابع على أسياخ أو بدونها.",
      "شويها في الفرن على 220° لمدة 15-18 دقيقة أو على الشواية."],
     ["غداء", "عشاء"]),
    ("baked-salmon-sweet-potato", "سلمون بالفرن مع بطاطا حلوة وبروكلي", "Baked salmon with sweet potato", 2, 35, 860,
     [("salmon_raw", 300, "سلمون"), ("sweet_potato_raw", 400, "بطاطا حلوة"), ("broccoli", 200, "بروكلي"),
      ("oil", 10, "زيت زيتون"), ("lemon", 20, "عصير ليمون")],
     ["تقطيع البطاطا الحلوة أصابع وخبزها مع نصف الزيت على 200° لمدة 15 دقيقة.",
      "إضافة السلمون والبروكلي مع باقي الزيت والليمون والملح.",
      "الخبز 12-15 دقيقة أخرى حتى يتفتت السلمون بالشوكة."],
     ["عشاء", "أوميغا 3"]),
    ("cottage-shakshuka", "شكشوكة بالجبن القريش", "Shakshuka with cottage cheese", 2, 20, 680,
     [("egg", 200, "4 بيضات"), ("tomato", 300, "طماط"), ("bell_pepper", 100, "فلفل رومي"),
      ("onion", 60, "بصل"), ("oil", 10, "زيت زيتون"), ("cottage", 100, "جبن قريش قليل الدسم")],
     ["تقليب البصل والفلفل في الزيت حتى يذبلا، ثم إضافة الطماط وطهيه 8 دقائق.",
      "عمل 4 فجوات وكسر البيض فيها، ثم التغطية حتى ينضج البيض.",
      "توزيع الجبن القريش في الأعلى قبل التقديم."],
     ["فطور", "عشاء"]),
    ("chicken-veggie-wrap", "راب الدجاج والخضار بصوص الزبادي", "Chicken veggie wrap", 2, 10, None,
     [("tortilla_ww", 120, "رغيفا تورتيلا بر"), ("chicken_breast_cooked", 200, "صدر دجاج مشوي"),
      ("lettuce", 60, "خس"), ("tomato", 80, "طماط"), ("greek_yogurt", 60, "زبادي يوناني مع ليمون وثوم")],
     ["تقطيع الدجاج شرائح والخضار شرائح رفيعة.",
      "دهن التورتيلا بصوص الزبادي، ثم توزيع الدجاج والخضار.",
      "لفّها بإحكام وتسخينها في مقلاة دقيقة لكل جهة."],
     ["غداء", "سريع"]),
    ("oat-banana-pancakes", "بان كيك الشوفان والموز بالبروتين", "Oat banana protein pancakes", 2, 15, None,
     [("oats", 60, "شوفان مطحون"), ("banana", 100, "موزة"), ("egg", 100, "بيضتان"),
      ("egg_white", 100, "بياض 3 بيضات"), ("whey", 20, "بروتين واي")],
     ["خلط كل المكونات في الخلاط حتى يصبح الخليط ناعمًا.",
      "صبّ ربع كوب في مقلاة غير لاصقة على نار متوسطة.",
      "قلبها عند ظهور الفقاعات. تُقدَّم مع توت أو ملعقة زبادي."],
     ["فطور"]),
    ("lentil-chicken-soup", "شوربة العدس بالدجاج", "Lentil soup with chicken", 4, 40, 1700,
     [("lentils_raw", 200, "عدس أحمر"), ("chicken_breast_raw", 300, "صدر دجاج مكعبات"),
      ("onion", 80, "بصل"), ("carrot", 100, "جزر"), ("oil", 10, "زيت زيتون"), ("water", 1200, "ماء")],
     ["تقليب البصل والجزر في الزيت 3 دقائق، ثم إضافة الدجاج حتى يتغير لونه.",
      "إضافة العدس المغسول والماء والكمون والملح، وطهيه 25 دقيقة.",
      "هرس نصف الشوربة لقوام أنعم، وتقديمها مع الليمون."],
     ["عشاء", "رمضان"]),
    ("quinoa-chicken-bowl", "كينوا بالدجاج والخضار", "Quinoa chicken bowl", 3, 25, None,
     [("quinoa_cooked", 370, "كينوا مطبوخة"), ("chicken_breast_cooked", 300, "صدر دجاج مشوي"),
      ("bell_pepper", 100, "فلفل رومي"), ("cucumber", 100, "خيار"), ("oil", 10, "زيت زيتون"),
      ("lemon", 20, "عصير ليمون")],
     ["طهي الكينوا حسب العلبة وتركها تبرد قليلًا.",
      "تقطيع الدجاج والخضار مكعبات.",
      "خلطها مع الزيت والليمون والملح والنعناع."],
     ["غداء", "تحضير مسبق"]),
    ("banana-pb-shake", "سموذي الموز وزبدة الفول السوداني بالبروتين", "Banana peanut butter protein shake", 1, 5, None,
     [("milk_low", 250, "حليب قليل الدسم"), ("banana", 100, "موزة"), ("whey", 30, "مكيال بروتين واي"),
      ("peanut_butter", 16, "ملعقة كبيرة زبدة فول سوداني")],
     ["وضع كل المكونات في الخلاط مع مكعبات ثلج.",
      "الخلط 30 ثانية حتى يصبح ناعمًا."],
     ["بعد التمرين", "سريع"]),
    ("yogurt-chicken-tikka", "دجاج تكا بالزبادي مع خضار مشوية", "Yogurt chicken tikka with vegetables", 4, 35, 900,
     [("chicken_breast_raw", 600, "صدر دجاج مكعبات"), ("greek_yogurt", 150, "زبادي يوناني"),
      ("oil", 10, "زيت"), ("lemon", 20, "عصير ليمون"), ("onion", 100, "بصل"), ("bell_pepper", 150, "فلفل رومي")],
     ["تتبيل الدجاج بالزبادي والليمون وبهارات التكا والملح ساعة على الأقل.",
      "ترتيب الدجاج مع البصل والفلفل على صينية ودهنها بالزيت.",
      "الشوي في الفرن على 230° لمدة 20 دقيقة مع التقليب مرة."],
     ["عشاء", "تحضير مسبق"]),
    ("egg-cottage-breakfast", "فطور البيض والجبن القريش", "Eggs & cottage cheese breakfast", 1, 10, None,
     [("egg", 100, "بيضتان مسلوقتان"), ("cottage", 100, "جبن قريش قليل الدسم"),
      ("bread_ww", 35, "شريحة خبز بر"), ("cucumber", 100, "خيار")],
     ["سلق البيض 9 دقائق.",
      "تقديمه مع الجبن القريش والخبز والخيار."],
     ["فطور", "سريع"]),
]


def recipes():
    out = []
    for rid, name, en, servings, minutes, total, parts, steps, tags in RECIPES:
        k = p = c = f = 0.0
        weight = 0.0
        ings = []
        for ing, g, label in parts:
            v = ING[ing]
            k += v[0] * g / 100
            p += v[1] * g / 100
            c += v[2] * g / 100
            f += v[3] * g / 100
            weight += g
            ings.append({"n": label, "g": g})
        w = total or weight
        serving_g = round(w / servings)
        per = {"kcal": round(k / servings), "p": round(p / servings, 1),
               "c": round(c / servings, 1), "f": round(f / servings, 1)}
        food = {"id": "recipe-" + rid, "n": name, "e": en, "c": "dishes",
                "k": round(k / w * 100), "p": round(p / w * 100, 1),
                "cb": round(c / w * 100, 1), "f": round(f / w * 100, 1),
                "u": "حصة", "g": serving_g, "s": "وصفة بروتين " + " ".join(tags), "x": True}
        out.append({"food": food, "servings": servings, "minutes": minutes, "per": per,
                    "ingredients": ings, "steps": steps, "tags": tags, "src": USDA})
    return {"recipes": out}


def write(name, data):
    path = os.path.join(RES, name)
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(data, fh, ensure_ascii=False, separators=(",", ":"))
        fh.write("\n")
    print("wrote", path)


def check():
    for r in REST:
        kcal, p, c, f = r[7], r[8], r[9], r[10]
        est = p * 4 + c * 4 + f * 9
        assert abs(est - kcal) / kcal < 0.2, (r[2], kcal, est)
    ids = [d[0] for d in DISHES] + ["rest-" + r[2] for r in REST] + ["recipe-" + r[0] for r in RECIPES]
    assert len(ids) == len(set(ids)), "duplicate ids"


if __name__ == "__main__":
    check()
    write("kuwait.json", kuwait())
    write("restaurants.json", restaurants())
    write("recipes.json", recipes())

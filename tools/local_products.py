#!/usr/bin/env python3
"""Local additions to products.json, applied after the Open Food Facts build.

* Drinks get "l": true so the app shows their amounts in ml, not grams.
* Al Faysal (الفيصل), the Kuwaiti bakery, gets its whole line. Open Food Facts
  has the label of only five of its products; those keep their label values.
  The others are typical values for that kind of bake and carry "x": true,
  which the app shows as "قيم تقديرية" (estimated).

Run on its own to patch the committed file:  python3 tools/local_products.py
fetch_products.py's build step calls apply() too, so a rebuild keeps all this.
"""
import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "Rashaqa" / "Resources" / "products.json"

# ------------------------------------------------------------------ drinks
AR = "ء-ي"  # Arabic letters, for word edges
STRONG = re.compile(
    r"\b(drink|drinks|beverage|juice|nectar|laban|ayran|kefir|lemonade|iced tea|soft drink|chocolate milk|protein milk|lemon juice"
    r"|ice tea|icetea|energy drink|kombucha|lassi|frapp[eé]|iced coffee|cold brew|milk drink|full cream milk"
    r"|long life milk|fresh milk|uht milk|low fat milk|skimmed milk|flavou?red milk|flavou?red (?:long life )?milk)\b"
    rf"|(?<![{AR}])(عصير|نكتار|مشروب|شراب|لبن|عيران|كفير|رايب|شاي مثلج|حليب بال\w+|حليب بنكهة|حليب بروتين|حليب قليل الدسم|حليب كامل الدسم|حليب خالي الدسم"
    rf"|حليب طازج|حليب الشوكولات\w*|حليب الفراولة|حليب الموز|مشروب طاقة|قهوة باردة|آيس تي|ايس تي)(?![{AR}])", re.I)
WEAK = re.compile(
    r"\b(milk|water|soda|cola|pepsi|latte|shake|milkshake|smoothie|cappuccino)\b"
    rf"|(?<![{AR}])(حليب|ماء|مياه|كولا|بيبسي|لاتيه|ميلك شيك)(?![{AR}])", re.I)
NOT_DRINK = re.compile(
    r"powder|mix\b|biscuit|cookie|cake|\bbar\b|bars\b|cereal|pudding|dessert|ice cream|candy|cheese|butter"
    r"|tuna|chocolate|cocoa|ketchup|chips|crisps|cracker|bicarbonate|sachet|3 ?in ?1|instant|flakes|wafer"
    r"|بودرة|مسحوق|بسكويت|كوكيز|كيك|حبوب|بودينغ|آيس كريم|ايس كريم|جبن|زبدة|تونة|تونه|شوكولات|كاكاو"
    r"|كاتشب|شيبس|بيكربونات|رقائق|ويفر|بالحليب"
    r"|bread|toast|bun|chickpea|beans|corn|peas|in water|lindor|dairy milk|cadbury|galaxy|kinder|kitkat"
    r"|bounty|twix|snickers|biscoff|oreo|soap|shampoo|lotion"
    r"|yogurt|yoghurt|curd|kiri|barni|croissant|ice milk|semi ice|whey|isolate|blend|spread"
    r"|tea ?bags?|capsules|ground coffee|coffee beans|instant coffee|nespresso|brine|chestnut|porridge|yaourt"
    r"|خبز|توست|حمص|فول|ذرة|بازلاء|بالماء|في الماء|كادبوري|جالكسي|كيندر|زبادي|كرواسون"
    r"|sardine|mackerel|spring water|mozzarella|loaf|rolls|سردين|ماكريل|موزاريلا", re.I)
# Even a drink word does not make these drinks.
# Above this many kcal per 100 a "drink" is a chocolate bar, a powder or a wrong label.
MAX_DRINK_KCAL = 250
NEVER = re.compile(r"powder|ice cream|pudding|cookie|\bbar\b|cake|croissant|whey|isolate|chips"
                   r"|milk chocolate|gumm|jelly|candy|sour .*bottles|tablets?\b|tabs\b|tabletă|sticks\b"
                   r"|بودرة|مسحوق|آيس كريم|ايس كريم|بسكويت|كيك", re.I)


def is_liquid(name, english=""):
    """By the product's own names only: the search words ("s") hold loose translations."""
    s = (name or "") + " " + (english or "")
    if NEVER.search(s):
        return False
    if STRONG.search(s):
        return True
    return bool(WEAK.search(s)) and not NOT_DRINK.search(s)


# ------------------------------------------------------------------ Al Faysal
BRAND = "الفيصل"
SYN = "الفيصل فيصل al faysal faisal alfaysal"

# Open Food Facts copies replaced by the entries below (same labels, Arabic names).
REPLACE = {"off-2001176070338", "off-2007166600714", "off-2007166600721", "off-2007166600400", "off-2002283108501"}

# (id, arabic name, english name, kcal, protein, carbs, fat per 100 g, unit, unit grams, extra words, from the label?)
AL_FAYSAL = [
    ("croissant-plain", "كرواسون سادة", "Plain croissant", 409, 8.0, 46.0, 20.9, "حبة", 55, "كرواسان", True),
    ("croissant-mini", "كرواسون ميني سادة", "Mini plain croissant", 409, 8.0, 46.0, 20.9, "حبة", 20, "كرواسان صغير", False),
    ("croissant-cheese", "كرواسون بالجبن", "Cheese croissant", 395, 10.0, 40.0, 21.5, "حبة", 60, "كرواسان جبنة", False),
    ("croissant-chocolate", "كرواسون بالشوكولاتة", "Chocolate croissant", 420, 7.0, 48.0, 22.0, "حبة", 60, "كرواسان شوكولاته", False),
    ("croissant-zaatar", "كرواسون بالزعتر", "Zaatar croissant", 405, 8.0, 45.0, 21.5, "حبة", 60, "كرواسان زعتر", False),
    ("croissant-oregano", "كرواسون بالأوريغانو", "Oregano croissant", 405, 8.0, 45.0, 21.5, "حبة", 60, "كرواسان اوريجانو", False),
    ("croissant-honey", "كرواسون بالعسل", "Honey croissant", 400, 7.0, 52.0, 18.0, "حبة", 60, "كرواسان عسل", False),
    ("croissant-strawberry", "كرواسون بالفراولة", "Strawberry croissant", 390, 6.5, 52.0, 17.0, "حبة", 60, "كرواسان فراوله مربى", False),
    ("fatayer-cheese-zaatar", "فطيرة جبن وزعتر", "Cheese & oregano fatayer", 314, 12.6, 36.8, 12.6, "حبة", 95, "فطاير صمون", True),
    ("fatayer-feta", "فطيرة جبن فيتا", "Feta cheese fatayer", 300, 11.0, 38.0, 11.0, "حبة", 95, "فطاير جبنة", False),
    ("pizza-original", "بيتزا الفيصل", "Original pizza", 234, 10.3, 32.0, 7.1, "حبة", 75, "بيتزا صغيرة", True),
    ("pizza-spicy", "بيتزا حارة", "Spicy pizza", 235, 10.0, 32.0, 7.3, "حبة", 75, "بيتزا سبايسي", False),
    ("toast-white", "توست أبيض", "White toast bread", 265, 8.5, 50.0, 3.0, "شريحة", 28, "خبز توست", False),
    ("toast-brown", "توست أسمر", "Brown toast bread", 281, 6.3, 58.7, 2.4, "شريحة", 28, "خبز توست بر", True),
    ("simit", "سميت تركي", "Turkish simit", 270, 9.0, 49.0, 3.0, "حبة", 90, "سميط كعك سمسم", True),
    ("rusk", "بقصم (رسك)", "Rusk", 410, 11.0, 72.0, 8.5, "حبة", 10, "بقسماط رسك", False),
    ("rusk-diet", "بقصم دايت", "Diet rusk", 380, 13.0, 68.0, 5.5, "حبة", 10, "بقسماط رسك دايت", False),
    ("rusk-black-cumin", "بقصم بحبة البركة", "Black cumin rusk", 410, 11.0, 70.0, 9.0, "حبة", 10, "بقسماط رسك حبه سوداء", False),
    ("baksam-sweet", "بقصم حلو", "Sweet baksam", 420, 9.0, 72.0, 10.5, "حبة", 10, "بقسماط", False),
    ("baksam-kuwaiti", "بقصم كويتي ممتاز", "Kuwaiti baksam", 420, 9.0, 72.0, 10.5, "حبة", 10, "بقسماط كويتي", False),
    ("baksam-diet-olive", "بقصم دايت بزيت الزيتون", "Diet baksam with olive oil", 390, 12.0, 66.0, 8.0, "حبة", 10, "بقسماط دايت", False),
    ("shaboora", "شابورة", "Shaboora", 400, 11.0, 75.0, 6.0, "حبة", 8, "شابوره بقصم", False),
    ("slice-cake", "كيك شرائح", "Slice cake", 400, 5.0, 50.0, 20.0, "قطعة", 90, "كيكة سلايس", False),
]


def al_faysal():
    out = []
    for pid, ar, en, k, p, c, f, unit, ug, words, label in AL_FAYSAL:
        est = 4 * p + 4 * c + 9 * f
        assert 0.85 * k <= est <= 1.15 * k, (pid, k, est)
        item = {"id": "alfaysal-" + pid, "n": ar, "c": "market", "k": k, "p": p, "cb": c, "f": f,
                "e": "Al Faysal " + en, "u": unit, "g": float(ug), "s": SYN + " " + words, "b": BRAND}
        if not label:
            item["x"] = True
        out.append(item)
    return out


def apply(products):
    """Returns the product list with the local additions; safe to run more than once."""
    kept = [p for p in products if p["id"] not in REPLACE and not p["id"].startswith("alfaysal-")]
    out = al_faysal() + kept
    for p in out:
        if is_liquid(p.get("n"), p.get("e")) and (p.get("k") or 0) <= MAX_DRINK_KCAL:
            p["l"] = True
        else:
            p.pop("l", None)
    return out


def main():
    data = json.loads(OUT.read_text(encoding="utf-8"))
    data["products"] = apply(data["products"])
    OUT.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    drinks = sum(1 for p in data["products"] if p.get("l"))
    print(f"{len(data['products'])} products, {drinks} drinks, {len(AL_FAYSAL)} Al Faysal")


if __name__ == "__main__":
    main()

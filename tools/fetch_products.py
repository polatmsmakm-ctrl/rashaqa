#!/usr/bin/env python3
"""Builds Rashaqa/Resources/products.json: packaged supermarket products sold in
the Gulf (Kuwait, Saudi Arabia, UAE, Qatar, Bahrain, Oman) with the nutrition
values printed on their labels, from Open Food Facts (open data, ODbL).

Run in CI (needs internet). The full Open Food Facts export is streamed once and
only lines that mention a Gulf country or brand are kept, then checked here:

    python3 tools/fetch_products.py needles > needles.txt
    curl -sSfL https://static.openfoodfacts.org/data/openfoodfacts-products.jsonl.gz \
        | gzip -dc | grep -F -f needles.txt > gulf.jsonl
    python3 tools/fetch_products.py dump gulf.jsonl raw-dump.json
    python3 tools/fetch_products.py build products-report.txt raw-*.json.gz

The search API (fetch <country|brands> out.json) still works for small updates,
but it stops after 1,000 results a query.

Every product is checked: it needs a name and calories, protein, carbs and fat
per 100 g, and the calories must agree with the macros, so broken entries are
left out. Arabic search words are added for brands and common product words
("KDD" is found with "كي دي دي", "milk" with "حليب").
"""
import gzip
import json
import os
import pathlib
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "Rashaqa" / "Resources" / "products.json"

UA = "Rashaqa-iOS/1.0 (product list builder)"
FIELDS = ",".join([
    "code", "product_name", "product_name_ar", "product_name_en", "brands",
    "nutriments", "serving_quantity", "product_quantity", "unique_scans_n",
])
PAGE_SIZE = 100         # the most the search returns per page
MAX_PAGES = 250         # per query
SPACING = 7.0           # seconds between searches (Open Food Facts allows 10 a minute)
BUDGET = float(os.environ.get("FETCH_BUDGET_MIN", "100")) * 60   # stop downloading after this
DEADLINE = time.time() + BUDGET

COUNTRIES = ["kuwait", "saudi-arabia", "united-arab-emirates", "qatar", "bahrain", "oman"]
# Gulf brands fetched by brand as well, in case their products are not tagged with a country.
BRANDS = [
    "kdd", "almarai", "nadec", "al-safi", "alsafi", "baladna", "al-rawabi", "lacnor",
    "al-ain", "marmum", "puck", "kiri", "sadia", "americana", "al-alali", "lusine",
    "oman", "tiffany", "al-watania", "al-kabeer", "sunbulah", "nido", "rainbow", "afia",
    "igloo", "london-dairy", "kfm", "siniora", "freshly", "al-rabie", "suntop", "barakat",
    "masafi", "arwa", "nova", "berain", "mai-dubai", "aquafina", "deemah", "rani", "vimto",
    "al-osra", "tanmiah", "radwa", "fakieh", "al-youm",
]

# Brand → Arabic search words (matched on whole words of the brand or the name).
BRAND_AR = {
    "kdd": "كي دي دي كيدي الكويتية الدنماركية",
    "kuwait danish": "كي دي دي كيدي الكويتية الدنماركية",
    "almarai": "المراعي", "al marai": "المراعي",
    "nadec": "نادك", "al safi": "الصافي", "alsafi": "الصافي", "baladna": "بلدنا",
    "al rawabi": "الروابي", "rawabi": "الروابي", "lacnor": "لاكنور", "al ain": "العين",
    "marmum": "مرموم", "puck": "بوك", "kiri": "كيري", "president": "بريزيدون",
    "laughing cow": "البقرة الضاحكة", "la vache qui rit": "البقرة الضاحكة",
    "sadia": "ساديا", "americana": "امريكانا", "al alali": "العلالي", "alali": "العلالي",
    "lusine": "لوزين", "oman": "عمان", "tiffany": "تيفاني", "al watania": "الوطنية",
    "alwatania": "الوطنية", "al kabeer": "الكبير", "sunbulah": "السنبلة", "nido": "نيدو",
    "rainbow": "رينبو", "afia": "عافية", "deemah": "ديمة", "igloo": "ايقلو",
    "london dairy": "لندن ديري", "kfm": "مطاحن الدقيق الكويتية", "kuwait flour": "مطاحن الدقيق الكويتية",
    "al youm": "اليوم", "alyoum": "اليوم", "siniora": "سنيورة", "freshly": "فريشلي",
    "nestle": "نستله", "nescafe": "نسكافيه", "coffee mate": "كوفي ميت", "coffeemate": "كوفي ميت",
    "kitkat": "كيت كات", "kit kat": "كيت كات", "galaxy": "جالكسي", "mars": "مارس",
    "snickers": "سنيكرز", "twix": "تويكس", "bounty": "باونتي", "kinder": "كندر",
    "nutella": "نوتيلا", "ferrero": "فيريرو", "cadbury": "كادبوري", "oreo": "اوريو",
    "lays": "ليز", "lay s": "ليز", "doritos": "دوريتوس", "pringles": "برينجلز",
    "cheetos": "شيتوس", "pepsi": "بيبسي", "coca cola": "كوكاكولا كولا", "coke": "كوكاكولا كولا",
    "7up": "سفن اب", "mirinda": "ميرندا", "sprite": "سبرايت", "fanta": "فانتا",
    "vimto": "فيمتو", "red bull": "ريد بول", "lipton": "ليبتون", "rabea": "ربيع",
    "al ghazal": "الغزال", "kellogg": "كيلوقز", "kelloggs": "كيلوقز", "quaker": "كويكر",
    "nesquik": "نسكويك", "activia": "اكتيفيا", "danone": "دانون", "lurpak": "لورباك",
    "anchor": "انكور", "almunajem": "المنجم", "al osra": "الاسرة", "heinz": "هاينز",
    "hellmann": "هيلمانز", "hellmanns": "هيلمانز", "kraft": "كرافت", "philadelphia": "فيلادلفيا",
    "indomie": "اندومي", "maggi": "ماجي", "knorr": "كنور", "barbican": "باربيكان",
    "rani": "راني", "masafi": "مسافي", "aquafina": "اكوافينا", "arwa": "اروى",
    "nova": "نوفا", "berain": "بيرين", "tang": "تانج", "al rabie": "الربيع",
    "alrabie": "الربيع", "suntop": "سن توب", "barakat": "بركات", "tanmiah": "تنمية",
    "radwa": "رضوى", "fakieh": "فقيه", "seara": "سيارا", "doux": "دو", "pinar": "بينار",
    "baskin robbins": "باسكن روبنز", "magnum": "ماغنوم", "loacker": "لواكر",
    "lotus": "لوتس", "milka": "ميلكا", "toblerone": "توبليرون", "maltesers": "مالتيزرز",
    "biskrem": "بسكريم", "ulker": "اولكر", "mcvitie": "ماكفيتيز", "mcvities": "ماكفيتيز",
    "mai dubai": "مي دبي", "evian": "ايفيان", "perrier": "بيرييه", "halwani": "حلواني",
    "al kasih": "الكسيح", "alokozay": "الكوزاي", "abu auf": "ابو عوف", "lindt": "ليندت",
    "hershey": "هيرشي", "hersheys": "هيرشي", "nature valley": "نيتشر فالي",
    "mazoon": "مزون", "nada": "ندى", "california garden": "حدائق كاليفورنيا", "amul": "امول",
    "bavaria": "بافاريا", "mahmood": "محمود", "abu kass": "ابو كاس", "al walimah": "الوليمة",
    "alwalimah": "الوليمة", "tilda": "تيلدا", "sunquick": "سن كويك", "rauch": "راوخ",
    "goody": "قودي", "luna": "لونا", "al shifa": "الشفاء", "dandy": "داندي", "teama": "تيما",
    "kitco": "كيتكو", "lulu": "لولو", "carrefour": "كارفور", "awafi": "عوافي",
    "sadafco": "سدافكو", "saudia": "السعودية", "al rawdah": "الروضة", "safio": "سافيو",
    "hayat": "حياة", "al jazira": "الجزيرة", "mazola": "مازولا", "noor": "نور",
    "president": "بريزيدون", "kraft": "كرافت", "almudhish": "المضيش", "al fares": "الفارس",
    "zad": "زاد", "al jameel": "الجميل", "maestro": "مايسترو", "ritter sport": "ريتر سبورت",
    "kinder bueno": "كندر بوينو", "bueno": "بوينو", "lacnor": "لاكنور", "al ain": "العين",
    "dairy milk": "ديري ملك", "barni": "بارني", "tuc": "توك", "ritz": "ريتز",
}

# English product words → Arabic search words.
WORDS_AR = [
    (r"milk", "حليب"), (r"laban|buttermilk", "لبن"), (r"yogh?o?urt|yoghourt", "زبادي روب"),
    (r"greek", "يوناني"), (r"cheese", "جبن جبنة"), (r"labne?h?|labaneh", "لبنة"),
    (r"cream", "قشطة كريمة"), (r"butter", "زبدة"), (r"ghee", "سمن"), (r"juice|nectar", "عصير"),
    (r"water", "ماء مياه"), (r"bread|loaf", "خبز"), (r"toast", "توست"), (r"pita|arabic bread", "خبز عربي"),
    (r"tortilla|wrap", "تورتيلا"), (r"croissant", "كرواسون"), (r"cake|cupcake", "كيك"),
    (r"muffin", "مافن"), (r"biscuits?|cookies?", "بسكويت"), (r"wafer", "ويفر"),
    (r"chocolate|choco", "شوكولاتة شوكولاته"), (r"chips|crisps", "شيبس"), (r"popcorn", "فشار"),
    (r"ice ?cream", "ايس كريم"), (r"chicken", "دجاج"), (r"beef", "لحم بقر"), (r"meat", "لحم"),
    (r"sausages?|hot ?dogs?|frankfurter", "نقانق"), (r"burgers?", "برجر"), (r"nuggets?", "ناجتس"),
    (r"mortadella", "مرتديلا"), (r"turkey", "ديك رومي"), (r"tuna", "تونة"), (r"salmon", "سلمون"),
    (r"sardines?", "سردين"), (r"shrimps?|prawns?", "روبيان"), (r"rice", "رز ارز"),
    (r"pasta|spaghetti|macaroni|penne", "معكرونة باستا"), (r"noodles?", "نودلز"),
    (r"oats?|oatmeal", "شوفان"), (r"corn ?flakes", "كورن فليكس"), (r"cereals?", "حبوب"),
    (r"granola|muesli", "جرانولا"), (r"flour", "طحين"), (r"sugar", "سكر"), (r"honey", "عسل"),
    (r"dates?", "تمر"), (r"jam", "مربى"), (r"peanut butter", "زبدة فول سوداني"),
    (r"tahini|tahina", "طحينة"), (r"hummus|chickpeas?", "حمص"), (r"beans", "فول فاصوليا"),
    (r"foul|fava|ful medames", "فول"), (r"lentils?", "عدس"), (r"corn|maize", "ذرة"),
    (r"oil", "زيت"), (r"olives?", "زيتون"), (r"ketchup", "كاتشب"), (r"mayonnaise|mayo", "مايونيز"),
    (r"sauce", "صوص"), (r"mustard", "خردل"), (r"vinegar", "خل"), (r"tea", "شاي"),
    (r"coffee", "قهوة"), (r"cappuccino", "كابتشينو"), (r"latte", "لاتيه"),
    (r"energy drink", "مشروب طاقة"), (r"soda|cola|soft drink|carbonated", "مشروب غازي"),
    (r"protein", "بروتين"), (r"bar", "بار"), (r"full (?:fat|cream)|whole", "كامل الدسم"),
    (r"low fat|light|lite|reduced fat", "قليل الدسم لايت"),
    (r"skimm?e?d?|fat[ -]free|non[ -]fat", "خالي الدسم"),
    (r"zero|sugar[ -]free|no (?:added )?sugar|diet", "زيرو دايت بدون سكر"),
    (r"strawberry", "فراولة"), (r"banana", "موز"), (r"mango", "مانجو"), (r"orange", "برتقال"),
    (r"apple", "تفاح"), (r"grapes?", "عنب"), (r"lemon", "ليمون"), (r"pineapple", "اناناس"),
    (r"vanilla", "فانيلا"), (r"caramel", "كراميل"), (r"halloumi", "حلوم"), (r"feta", "فيتا"),
    (r"cheddar", "شيدر"), (r"mozzarella", "موزاريلا"), (r"eggs?", "بيض"), (r"soup", "شوربة"),
    (r"fries|potato(?:es)?", "بطاطس"), (r"nuts", "مكسرات"), (r"almonds?", "لوز"),
    (r"cashews?", "كاجو"), (r"pistachios?", "فستق"), (r"peanuts?", "فول سوداني"),
    (r"crackers?", "كراكرز"), (r"rusks?", "شابورة"), (r"maamoul", "معمول"),
    (r"croissants?", "كرواسون"), (r"pizza", "بيتزا"), (r"paratha", "براتا"),
    (r"samosa", "سمبوسة"), (r"spinach", "سبانخ"), (r"mixed vegetables|vegetables", "خضار"),
    (r"peas", "بازلاء"), (r"tomato", "طماط طماطم"), (r"date syrup|dibs", "دبس"),
]
WORDS_AR = [(re.compile(r"\b(?:" + p + r")\b"), ar) for p, ar in WORDS_AR]

ARABIC = re.compile(r"[؀-ۿ]")


def get(url, tries=5):
    for i in range(tries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=120) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code in (400, 401, 403, 404):
                print(f"  refused: {e}", flush=True)     # e.g. pages after the 10th
                return None
            wait = 20 * (i + 1)
            print(f"  retry {i + 1} in {wait}s: {e}", flush=True)
            time.sleep(wait)
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as e:
            wait = 20 * (i + 1)
            print(f"  retry {i + 1} in {wait}s: {e}", flush=True)
            time.sleep(wait)
    return None


def search(filters, label):
    """All pages of one filtered search, using API v2 and the classic search as a fallback."""
    found = []
    for page in range(1, MAX_PAGES + 1):
        if time.time() > DEADLINE:
            print(f"  {label}: time budget used up at page {page}, keeping what was downloaded", flush=True)
            break
        # created_t keeps pages stable; sorting by scans repeats and skips products between pages
        q = dict(filters, fields=FIELDS, page_size=PAGE_SIZE, page=page, sort_by="created_t")
        data = get("https://world.openfoodfacts.org/api/v2/search?" + urllib.parse.urlencode(q))
        if data is None:
            # classic search: same filters written as tag criteria
            classic = {"action": "process", "json": 1, "page_size": PAGE_SIZE, "page": page,
                       "fields": FIELDS, "sort_by": "created_t"}
            for n, (k, v) in enumerate(filters.items()):
                classic[f"tagtype_{n}"] = k.replace("_tags", "").replace("_en", "")
                classic[f"tag_contains_{n}"] = "contains"
                classic[f"tag_{n}"] = v
            data = get("https://world.openfoodfacts.org/cgi/search.pl?" + urllib.parse.urlencode(classic))
        time.sleep(SPACING)
        if not data:
            print(f"  {label}: page {page} failed, stopping this query", flush=True)
            break
        items = data.get("products") or []
        found += items
        count = int(data.get("count") or 0)
        print(f"  {label}: page {page}, {len(items)} products ({len(found)}/{count})", flush=True)
        if not items or len(found) >= count:
            break
    return found


def num(v):
    try:
        x = float(str(v).replace(",", "."))
        return x if x == x and abs(x) != float("inf") else None
    except (TypeError, ValueError):
        return None


def clean(s):
    s = re.sub(r"\s+", " ", str(s or "")).strip(" -,.*")
    if len(s) > 4 and s.upper() == s and re.search(r"[A-Z]{3}", s):
        # "ALMARAI STRAWBERRY MILK 225ML" → "Almarai Strawberry Milk 225ml"
        s = " ".join(w.lower() if re.search(r"\d", w) else w.capitalize() for w in s.split())
    return s[:90]


def words_for(text_en, brand):
    out = []
    low = " " + re.sub(r"[^a-z0-9 ]+", " ", (text_en + " " + brand).lower()) + " "
    low = re.sub(r"\s+", " ", low)
    for key, ar in BRAND_AR.items():
        if f" {key} " in low:
            out.append(ar)
    for rx, ar in WORDS_AR:
        if rx.search(low):
            out.append(ar)
    # whole phrases stay together so "كي دي دي" can be found as written
    phrases = []
    for ph in out:
        if ph not in phrases:
            phrases.append(ph)
    return " ".join(phrases)


def convert(p, stats):
    code = re.sub(r"\D", "", str(p.get("code") or ""))
    if len(code) < 8:
        stats["no barcode"] += 1
        return None
    n = p.get("nutriments") or {}
    kcal = num(n.get("energy-kcal_100g"))
    if kcal is None and num(n.get("energy_100g")) is not None:
        kcal = num(n.get("energy_100g")) / 4.184
    pr, cb, fat = num(n.get("proteins_100g")), num(n.get("carbohydrates_100g")), num(n.get("fat_100g"))
    if None in (kcal, pr, cb, fat):
        stats["missing nutrition"] += 1
        return None
    if not (0 <= kcal <= 950 and 0 <= pr <= 100 and 0 <= cb <= 100 and 0 <= fat <= 100 and pr + cb + fat <= 105):
        stats["impossible values"] += 1
        return None
    est = 4 * pr + 4 * cb + 9 * fat
    if abs(est - kcal) > max(25, 0.25 * kcal):
        stats["calories do not match macros"] += 1
        return None

    ar = clean(p.get("product_name_ar"))
    name = clean(p.get("product_name"))
    en = clean(p.get("product_name_en"))
    if ar and not ARABIC.search(ar):
        ar = ""
    if not en and name and not ARABIC.search(name):
        en = name
    if not ar and name and ARABIC.search(name):
        ar = name
    display = ar or en or name
    if not display:
        stats["no name"] += 1
        return None
    brand = clean((p.get("brands") or "").split(",")[0])
    if brand and brand.lower() not in display.lower():
        display = (display + " · " + brand) if ARABIC.search(display) else (brand + " " + display)

    food = {"id": "off-" + code, "n": display[:90], "c": "market",
            "k": round(kcal), "p": round(pr, 1), "cb": round(cb, 1), "f": round(fat, 1)}
    if en and en != display:
        food["e"] = en
    else:
        food["e"] = ""
    pq, sq = num(p.get("product_quantity")), num(p.get("serving_quantity"))
    if pq and 5 <= pq <= 400:
        food["u"], food["g"] = "عبوة", round(pq, 1)
    elif sq and 5 <= sq <= 500:
        food["u"], food["g"] = "حصة", round(sq, 1)
    syn = words_for(" ".join([en, name]), brand)
    if syn:
        food["s"] = syn
    if brand:
        food["b"] = brand
    return food


KEEP_NUTRIMENTS = ["energy-kcal_100g", "energy_100g", "proteins_100g", "carbohydrates_100g", "fat_100g"]


def trim(p):
    """Only the fields the app uses, so the raw lists stay small."""
    out = {k: p.get(k) for k in ["code", "product_name", "product_name_ar", "product_name_en", "brands",
                                  "serving_quantity", "product_quantity", "unique_scans_n"] if p.get(k)}
    n = p.get("nutriments") or {}
    out["nutriments"] = {k: n[k] for k in KEEP_NUTRIMENTS if k in n}
    return out


def fetch(part, out_path):
    started = time.time()
    if part == "brands":
        queries = [({"brands_tags": b}, "brand " + b) for b in BRANDS]
    else:
        queries = [({"countries_tags_en": part}, part)]
    raw, per_query = {}, {}
    for filters, label in queries:
        items = search(filters, label)
        per_query[label] = len(items)
        for p in items:
            code = str(p.get("code") or "")
            if code and code not in raw:
                raw[code] = trim(p)
    pathlib.Path(out_path).write_text(json.dumps({"part": part, "per_query": per_query,
                                                 "products": list(raw.values())},
                                                ensure_ascii=False), encoding="utf-8")
    print(f"{part}: {len(raw)} unique products in {int(time.time() - started)}s", flush=True)


def needles():
    """Fixed strings for grep: Gulf country tags and Gulf brand tags, as they appear in the export."""
    for c in COUNTRIES:
        print(f'"en:{c}"')
    for b in BRANDS:
        print(f'"{b}"')


def dump(lines_path, out_path):
    """Keeps the export lines that really are Gulf products (grep also lets near misses through)."""
    countries = {"en:" + c for c in COUNTRIES}
    brands = set(BRANDS)
    kept, by_country, by_brand, bad = {}, 0, 0, 0
    with open(lines_path, encoding="utf-8", errors="replace") as f:
        for line in f:
            try:
                p = json.loads(line)
            except json.JSONDecodeError:
                bad += 1
                continue
            in_country = bool(countries & set(p.get("countries_tags") or []))
            in_brand = bool(brands & set(p.get("brands_tags") or []))
            if not (in_country or in_brand):
                continue
            by_country += in_country
            by_brand += in_brand and not in_country
            code = str(p.get("code") or "")
            if code:
                kept[code] = trim(p)
    pathlib.Path(out_path).write_text(json.dumps({
        "part": "dump",
        "per_query": {"export: Gulf countries": by_country, "export: Gulf brands only": by_brand},
        "products": list(kept.values())}, ensure_ascii=False), encoding="utf-8")
    print(f"export: {len(kept)} Gulf products ({by_country} by country, {by_brand} by brand only, {bad} bad lines)")


def read_raw(path):
    opener = gzip.open if str(path).endswith(".gz") else open
    with opener(path, "rt", encoding="utf-8") as f:
        return json.load(f)


def build(report_path, raw_paths):
    raw, per_query = {}, {}
    # the export is the most complete and newest, so it goes first
    raw_paths = sorted(raw_paths, key=lambda x: "dump" not in pathlib.Path(x).name)
    for path in raw_paths:
        data = read_raw(path)
        per_query.update(data.get("per_query") or {})
        for p in data.get("products") or []:
            code = str(p.get("code") or "")
            if code and code not in raw:
                raw[code] = p

    stats = {k: 0 for k in ["no barcode", "missing nutrition", "impossible values",
                            "calories do not match macros", "no name", "duplicate"]}
    ranked = sorted(raw.values(), key=lambda p: -(num(p.get("unique_scans_n")) or 0))
    foods, seen = [], set()
    for p in ranked:
        f = convert(p, stats)
        if not f:
            continue
        key = (re.sub(r"[^\w]+", " ", f["n"].lower()).strip(), f["k"])
        if key in seen:
            stats["duplicate"] += 1
            continue
        seen.add(key)
        foods.append(f)

    OUT.write_text(json.dumps({"source": "Open Food Facts (ODbL), Gulf countries",
                               "built": time.strftime("%Y-%m-%d"), "products": foods},
                              ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

    lines = [f"{len(foods)} products kept of {len(raw)} downloaded", "",
             "per query: " + ", ".join(f"{k}={v}" for k, v in per_query.items()), "",
             "left out: " + ", ".join(f"{k}={v}" for k, v in stats.items()), "",
             f"with an Arabic name: {sum(1 for f in foods if ARABIC.search(f['n']))}",
             f"with a pack or serving size: {sum(1 for f in foods if 'u' in f)}",
             f"file size: {OUT.stat().st_size // 1024} KB", ""]
    for probe in ["kdd", "almarai", "nadec", "al safi", "baladna", "puck", "lusine", "oman"]:
        hits = [f for f in foods if probe in (f.get("b", "") + " " + f.get("e", "")).lower()]
        lines.append(f"--- {probe}: {len(hits)}")
        for f in hits[:12]:
            lines.append(f"   {f['id']} | {f['n']} | {f.get('b', '')} | {f['k']} kcal p{f['p']} c{f['cb']} f{f['f']}"
                         f" | {f.get('u', '')} {f.get('g', '')} | {f.get('s', '')}")
    lines.append("--- top 40 by scans")
    for f in foods[:40]:
        lines.append(f"   {f['n']} | {f.get('b', '')} | {f['k']} kcal | {f.get('s', '')}")
    pathlib.Path(report_path).write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(lines[:12]))


def main():
    args = sys.argv[1:]
    if len(args) == 3 and args[0] == "fetch":
        fetch(args[1], args[2])
    elif args == ["needles"]:
        needles()
    elif len(args) == 3 and args[0] == "dump":
        dump(args[1], args[2])
    elif len(args) >= 3 and args[0] == "build":
        build(args[1], args[2:])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Builds Rashaqa/Resources/products.json: packaged supermarket products with the
nutrition values printed on their labels, from Open Food Facts (open data, ODbL).

What is kept, best first:
  * everything sold in the Gulf (Kuwait, Saudi Arabia, UAE, Qatar, Bahrain, Oman),
    made by a Gulf brand or scanned in the Gulf: always kept;
  * products with an Arabic name, from any country;
  * products sold in the nearby markets Kuwaiti shops import from (Jordan, Lebanon,
    Egypt, Iraq, Syria, Palestine, Yemen, Turkey);
  * products of the big international brands found on Kuwaiti shelves.
Past the Gulf products the list is ranked (Arabic name, nearby market, brand,
scans) and cut so products.json stays under about 14 MB. The app looks up any
other barcode online.

Run in CI (needs internet). The full Open Food Facts export is streamed once,
grep keeps the lines that may match, and `dump` checks them:

    python3 tools/fetch_products.py needles > needles.txt
    curl -sSfL https://static.openfoodfacts.org/data/openfoodfacts-products.jsonl.gz \
        | gzip -dc | LC_ALL=C grep -F -f needles.txt \
        | python3 tools/fetch_products.py dump - raw-dump.json
    python3 tools/fetch_products.py build products-report.txt raw-*.json.gz

`build` writes Rashaqa/Resources/products.json, or the path in $PRODUCTS_OUT,
and applies tools/local_products.py (Al Faysal bakery, drink flags) last.

The search API (fetch <country|brands> out.json) still works for small updates,
but it stops after 1,000 results a query.

Every product is checked: it needs a name and calories, protein, carbs and fat
per 100 g, and the calories must agree with the macros, so broken entries are
left out. Arabic search words are added for brands and common product words
("KDD" is found with "كي دي دي", "milk" with "حليب").
"""
import gzip
import io
import json
import math
import os
import pathlib
import re
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "Rashaqa" / "Resources" / "products.json"

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import local_products  # noqa: E402  (tools/local_products.py)

UA = "Rashaqa-iOS/1.0 (product list builder)"
FIELDS = ",".join([
    "code", "product_name", "product_name_ar", "product_name_en", "brands",
    "nutriments", "serving_quantity", "product_quantity", "unique_scans_n",
])
SOURCE = "Open Food Facts (ODbL), Gulf and imported products"
# products.json stays under this many bytes; the Gulf products are kept even past it
MAX_BYTES = int(os.environ.get("PRODUCTS_MAX_BYTES", "14100000"))
ALIAS_BYTES = 160_000   # room kept for the barcodes of dropped duplicates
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
# Scans in a Gulf country (Open Food Facts popularity tags such as "top-100-kw-scans-2023").
GULF_CODES = ["kw", "sa", "ae", "qa", "bh", "om"]

# Nearby markets whose goods fill Kuwaiti shelves (country tags as in the export).
NEAR = ["jordan", "lebanon", "egypt", "iraq", "syria", "state-of-palestine", "palestine", "yemen", "turkey"]

# International brands imported to Kuwait (brand tags: lower case, hyphens, no accents).
INTL_BRANDS = """
nestle nescafe nescafe-gold nescafe-dolce-gusto nesquik nestle-fitness fitness cerelac milo maggi
kitkat kit-kat coffee-mate nestle-coffee-mate smarties quality-street after-eight aero nestle-pure-life
pure-life perrier san-pellegrino s-pellegrino acqua-panna vittel nestea nespresso carnation gerber
bear-brand nestle-nido movenpick haagen-dazs nestle-cheerios cheerios shreddies nestle-shreddies
lion nestle-lion
mondelez oreo cadbury cadbury-dairy-milk dairy-milk milka toblerone lu prince tuc belvita ritz chips-ahoy
kraft philadelphia tang trident halls cote-d-or daim cadbury-5-star
mars snickers twix bounty galaxy m-m-s m-ms m-m maltesers milky-way skittles starburst uncle-ben-s
uncle-bens ben-s-original dolmio wrigley wrigley-s orbit hubba-bubba doublemint revels celebrations
ferrero nutella kinder kinder-bueno ferrero-rocher raffaello tic-tac kinder-joy kinder-surprise thorntons
lindt lindor ghirardelli hershey hershey-s hersheys reese-s reeses
pepsi pepsico 7up 7-up seven-up mirinda mountain-dew mtn-dew lay-s lays doritos cheetos ruffles sunbites
tostitos quaker gatorade tropicana sting rockstar walkers kurkure fritos sunchips pringles
coca-cola coke fanta sprite schweppes minute-maid powerade cappy monster monster-energy smartwater
dasani fuze-tea costa costa-coffee red-bull power-horse
kellogg-s kelloggs kellogg special-k coco-pops frosties rice-krispies krave pop-tarts nutri-grain
all-bran crunchy-nut froot-loops cheez-it
general-mills nature-valley betty-crocker old-el-paso lucky-charms cinnamon-toast-crunch pillsbury
green-giant yoplait
lipton knorr hellmann-s hellmanns hellmann best-foods magnum wall-s walls ben-jerry-s cornetto
carte-d-or lipton-ice-tea pg-tips brooke-bond colman-s marmite horlicks
heinz kraft-heinz lea-perrins oscar-mayer kool-aid planters maxwell-house capri-sun caprisun
danone activia actimel danette alpro evian volvic aptamil oikos silk
president lactalis lactel galbani parmalat bel la-vache-qui-rit the-laughing-cow laughing-cow
babybel mini-babybel boursin leerdammer apericube
arla lurpak castello anchor fonterra kerrygold emborg dutch-lady friso nounou
mcvitie-s mcvities digestive britannia parle parle-g loacker bahlsen lotus lotus-biscoff biscoff
bonne-maman st-michel pepperidge-farm ulker eti torku biskrem jacob-s walkers-shortbread kambly
griffin-s arnott-s gullon nabisco keebler
haribo mentos chupa-chups trolli werther-s ricola ritter-sport merci storck guylian godiva patchi
bateel al-nassma
takis jacker kettle tyrrells pop-chips mr-krispers bugles
del-monte libby-s libbys california-garden goody heinz hunt-s hunts campbell-s campbells la-doria
mutti cirio john-west princes geisha al-wadi al-wadi-al-akhdar halwani halwani-bros al-kasih abu-auf
domty juhayna beyti obour-land edita molto chtaura cortas durra maatouk gandour nabil
hammoudeh
pinar sutas tat tamek dimes tukas koska tadim solen sek icim kent elvan saray
weetabix alpen jordans dorset-cereals uncle-tobys
barilla de-cecco divella la-molisana panzani garofalo rummo tilda daawat india-gate kohinoor
royal-umbrella sunwhite abu-kass al-walimah mahmood
kikkoman tabasco nando-s ragu prego bertolli mazola crisco filippo-berio borges carapelli lesieur
muller fage chobani emmi saputo cracker-barrel cathedral-city
rauch ceres innocent ocean-spray welch-s florida-s-natural granini pfanner hohes-c sunquick
fiji voss highland-spring
lavazza illy ahmad-tea twinings tetley dilmah folgers kenco jacobs davidoff tim-hortons
dunkin starbucks
similac enfamil
optimum-nutrition myprotein quest grenade barebells muscletech bsn clif oatly almond-breeze
blue-diamond rude-health
mccain birds-eye al-islami
amul haldiram-s haldirams mtr tata tata-tea tata-sampann aashirvaad bikaji mdh shan
national-foods tapal shezan k-n-s mitchell-s kolson peek-freans mother-dairy sunfeast
dabur priya ahmed-foods mehran laziza rafhan
indomie nissin cup-noodles maruchan nongshim samyang koka lee-kum-kee ayam-brand mamee
sadafco saudia almunajem nada safio al-rawdah aseel al-baker bayara zwan hayat al-jazira
moussy fayrouz barbican holsten dr-pepper canada-dry
""".split()

# Brand → Arabic search words (matched on whole words of the brand or the name).
BRAND_AR = {
    "kdd": "كي دي دي كيدي الكويتية الدنماركية",
    "kuwait danish": "كي دي دي كيدي الكويتية الدنماركية",
    "almarai": "المراعي", "al marai": "المراعي", "marai": "المراعي",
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
    # imported brands
    "haribo": "هاريبو", "tropicana": "تروبيكانا", "del monte": "ديل مونتي", "libby": "ليبيز",
    "libbys": "ليبيز", "starbucks": "ستاربكس", "monster": "مونستر", "mountain dew": "ماونتن ديو",
    "mtn dew": "ماونتن ديو", "alpro": "البرو", "barilla": "باريلا", "arla": "ارلا", "lactel": "لاكتيل",
    "bonne maman": "بون ماما", "britannia": "بريتانيا", "al wadi": "الوادي الاخضر",
    "kerrygold": "كيري جولد", "eti": "ايتي", "torku": "توركو", "sutas": "سوتاش", "tamek": "تاميك",
    "cappy": "كابي", "cerelac": "سيريلاك", "milo": "ميلو", "smarties": "سمارتيز",
    "quality street": "كواليتي ستريت", "aero": "ايرو", "belvita": "بلفيتا", "prince": "برنس",
    "special k": "سبيشل كي", "coco pops": "كوكو بوبس", "frosties": "فروستيز", "cheerios": "تشيريوز",
    "fitness": "فتنس", "ruffles": "رافلز", "kurkure": "كركري", "haldiram": "هلديرام",
    "haldirams": "هلديرام", "parle": "بارلي", "m m s": "ام اند امز", "m ms": "ام اند امز",
    "skittles": "سكيتلز", "chupa chups": "تشوبا تشوبس", "mentos": "منتوس", "schweppes": "شويبس",
    "minute maid": "مينت ميد", "gatorade": "جاتوريد", "powerade": "باوريد", "volvic": "فولفيك",
    "san pellegrino": "سان بيليجرينو", "nespresso": "نسبريسو", "lavazza": "لافازا", "illy": "ايلي",
    "costa": "كوستا", "twinings": "تويننجز", "tetley": "تيتلي", "ahmad tea": "احمد تي",
    "dilmah": "ديلما", "nissin": "نيسين", "samyang": "ساميانج", "kikkoman": "كيكومان",
    "tabasco": "تاباسكو", "nandos": "ناندوز", "borges": "بورجس", "bertolli": "بيرتولي",
    "de cecco": "دي تشيكو", "panzani": "بانزاني", "mccain": "ماكين", "al islami": "الاسلامي",
    "galbani": "جالباني", "babybel": "بيبي بيل", "boursin": "بورسان", "castello": "كاستيلو",
    "campbell": "كامبلز", "campbells": "كامبلز", "milky way": "ميلكي واي", "lion": "لايون",
    "after eight": "افتر ايت", "merci": "ميرسي", "guylian": "جيليان", "godiva": "جوديفا",
    "patchi": "باتشي", "bateel": "باتيل", "biscoff": "بسكوف لوتس", "chips ahoy": "تشيبس اهوي",
    "digestive": "دايجستف", "weetabix": "ويتابكس", "alpen": "البين", "optimum nutrition": "اوبتيموم",
    "quest": "كويست", "grenade": "جرينيد", "barebells": "بيربلز", "clif": "كليف", "oatly": "اوتلي",
    "almond breeze": "الموند بريز", "juhayna": "جهينة", "domty": "دومتي", "edita": "ايديتا",
    "molto": "مولتو", "chtaura": "شتورة", "cortas": "قرطاس", "durra": "دره", "maatouk": "معتوق",
    "gandour": "غندور", "nabil": "نبيل", "hammoudeh": "حمودة", "beyti": "بيتي",
    "obour land": "العبور لاند", "shan": "شان", "tapal": "تابال", "shezan": "شيزان", "tata": "تاتا",
    "capri sun": "كابري سون", "caprisun": "كابري سون", "ceres": "سيريس", "ocean spray": "اوشن سبراي",
    "moussy": "موسي", "fayrouz": "فيروز", "holsten": "هولستن", "dr pepper": "دكتور بيبر",
    "canada dry": "كندا دراي", "actimel": "اكتيميل", "yoplait": "يوبليه", "muller": "مولر",
    "fage": "فاجي", "chobani": "شوباني", "danette": "دانيت", "raffaello": "رافايلو",
    "tic tac": "تيك تاك", "reese": "ريسيز", "reeses": "ريسيز", "wrigley": "ريجلي", "orbit": "اوربت",
    "trident": "ترايدنت", "halls": "هولز", "pop tarts": "بوب تارتس", "rice krispies": "رايس كرسبيز",
    "krave": "كريف", "uncle ben": "انكل بنز", "uncle bens": "انكل بنز", "bens original": "بنز اوريجينال",
    "india gate": "انديا جيت", "daawat": "دعوت", "kohinoor": "كوهينور", "royal umbrella": "رويال امبريلا",
    "sunwhite": "صن وايت", "mutti": "موتي", "ulker": "اولكر", "pinar": "بينار",
    "nestle": "نستله", "coca cola": "كوكاكولا كولا", "monster energy": "مونستر",
}

# How a brand is written after an Arabic product name (default: its first search phrase).
BRAND_SHOW = {"kdd": "كي دي دي", "kuwait danish": "كي دي دي", "coca cola": "كوكاكولا", "coke": "كوكاكولا"}


def plain(text):
    """Lower-case latin words without accents: "Nestlé Süt Çikolatalı" → " nestle sut cikolatali "."""
    s = str(text or "").lower().replace("ı", "i").replace("ß", "ss").replace("æ", "ae") \
        .replace("œ", "oe").replace("ø", "o").replace("'", "").replace("’", "")
    s = "".join(ch for ch in unicodedata.normalize("NFKD", s) if not unicodedata.combining(ch))
    return " " + re.sub(r"\s+", " ", re.sub(r"[^a-z0-9 ]+", " ", s)).strip() + " "


def brand_in_arabic(brand):
    low = plain(brand)
    for key, ar in BRAND_AR.items():
        if f" {key} " in low:
            return BRAND_SHOW.get(key, ar)
    return ""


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
    (r"hazelnuts?", "بندق"), (r"coconut", "جوز الهند"), (r"peach(?:es)?", "خوخ"), (r"apricots?", "مشمش"),
    (r"cherr(?:y|ies)", "كرز"), (r"watermelon", "بطيخ"), (r"guava", "جوافة"), (r"pomegranate", "رمان"),
    (r"berry|berries|blueberr(?:y|ies)|raspberr(?:y|ies)", "توت"), (r"cinnamon", "قرفة"),
    (r"mint", "نعناع"), (r"ginger", "زنجبيل"), (r"cardamom", "هيل"), (r"saffron", "زعفران"),
    (r"thyme|zaatar|zatar", "زعتر"), (r"sesame", "سمسم"), (r"halva|halawa|halwa|helva", "حلاوة"),
    (r"falafel", "فلافل"), (r"mushrooms?", "فطر مشروم"), (r"garlic", "ثوم"), (r"onions?", "بصل"),
    (r"fish", "سمك"), (r"lamb|mutton", "لحم غنم"), (r"chewing gum|gum", "علك علكة"),
    (r"candy|candies|sweets", "حلوى"), (r"jelly", "جلي"), (r"custard", "كاسترد"),
    (r"pudding", "بودينغ"), (r"drinks?", "مشروب"), (r"sparkling", "فوار"),
    # Turkish
    (r"sut|sutlu", "حليب"), (r"peynir|peyniri", "جبن جبنة"), (r"ayran", "لبن عيران"),
    (r"cikolata|cikolatali", "شوكولاتة شوكولاته"), (r"biskuvi|biskuvisi", "بسكويت"),
    (r"gofret", "ويفر"), (r"kek", "كيك"), (r"cips", "شيبس"), (r"tavuk", "دجاج"), (r"sucuk", "سجق"),
    (r"zeytinyagi", "زيت زيتون"), (r"zeytin", "زيتون"), (r"makarna", "معكرونة باستا"),
    (r"pirinc", "رز ارز"), (r"bal", "عسل"), (r"recel", "مربى"), (r"tahin", "طحينة"),
    (r"findik|findikli", "بندق"), (r"lokum", "راحة حلقوم"), (r"ekmek", "خبز"),
    (r"tereyagi|tereyag", "زبدة"), (r"kahve", "قهوة"), (r"cay", "شاي"), (r"domates", "طماطم"),
    (r"salca", "معجون"), (r"nohut", "حمص"), (r"mercimek", "عدس"), (r"fasulye", "فاصوليا"),
    (r"seker", "سكر"), (r"meyve suyu|suyu", "عصير"), (r"kraker", "كراكرز"), (r"dondurma", "ايس كريم"),
    # French
    (r"lait", "حليب"), (r"fromage", "جبن جبنة"), (r"yaourt", "زبادي روب"),
    (r"chocolat", "شوكولاتة شوكولاته"), (r"jus", "عصير"), (r"eau", "ماء مياه"), (r"pain", "خبز"),
    (r"poulet", "دجاج"), (r"riz", "رز ارز"), (r"pates", "معكرونة باستا"), (r"beurre", "زبدة"),
    (r"creme", "كريمة"), (r"miel", "عسل"), (r"confiture", "مربى"), (r"sucre", "سكر"),
    (r"huile", "زيت"), (r"thon", "تونة"), (r"fraises?", "فراولة"), (r"noisettes?", "بندق"),
    (r"amandes?", "لوز"),
]
WORDS_AR = [(re.compile(r"\b(?:" + p + r")\b"), ar) for p, ar in WORDS_AR]

ARABIC = re.compile(r"[؀-ۿ]")
ARABIC_LETTER = re.compile(r"[\u0621-\u064A]")
# Letters of Persian, Urdu and Kurdish (not Arabic): such names are not counted as Arabic names.
NOT_ARABIC = re.compile(r"[\u067E\u0686\u0698\u06AF\u06A9\u06CC\u0679\u0688\u0691\u06BA"
                        r"\u06D2\u06C1\u06BE\u06D5\u06CE\u06C6\u0695\u06B5]")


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
    low = plain(text_en + " " + brand)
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


def new_format(p):
    """Per-100 g values from the newer `nutrition` field: its aggregated set, else an input set,
    as sold, per 100 g/ml or per serving with a known size."""
    nut = p.get("nutrition")
    if not isinstance(nut, dict):
        return {}
    sets = [nut.get("aggregated_set")] + list(nut.get("input_sets") or [])
    for st in sets:
        if not isinstance(st, dict):
            continue
        if str(st.get("preparation") or "as_sold") != "as_sold":
            continue
        per = str(st.get("per") or "").lower()
        if per in ("100g", "100ml", "100 g", "100 ml"):
            factor = 1.0
        elif per == "serving" and (num(st.get("per_quantity")) or 0) > 0:
            factor = 100.0 / num(st["per_quantity"])
        else:
            continue
        nutrients = st.get("nutrients") or {}

        # values from the label or the maker only, not estimates from the ingredients
        nutrients = {k: v for k, v in nutrients.items()
                     if not (isinstance(v, dict) and (v.get("source") or st.get("source")) == "estimate")}

        def grams(key):
            n = nutrients.get(key)
            if isinstance(n, dict):
                v, unit = num(n.get("value")), str(n.get("unit") or "g").lower()
            else:
                v, unit = num(n), "g"
            if v is None:
                return None
            return v * {"mg": 0.001, "µg": 1e-6, "mcg": 1e-6}.get(unit, 1.0) * factor

        def energy(n):
            # the label's value, else the one Open Food Facts worked out from the other unit
            if not isinstance(n, dict):
                return None
            v = num(n.get("value"))
            return v if v is not None else num(n.get("value_computed"))

        def kcal():
            v = energy(nutrients.get("energy-kcal"))
            if v is not None:
                return v * factor
            for key in ("energy-kj", "energy"):
                n = nutrients.get(key)
                v = energy(n)
                if v is not None:
                    v *= factor
                    return v if str(n.get("unit") or "kJ").lower() == "kcal" else v / 4.184
            return None

        out = {"energy-kcal_100g": kcal(), "proteins_100g": grams("proteins"),
               "carbohydrates_100g": grams("carbohydrates"), "fat_100g": grams("fat")}
        if None not in out.values():
            return out
    return {}


def convert(p, stats):
    code = re.sub(r"\D", "", str(p.get("code") or ""))
    if len(code) < 8:
        stats["no barcode"] += 1
        return None
    n = p.get("nutriments") or {}
    if not has_macros(p):
        n = new_format(p) or n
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
    if brand and ARABIC.search(display):
        # "زبادي المراعي" stays as it is; "روب قليل الدسم" becomes "روب قليل الدسم · كي دي دي"
        shown = brand_in_arabic(brand) or brand
        core = shown[2:] if shown.startswith("ال") else shown
        if core.replace(" ", "") not in display.replace(" ", "") and brand.lower() not in display.lower():
            display = display + " · " + shown
    elif brand and plain(brand) not in plain(display):
        display = brand + " " + display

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
    """Only the fields the app and the ranking use, so the raw lists stay small. Values of the
    newer `nutrition` field (the export uses it) become classic per-100 g nutriments here."""
    out = {k: p.get(k) for k in ["code", "product_name", "product_name_ar", "product_name_en", "brands",
                                  "serving_quantity", "product_quantity", "unique_scans_n", "lang"]
           if p.get(k)}
    n = p.get("nutriments") or {}
    out["nutriments"] = {k: n[k] for k in KEEP_NUTRIMENTS if k in n}
    if not has_macros(out) and isinstance(p.get("nutrition"), dict):
        values = new_format(p)
        if values:
            out["nutriments"] = values
    countries = p.get("countries_tags")
    if isinstance(countries, list) and countries:
        out["_nc"] = len(countries)            # how many countries sell it, for the ranking
    return out


MACROS = ["proteins_100g", "carbohydrates_100g", "fat_100g"]


def has_macros(p):
    n = p.get("nutriments") or {}
    return all(k in n for k in MACROS) and ("energy-kcal_100g" in n or "energy_100g" in n)


def merge(old, new):
    """Fills what one copy of a product lacks from another copy (export and search differ)."""
    for k, v in new.items():
        if k in ("nutriments", "nutrition"):
            continue
        if v and not old.get(k):
            old[k] = v
    if not has_macros(old) and has_macros(new):
        old["nutriments"] = new["nutriments"]
    if "nutrition" in new and "nutrition" not in old:
        old["nutrition"] = new["nutrition"]
    return old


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


GULF_TAGS = {"en:" + c for c in COUNTRIES}
NEAR_TAGS = {"en:" + c for c in NEAR}
GULF_BRANDS = set(BRANDS)
IMPORTED = set(INTL_BRANDS) - GULF_BRANDS
GULF_SCANS = re.compile(r"-(?:" + "|".join(GULF_CODES) + r")-scans-")
LABEL_AR = ("generic_name_ar", "abbreviated_product_name_ar", "ingredients_text_ar")
# Every Arabic word has one of these letters; grep looks for them as UTF-8 bytes.
ARABIC_NEEDLES = "ابتثجحخدذرزسشصضطظعغفقكلمنهويةىءأإآؤئ"


def as_list(v):
    return v if isinstance(v, list) else []


def brand_tags(p):
    """Brand tags without a language prefix ("xx:nestle" → "nestle")."""
    return {re.sub(r"^[a-z]{2}:", "", str(t)) for t in as_list(p.get("brands_tags")) if t}


def arabic_name(p):
    if ARABIC_LETTER.search(str(p.get("product_name_ar") or "")):
        return True
    name = str(p.get("product_name") or "")
    return bool(ARABIC_LETTER.search(name)) and not NOT_ARABIC.search(name)


def reasons(p):
    """Why an export line is kept: "gulf" (sold, made or scanned in the Gulf), "ar" (Arabic
    name), "arlabel" (Arabic on the label), "near" (sold in a nearby market), "brand" (an
    imported brand). Empty when it is not wanted."""
    why = []
    countries = set(as_list(p.get("countries_tags")))
    brands = brand_tags(p)
    scans = " ".join(str(t) for t in as_list(p.get("popularity_tags")))
    if countries & GULF_TAGS or brands & GULF_BRANDS or GULF_SCANS.search(scans):
        why.append("gulf")
    if arabic_name(p):
        why.append("ar")
    elif any(ARABIC_LETTER.search(str(p.get(k) or "")) for k in LABEL_AR):
        why.append("arlabel")
    if countries & NEAR_TAGS:
        why.append("near")
    if brands & IMPORTED:
        why.append("brand")
    return why


def needle_list():
    out = [f'"en:{c}"' for c in COUNTRIES + NEAR]
    for b in sorted(GULF_BRANDS | IMPORTED):
        out += [f'"{b}"', f'"xx:{b}"']
    out += [f"-{cc}-scans-" for cc in GULF_CODES]
    out += ['"en:arabic"', "\\u06"]           # Arabic written as JSON escapes (ا ...)
    out += list(ARABIC_NEEDLES)                # Arabic written as UTF-8
    assert all(n.strip() for n in out), "an empty needle would let every line through"
    return out


def needles():
    """Fixed strings for grep (run it with LC_ALL=C so they are matched as bytes). Every wanted
    line holds one of them; grep also lets near misses through, which `dump` leaves out."""
    print("\n".join(needle_list()))


def dump(lines_path, out_path):
    """Keeps the export lines that really are wanted; `-` reads them from stdin."""
    kept, counts, examples = {}, {}, {}
    lines = bad = no_use = 0
    if lines_path == "-":
        src = io.TextIOWrapper(sys.stdin.buffer, encoding="utf-8", errors="replace")
    else:
        src = open(lines_path, encoding="utf-8", errors="replace")
    started = time.time()
    with src as f:
        for line in f:
            lines += 1
            if lines % 200000 == 0:
                print(f"  {lines} lines read, {len(kept)} kept, {int(time.time() - started)}s", flush=True)
            try:
                p = json.loads(line)
            except json.JSONDecodeError:
                bad += 1
                continue
            if not isinstance(p, dict):
                bad += 1
                continue
            why = reasons(p)
            code = str(p.get("code") or "")
            if not why or not code:
                continue
            t = trim(p)
            named = any(t.get(k) for k in ("product_name", "product_name_ar", "product_name_en"))
            if "gulf" not in why and not (named and has_macros(t)):
                no_use += 1                    # could never be shown: no name or no nutrition
                continue
            t["_why"] = why
            kept[code] = t
            for w in why:
                counts[w] = counts.get(w, 0) + 1
                ex = examples.setdefault(w, [])
                if len(ex) < 5 and named:
                    ex.append(f"{code} {t.get('product_name_ar') or t.get('product_name') or t.get('product_name_en')}"
                              f" | {t.get('brands', '')}")
    readable = sum(1 for x in kept.values() if has_macros(x))
    print(f"export: {lines} candidate lines, {bad} bad, {no_use} without a name or nutrition left out")
    print(f"export: {len(kept)} products kept, {readable} with nutrition values that can be read")
    print("export: by reason: " + ", ".join(f"{k}={v}" for k, v in counts.items()))
    for w, ex in examples.items():
        print(f"  {w}: " + " ; ".join(ex))
    pathlib.Path(out_path).write_text(json.dumps({
        "part": "dump",
        "per_query": {f"export: {k}": v for k, v in counts.items()},
        "products": list(kept.values())}, ensure_ascii=False), encoding="utf-8")


def read_raw(path):
    opener = gzip.open if str(path).endswith(".gz") else open
    with opener(path, "rt", encoding="utf-8") as f:
        return json.load(f)


# Ranking of the products from outside the Gulf (the Gulf ones are always kept).
BASE = {"ar": 6.0, "arlabel": 5.0, "near": 4.0, "brand": 3.0}
SIZE = re.compile(r"(?<!\w)\d+(?:[.,]\d+)?\s*(?:x\s*\d+(?:[.,]\d+)?\s*)?"
                  r"(?:g|gr|gm|grs|grams?|kg|kgs|ml|l|lt|ltr|litres?|liters?|cl|oz|fl\.? ?oz|pcs?|pieces?|pack"
                  r"|غ|غم|جم|جرام|غرام|كغ|كجم|كيلو|مل|ملل|لتر|حبة|حبات)?(?!\w)", re.I)


def english(p):
    return bool(p.get("product_name_en")) or (p.get("lang") == "en" and bool(p.get("product_name")))


def priority(p, why):
    """Arabic name first, then nearby markets, then imported brands; scans, an English name
    and being sold in more countries move a product up."""
    bases = sorted((BASE[w] for w in why if w in BASE), reverse=True)
    if not bases:
        return 0.0
    score = bases[0] + 0.5 * (len(bases) - 1)
    score += math.log2(1 + max(0.0, num(p.get("unique_scans_n")) or 0.0))
    score += 0.3 * min(num(p.get("_nc")) or 1.0, 6.0)
    return score + (1.0 if english(p) else 0.0)


def name_key(f):
    return re.sub(r"[^\w]+", " ", f["n"].lower()).strip(), f["k"]


def loose_key(f):
    """The same product in another pack size: same name without sizes, brand and values."""
    name = re.sub(r"[^\w]+", " ", SIZE.sub(" ", f["n"].lower())).strip()
    return name, (f.get("b") or "").lower(), f["k"], f["p"], f["cb"], f["f"]


def packed_size(f):
    size = len(json.dumps(f, ensure_ascii=False, separators=(",", ":")).encode("utf-8")) + 1
    return size + (9 if local_products.is_liquid(f.get("n"), f.get("e")) else 0)   # ,"l":true


def build(report_path, raw_paths):
    out_path = pathlib.Path(os.environ.get("PRODUCTS_OUT") or OUT)
    raw, per_query = {}, {}
    # the export is the most complete and newest, so it goes first
    raw_paths = sorted(raw_paths, key=lambda x: "dump" not in pathlib.Path(x).name)
    for path in raw_paths:
        data = read_raw(path)
        per_query.update(data.get("per_query") or {})
        for p in data.get("products") or []:
            code = str(p.get("code") or "")
            if code:
                raw[code] = merge(raw[code], p) if code in raw else p

    stats = {k: 0 for k in ["no barcode", "missing nutrition", "impossible values",
                            "calories do not match macros", "no name", "duplicate",
                            "same product in another size", "imported brand without an English name",
                            "over the size limit"]}
    gulf, others = [], []
    for p in raw.values():
        why = p.get("_why") or ["gulf"]       # the older search downloads are all Gulf searches
        if "gulf" in why:
            gulf.append((-(num(p.get("unique_scans_n")) or 0), p, why))
        elif why == ["brand"] and not english(p) and (num(p.get("_nc")) or 0) < 3:
            stats["imported brand without an English name"] += 1
        else:
            others.append((-priority(p, why), p, why))
    gulf.sort(key=lambda t: t[0])
    others.sort(key=lambda t: t[0])

    budget = MAX_BYTES - 200 - ALIAS_BYTES - sum(packed_size(f) for f in local_products.al_faysal())
    foods, reason, used, full = [], {}, 0, False
    seen_codes, seen_names, seen_loose = set(), set(), set()
    # a dropped duplicate's barcode still finds the product that was kept (offline scans)
    kept_by_name, kept_by_loose, alias = {}, {}, {}
    for group, items in (("gulf", gulf), ("others", others)):
        for _, p, why in items:
            if group == "others" and full:
                stats["over the size limit"] += 1   # ranked best first: the rest is cut too
                continue
            f = convert(p, stats)
            if not f:
                continue
            code, nk, lk = f["id"][4:].lstrip("0"), name_key(f), loose_key(f)
            if code in seen_codes or nk in seen_names:
                stats["duplicate"] += 1
                if code and code not in seen_codes and nk in kept_by_name:
                    alias.setdefault(code, kept_by_name[nk])
                continue
            if group == "others" and lk in seen_loose:
                stats["same product in another size"] += 1
                if code and code not in seen_codes and lk in kept_by_loose:
                    alias.setdefault(code, kept_by_loose[lk])
                continue
            size = packed_size(f)
            if group == "others" and used + size > budget:
                full = True
                stats["over the size limit"] += 1
                continue
            seen_codes.add(code)
            seen_names.add(nk)
            seen_loose.add(lk)
            kept_by_name.setdefault(nk, f["id"])
            kept_by_loose.setdefault(lk, f["id"])
            used += size
            foods.append(f)
            reason[f["id"]] = "gulf" if group == "gulf" else next((w for w in BASE if w in why), "brand")

    foods = local_products.apply(foods)       # Al Faysal bakery first, drink flags on every product
    ids = {f["id"] for f in foods}
    alias = {c: i for c, i in sorted(alias.items()) if i in ids and c not in seen_codes}
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps({"source": SOURCE, "built": time.strftime("%Y-%m-%d"), "products": foods,
                                    "alias": alias},
                                   ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    size = out_path.stat().st_size
    if size > MAX_BYTES:
        print(f"::warning::products.json is {size} bytes, over the {MAX_BYTES} byte limit (Gulf products alone)")

    by_reason = {}
    for r in reason.values():
        by_reason[r] = by_reason.get(r, 0) + 1
    lines = [f"{len(foods)} products kept of {len(raw)} downloaded", "",
             "kept by reason: " + ", ".join(f"{k}={v}" for k, v in by_reason.items())
             + f", al faysal={sum(1 for f in foods if f['id'].startswith('alfaysal-'))}", "",
             "per query: " + ", ".join(f"{k}={v}" for k, v in per_query.items()), "",
             "left out: " + ", ".join(f"{k}={v}" for k, v in stats.items()), "",
             f"with an Arabic name: {sum(1 for f in foods if ARABIC.search(f['n']))}",
             f"with Arabic search words: {sum(1 for f in foods if f.get('s'))}",
             f"with a pack or serving size: {sum(1 for f in foods if 'u' in f)}",
             f"drinks (per 100 ml): {sum(1 for f in foods if f.get('l'))}",
             f"barcodes of dropped duplicates that find a kept product: {len(alias)}",
             f"estimated values: {sum(1 for f in foods if f.get('x'))}",
             f"file size: {size // 1024} KB ({size} bytes, limit {MAX_BYTES})", ""]

    def show(f):
        return (f"   {f['id']} | {f['n']} | {f.get('b', '')} | {f['k']} kcal p{f['p']} c{f['cb']} f{f['f']}"
                f" | {f.get('u', '')} {f.get('g', '')} | {'l ' if f.get('l') else ''}{f.get('s', '')}")

    for probe in ["kdd", "almarai", "nadec", "al safi", "baladna", "puck", "lusine", "oman", "al faysal",
                  "nutella", "kinder", "pringles", "ulker", "juhayna", "al wadi", "nido"]:
        hits = [f for f in foods if probe in (f.get("b", "") + " " + f.get("e", "")).lower()]
        lines.append(f"--- {probe}: {len(hits)}")
        lines += [show(f) for f in hits[:12]]
    for r in ["ar", "arlabel", "near", "brand"]:
        picked = [f for f in foods if reason.get(f["id"]) == r]
        lines.append(f"--- best {r} products from outside the Gulf: {len(picked)}")
        lines += [show(f) for f in picked[:25]]
        if picked:
            lines.append("   last kept: " + show(picked[-1]).strip())
    lines.append("--- first 40 in the file")
    lines += [show(f) for f in foods[:40]]
    pathlib.Path(report_path).write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(lines[:16]))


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

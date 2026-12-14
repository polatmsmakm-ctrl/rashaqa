import Foundation

/// «المراجع»: the sources the guide is based on, cited as published (in English).
enum GuideReferences {
    static func blocks() -> [GuideBlock] {
        var b: [GuideBlock] = []
        b += intro()
        b += nutrition()
        b += training()
        b += health()
        return b
    }

    private static func intro() -> [GuideBlock] {
        let b: [GuideBlock] = [
            .paragraph("بُنيت أرقام الدليل على مواقف علمية رسمية ومراجعات منهجية وتجارب منشورة في مجلات محكّمة. تُذكر المراجع هنا كما نُشرت."),
        ]
        return b
    }

    private static func nutrition() -> [GuideBlock] {
        let b: [GuideBlock] = [
            .heading("التغذية والطاقة"),
            .source("Mifflin MD, St Jeor ST, Hill LA, Scott BJ, Daugherty SA, Koh YO. A new predictive equation for resting energy expenditure in healthy individuals. Am J Clin Nutr. 1990;51(2):241–247."),
            .source("Jäger R, Kerksick CM, Campbell BI, et al. International Society of Sports Nutrition position stand: protein and exercise. J Int Soc Sports Nutr. 2017;14:20."),
            .source("Morton RW, Murphy KT, McKellar SR, et al. A systematic review, meta-analysis and meta-regression of the effect of protein supplementation on resistance training-induced gains in muscle mass and strength in healthy adults. Br J Sports Med. 2018;52(6):376–384."),
            .source("Helms ER, Aragon AA, Fitschen PJ. Evidence-based recommendations for natural bodybuilding contest preparation: nutrition and supplementation. J Int Soc Sports Nutr. 2014;11:20."),
            .source("Iraki J, Fitschen P, Espinar S, Helms E. Nutrition recommendations for bodybuilders in the off-season: a narrative review. Sports (Basel). 2019;7(7):154."),
            .source("Hall KD, Ayuketah A, Brychta R, et al. Ultra-processed diets cause excess calorie intake and weight gain: an inpatient randomized controlled trial of ad libitum food intake. Cell Metab. 2019;30(1):67–77."),
        ]
        return b
    }

    private static func training() -> [GuideBlock] {
        let b: [GuideBlock] = [
            .heading("التمرين"),
            .source("American College of Sports Medicine. Position stand: Progression models in resistance training for healthy adults. Med Sci Sports Exerc. 2009;41(3):687–708."),
            .source("Schoenfeld BJ, Ogborn D, Krieger JW. Dose-response relationship between weekly resistance training volume and increases in muscle mass: a systematic review and meta-analysis. J Sports Sci. 2017;35(11):1073–1082."),
            .source("Schoenfeld BJ, Grgic J, Ogborn D, Krieger JW. Strength and hypertrophy adaptations between low- vs. high-load resistance training: a systematic review and meta-analysis. J Strength Cond Res. 2017;31(12):3508–3523."),
            .source("Schoenfeld BJ, Grgic J, Van Every DW, Plotkin DL. Loading recommendations for muscle strength, hypertrophy, and local endurance: a re-examination of the repetition continuum. Sports (Basel). 2021;9(2):32."),
            .source("Bull FC, Al-Ansari SS, Biddle S, et al. World Health Organization 2020 guidelines on physical activity and sedentary behaviour. Br J Sports Med. 2020;54(24):1451–1462."),
        ]
        return b
    }

    private static func health() -> [GuideBlock] {
        let b: [GuideBlock] = [
            .heading("المكملات وصحة المرأة"),
            .source("Kreider RB, Kalman DS, Antonio J, et al. International Society of Sports Nutrition position stand: safety and efficacy of creatine supplementation in exercise, sport, and medicine. J Int Soc Sports Nutr. 2017;14:18."),
            .source("Guest NS, VanDusseldorp TA, Nelson MT, et al. International Society of Sports Nutrition position stand: caffeine and exercise performance. J Int Soc Sports Nutr. 2021;18(1):1."),
            .source("McNulty KL, Elliott-Sale KJ, Dolan E, et al. The effects of menstrual cycle phase on exercise performance in eumenorrheic women: a systematic review and meta-analysis. Sports Med. 2020;50(10):1813–1827."),
            .source("Mountjoy M, Sundgot-Borgen JK, Burke LM, et al. IOC consensus statement on relative energy deficiency in sport (RED-S): 2018 update. Br J Sports Med. 2018;52(11):687–697."),
            .warning("هذا الدليل للتثقيف العام وليس استشارة طبية، ولا يغني عن الطبيب أو أخصائية التغذية."),
        ]
        return b
    }
}

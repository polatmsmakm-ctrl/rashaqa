import Foundation

/// Who the app is talking to. The texts address a woman by default and a man when the
/// profile's sex is male. Store keeps `isMale` up to date whenever the profile changes; the
/// onboarding sets it while she or he picks a sex.
enum Gender {
    static var isMale = false
}

/// The wording for the person using the app: the feminine text, or the masculine one when the
/// profile is male. Example: `gw("ابدئي", "ابدأ")`, `gw("وصلتِ إلى هدفكِ", "وصلتَ إلى هدفك")`.
func gw(_ female: String, _ male: String) -> String {
    Gender.isMale ? male : female
}

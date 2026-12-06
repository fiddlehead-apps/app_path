import Foundation

/// "City keys": country code plus `cityWithContext(.short)` from the fixed-locale geocode,
/// lowercased, without accents or punctuation. "Porto" in Portugal → `pt|porto`;
/// "Cupertino, CA" → `us|cupertino ca`. A change of device language never creates a second city.
public enum CityKey {
    public static func make(countryCode: String, city: String) -> String {
        let posix = Locale(identifier: "en_US_POSIX")
        let folded = city.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: posix)
            .lowercased()
        let cleaned = folded.unicodeScalars.map { CharacterSet.punctuationCharacters.contains($0) ? " " : String($0) }
            .joined()
        let words = cleaned.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return "\(countryCode.lowercased())|\(words)"
    }
}

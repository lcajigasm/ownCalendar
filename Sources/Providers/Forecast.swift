// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

public struct Forecast: Codable {
  public struct Days: Codable {
    enum CodingKeys: String, CodingKey {
      case time, sunrise, sunset
      case highs = "temperature_2m_max"
      case lows = "temperature_2m_min"
      case rainChance = "precipitation_probability_max"
    }
    public let time: [String]
    public let highs: [Double?], lows: [Double?],
      rainChance: [Double?]
    public let sunrise: [String?], sunset: [String?]
  }
  public let daily: Days
  public func description(_ i: Int) -> String {
    guard daily.time.indices.contains(i), daily.highs.indices.contains(i),
      daily.lows.indices.contains(i),
      daily.rainChance.indices.contains(i), daily.sunrise.indices.contains(i),
      daily.sunset.indices.contains(i)
    else { return "Datos incompletos" }
    func format(_ n: Double?) -> String { n.map { String(format: "%.0f", $0) } ?? "—" }
    let low = format(daily.lows[i])
    let high = format(daily.highs[i])
    let rain = format(daily.rainChance[i])
    let rise = String((daily.sunrise[i] ?? "—").suffix(5))
    let set = String((daily.sunset[i] ?? "—").suffix(5))
    return
      "\(daily.time[i])   \(low)–\(high) °C   ·   \(rain) % lluvia   ·   ↑ \(rise)   ↓ \(set)   "
      + Self.moon(daily.time[i])
  }
  public static func moon(_ day: String) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone(secondsFromGMT: 0)
    f.dateFormat = "yyyy-MM-dd"
    guard let date = f.date(from: day) else { return "" }
    let age = (date.timeIntervalSince1970 + 43200 - 947_182_440) / 86400 / 29.530588853
    let index = Int(((age - floor(age)) * 8).rounded()) % 8
    return ["🌑", "🌒", "🌓", "🌔", "🌕", "🌖", "🌗", "🌘"][index]
  }
}

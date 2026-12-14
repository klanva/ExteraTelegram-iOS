import Foundation

public struct ExteraResolvedPill: Identifiable, Equatable {
    public let id: String
    public let title: String
    public let value: String
    public let symbolName: String
    public let accentHex: String
    public let tapURL: String
}

/// Real exteraGram 13.2.2 Pill Stack Engine (built-in Weather/Rates + Custom JSON API Pills).
public final class ExteraPillStackEngine: ObservableObject {
    public static let shared = ExteraPillStackEngine()

    @Published public private(set) var pills: [ExteraResolvedPill] = []
    @Published public private(set) var isRefreshing: Bool = false

    private init() {}

    @MainActor
    public func refreshAll(prefs: ExteraPreferences = ExteraConfigStore.shared.preferences) async {
        guard prefs.pillStackEnabled else {
            pills = []
            return
        }
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        var resolved: [ExteraResolvedPill] = []

        // 1. Live Weather Pill (Open-Meteo, zero API key)
        if let weather = await fetchWeather(lat: prefs.weatherLat, lon: prefs.weatherLon, city: prefs.weatherCity) {
            resolved.append(weather)
        }

        // 2. Custom API Pills (`pillStackCustom`)
        for pill in prefs.customPills where pill.isEnabled {
            if let value = await fetchJSONPath(urlString: pill.apiURL, dotPath: pill.jsonPath) {
                resolved.append(
                    ExteraResolvedPill(
                        id: pill.id,
                        title: pill.title,
                        value: "\(pill.prefix)\(value)\(pill.suffix)",
                        symbolName: pill.symbolName,
                        accentHex: pill.accentHex,
                        tapURL: pill.tapURL
                    )
                )
            }
        }

        guard !Task.isCancelled, ExteraConfigStore.shared.preferences.pillStackEnabled else { return }
        self.pills = resolved
    }

    private func fetchWeather(lat: Double, lon: Double, city: String) async -> ExteraResolvedPill? {
        let urlStr = "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current_weather=true"
        guard let url = URL(string: urlStr) else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cw = json["current_weather"] as? [String: Any],
              let temp = cw["temperature"] as? Double else {
            return nil
        }
        let rounded = Int(round(temp))
        let sign = rounded > 0 ? "+" : ""
        return ExteraResolvedPill(
            id: "builtin-weather",
            title: city,
            value: "\(sign)\(rounded)°C",
            symbolName: rounded <= 0 ? "snowflake" : "cloud.sun.fill",
            accentHex: rounded <= 0 ? "#38BDF8" : "#F59E0B",
            tapURL: ""
        )
    }

    public func fetchJSONPath(urlString: String, dotPath: String) async -> String? {
        guard let url = URL(string: urlString) else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let obj = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }
        return Self.extractDotPath(from: obj, path: dotPath)
    }

    public static func extractDotPath(from root: Any, path: String) -> String? {
        var current: Any = root
        for part in path.split(separator: ".").map(String.init) {
            if let dict = current as? [String: Any], let next = dict[part] {
                current = next
            } else if let arr = current as? [Any], let idx = Int(part), arr.indices.contains(idx) {
                current = arr[idx]
            } else {
                return nil
            }
        }
        if let num = current as? Double {
            return String(format: "%.2f", num)
        }
        if let num = current as? Int {
            return "\(num)"
        }
        if let str = current as? String {
            return str
        }
        return nil
    }
}

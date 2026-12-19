import Foundation
import CoreText
#if canImport(UIKit)
import UIKit
#endif

public struct ExteraFontPreset: Identifiable, Codable, Equatable {
    public var id: String { family }
    public let family: String
    public let category: String
    public let sampleText: String
    public let isMonospace: Bool

    public init(family: String, category: String, sampleText: String = "Съешь ещё этих мягких булок 123", isMonospace: Bool = false) {
        self.family = family
        self.category = category
        self.sampleText = sampleText
        self.isMonospace = isMonospace
    }
}

public struct ExteraInstalledFont: Identifiable, Codable, Equatable {
    public var id: String { postScriptName }
    public let family: String
    public let postScriptName: String
    public let fileName: String
    public let weight: String
}

/// Custom Fonts Engine (exteraGram 13.4.6):
/// - Downloads real `.ttf` fonts from Google Fonts (`fonts.googleapis.com/css2`)
/// - Imports local `.ttf` / `.otf` files via iOS Files
/// - Dynamically registers fonts via `CTFontManagerRegisterFontsForURL` and syncs to `Display/Font.swift`
public final class ExteraFontsEngine: ObservableObject {
    public static let shared = ExteraFontsEngine()

    public static let googleFontsCatalog: [ExteraFontPreset] = [
        ExteraFontPreset(family: "Inter", category: "Без засечек"),
        ExteraFontPreset(family: "Manrope", category: "Без засечек"),
        ExteraFontPreset(family: "Montserrat", category: "Геометрический"),
        ExteraFontPreset(family: "Rubik", category: "Округлый"),
        ExteraFontPreset(family: "Nunito", category: "Округлый"),
        ExteraFontPreset(family: "Comfortaa", category: "Округлый"),
        ExteraFontPreset(family: "PT Sans", category: "Классика"),
        ExteraFontPreset(family: "Ubuntu", category: "Гуманистический"),
        ExteraFontPreset(family: "Roboto", category: "Без засечек"),
        ExteraFontPreset(family: "JetBrains Mono", category: "Моноширинный", isMonospace: true),
        ExteraFontPreset(family: "Fira Code", category: "Моноширинный", isMonospace: true),
        ExteraFontPreset(family: "Playfair Display", category: "С засечками"),
        ExteraFontPreset(family: "Caveat", category: "Рукописный")
    ]

    private let defaults: UserDefaults
    private let installedKey = "exteragram.native.customfonts.installed.v1"

    @Published public private(set) var installedFonts: [ExteraInstalledFont] = []
    @Published public private(set) var isDownloading = false
    @Published public private(set) var lastStatus: String?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        loadInstalled()
    }

    public var fontsDirectory: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("ExteraFonts", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    public func registerAllSavedFontsOnLaunch() {
        for item in installedFonts {
            let url = fontsDirectory.appendingPathComponent(item.fileName)
            if FileManager.default.fileExists(atPath: url.path) {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }

    public func activateFont(family: String, fallback: String? = nil) {
        ExteraConfigStore.shared.preferences.customFontFamily = family
        if let fallback {
            ExteraConfigStore.shared.preferences.customFontFallback = fallback
        }
        NotificationCenter.default.post(name: Notification.Name("ExteraCustomFontDidChange"), object: nil)
        lastStatus = family.isEmpty ? "Возвращён системный шрифт SF Pro" : "Активный шрифт: \(family)"
    }

    public func reportError(_ message: String) {
        lastStatus = message
    }

    public func resetToSystemFont() {
        activateFont(family: "", fallback: "")
    }

    /// Imports a local `.ttf` / `.otf` file copied from iOS Files.
    @discardableResult
    public func importLocalFont(from sourceURL: URL) -> Result<ExteraInstalledFont, Error> {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }
        do {
            let ext = sourceURL.pathExtension.isEmpty ? "ttf" : sourceURL.pathExtension.lowercased()
            let safeName = "\(UUID().uuidString.prefix(8))_\(sourceURL.deletingPathExtension().lastPathComponent).\(ext)"
            let destURL = fontsDirectory.appendingPathComponent(safeName)
            if FileManager.default.fileExists(atPath: destURL.path) {
                try FileManager.default.removeItem(at: destURL)
            }
            try FileManager.default.copyItem(at: sourceURL, to: destURL)
            return registerFontFile(at: destURL, fallbackFamily: sourceURL.deletingPathExtension().lastPathComponent)
        } catch {
            return .failure(error)
        }
    }

    /// Downloads a font family (Regular + Bold if available) directly from Google Fonts CSS2 API.
    @MainActor
    public func downloadGoogleFont(family: String) async {
        isDownloading = true
        lastStatus = "Загрузка \(family) из Google Fonts…"
        defer { isDownloading = false }

        let encoded = family.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? family
        guard let cssURL = URL(string: "https://fonts.googleapis.com/css2?family=\(encoded):wght@400;600;700&display=swap") else {
            lastStatus = "Некорректное имя шрифта"
            return
        }
        var req = URLRequest(url: cssURL)
        // Request TTF instead of WOFF2 so CoreText registers it natively without conversion!
        req.setValue("Mozilla/4.0 (compatible; MSIE 8.0; Windows NT 6.1)", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 15

        do {
            let (cssData, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let css = String(data: cssData, encoding: .utf8) else {
                lastStatus = "Google Fonts недоступен"
                return
            }

            let pattern = #"url\((https://fonts\.gstatic\.com/[^)]+\.(?:ttf|otf))\)"#
            guard let rx = try? NSRegularExpression(pattern: pattern) else { return }
            let matches = rx.matches(in: css, range: NSRange(css.startIndex..<css.endIndex, in: css))
            var downloaded = 0
            var resolvedFamily = family
            var seenURLs = Set<String>()

            for m in matches {
                guard let r = Range(m.range(at: 1), in: css) else { continue }
                let rawURL = String(css[r])
                guard seenURLs.insert(rawURL).inserted, let fontURL = URL(string: rawURL) else { continue }
                let (fontData, fontResp) = try await URLSession.shared.data(from: fontURL)
                guard let fhttp = fontResp as? HTTPURLResponse, (200..<300).contains(fhttp.statusCode),
                      !fontData.isEmpty else { continue }
                let ext = fontURL.pathExtension.isEmpty ? "ttf" : fontURL.pathExtension
                let cleanFamily = family.replacingOccurrences(of: " ", with: "_")
                let destURL = fontsDirectory.appendingPathComponent("\(cleanFamily)_\(downloaded).\(ext)")
                try fontData.write(to: destURL, options: .atomic)
                if case .success(let installed) = registerFontFile(at: destURL, fallbackFamily: family) {
                    resolvedFamily = installed.family
                    downloaded += 1
                }
                if downloaded >= 3 { break }
            }

            if downloaded > 0 {
                activateFont(family: resolvedFamily)
                lastStatus = "Установлен и активирован «\(resolvedFamily)» (\(downloaded) начерт.)"
            } else {
                lastStatus = "Не удалось извлечь TTF для «\(family)»"
            }
        } catch {
            lastStatus = "Ошибка загрузки: \(error.localizedDescription)"
        }
    }

    private func registerFontFile(at url: URL, fallbackFamily: String) -> Result<ExteraInstalledFont, Error> {
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        guard let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              let first = descs.first else {
            return .failure(NSError(domain: "ExteraFonts", code: 2, userInfo: [NSLocalizedDescriptionKey: "Файл не является корректным шрифтом TTF/OTF"]))
        }
        let psName = (CTFontDescriptorCopyAttribute(first, kCTFontNameAttribute) as? String) ?? fallbackFamily
        let family = (CTFontDescriptorCopyAttribute(first, kCTFontFamilyNameAttribute) as? String) ?? fallbackFamily
        let style = (CTFontDescriptorCopyAttribute(first, kCTFontStyleNameAttribute) as? String) ?? "Regular"

        let item = ExteraInstalledFont(
            family: family,
            postScriptName: psName,
            fileName: url.lastPathComponent,
            weight: style
        )
        if !installedFonts.contains(where: { $0.postScriptName == psName }) {
            installedFonts.append(item)
            saveInstalled()
        }
        return .success(item)
    }

    public func removeFont(_ item: ExteraInstalledFont) {
        let url = fontsDirectory.appendingPathComponent(item.fileName)
        CTFontManagerUnregisterFontsForURL(url as CFURL, .process, nil)
        try? FileManager.default.removeItem(at: url)
        installedFonts.removeAll { $0.postScriptName == item.postScriptName }
        saveInstalled()
        if ExteraConfigStore.shared.preferences.customFontFamily == item.family &&
            !installedFonts.contains(where: { $0.family == item.family }) {
            resetToSystemFont()
        }
    }

    private func loadInstalled() {
        if let data = defaults.data(forKey: installedKey),
           let decoded = try? JSONDecoder().decode([ExteraInstalledFont].self, from: data) {
            self.installedFonts = decoded
        }
    }

    private func saveInstalled() {
        if let data = try? JSONEncoder().encode(installedFonts) {
            defaults.set(data, forKey: installedKey)
        }
    }
}

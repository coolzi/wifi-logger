import Foundation

guard (2...3).contains(CommandLine.arguments.count),
      let app = Bundle(path: CommandLine.arguments[1]) else {
    fatalError("Expected the built Wi-Fi Logger GUI app and optionally its source Resources directory.")
}

func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(1)
    }
}

let supported = ["ar", "bn", "en", "es", "fr", "hi", "id", "pt", "ru", "ur", "zh-Hans"]
require(Set(app.localizations) == Set(supported), "Expected all eleven languages in the GUI app.")
require(app.developmentLocalization == "ru", "Expected Russian as the fallback language.")
for (preference, expected) in [
    ("ar-SA", "ar"), ("bn-BD", "bn"), ("en-GB", "en"), ("es-MX", "es"), ("fr-CA", "fr"),
    ("hi-IN", "hi"), ("id-ID", "id"), ("pt-BR", "pt"), ("ru-RU", "ru"), ("ur-PK", "ur"), ("zh-CN", "zh-Hans"),
] {
    require(Bundle.preferredLocalizations(from: app.localizations, forPreferences: [preference]).first == expected,
            "Expected \(preference) to select \(expected).")
}

guard let resources = app.resourceURL else { fatalError("The app resources are missing.") }
let sourceResources = CommandLine.arguments.count == 3
    ? URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true) : nil

for language in supported {
    let directory = resources.appendingPathComponent("\(language).lproj", isDirectory: true)
    let expectedTables: Set<String> = language == "ru" ? ["InfoPlist.strings"]
        : ["InfoPlist.strings", "Localizable.strings", "Help.strings"]
    let bundledTables = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        .filter { $0.hasSuffix(".strings") }
    require(Set(bundledTables) == expectedTables, "Unexpected tables in \(language).lproj.")
}

func catalog(_ table: String, language: String) throws -> [String: String] {
    let path = "\(language).lproj/\(table).strings"
    let file = resources.appendingPathComponent(path)
    let data = try Data(contentsOf: file)
    if let sourceResources {
        let source = try? Data(contentsOf: sourceResources.appendingPathComponent(path))
        require(data == source, "Bundled table differs from source or source is missing: \(path).")
    }
    let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
    guard let strings = plist as? [String: String] else {
        fatalError("Invalid \(language)/\(table).strings")
    }
    return strings
}

let arguments = try NSRegularExpression(pattern: "%(?:[0-9]+\\$)?(?:@|lld)")
func placeholders(_ value: String) -> [String] {
    arguments.matches(in: value, range: NSRange(value.startIndex..<value.endIndex, in: value)).map {
        (value as NSString).substring(with: $0.range)
    }
}

for table in ["Localizable", "Help", "InfoPlist"] {
    let english = try catalog(table, language: "en")
    for language in supported where language != "en" && (language != "ru" || table == "InfoPlist") {
        let translated = try catalog(table, language: language)
        require(Set(english.keys) == Set(translated.keys), "Key mismatch in \(language)/\(table).strings.")
        for (key, value) in english {
            guard let translation = translated[key] else { fatalError("Missing \(language) key \(key)") }
            require(!translation.isEmpty, "Empty translation in \(language)/\(table).strings for \(key).")
            require(placeholders(translation) == placeholders(value),
                    "Placeholder mismatch in \(language)/\(table).strings for \(key).")
        }
    }
}

let colorLegendHelp = "RSSI — уровень сигнала. Значение −55 дБм означает более сильный сигнал, чем −70 дБм. "
    + "Чем выше SNR, тем лучше сигнал различим на фоне шума. Пороги качества доступны под графиком в разделе **«Как читать цвета»**."
for language in supported where language != "ru" {
    let ui = try catalog("Localizable", language: language)
    let help = try catalog("Help", language: language)
    guard let legend = ui["Как читать цвета"], let instructions = help[colorLegendHelp] else {
        fatalError("Missing color legend in \(language).")
    }
    require(instructions.contains("**\(legend)**"), "Color legend label differs between Help and the UI in \(language).")
}

for language in ["ar", "ur"] {
    let ui = try catalog("Localizable", language: language)
    let result = ui["Скачивание %@ Мбит/с · Отдача %@ Мбит/с · %@ RPM"] ?? ""
    require(result.components(separatedBy: "\u{2066}%@ Mbps\u{2069}").count == 3,
            "Keep each throughput value with its unit in \(language).")
    require(result.contains("\u{2066}%@ RPM\u{2069}"), "Keep responsiveness with its unit in \(language).")
}
let urduLegend = try catalog("Help", language: "ur")[colorLegendHelp] ?? ""
require(urduLegend.hasPrefix("\u{200F}"), "Keep the Urdu paragraph right-to-left when it starts with RSSI.")
for example in ["−55 dBm", "−70 dBm"] {
    require(urduLegend.contains("\u{2066}\(example)\u{2069}"),
            "Keep the minus sign and unit with \(example) in Urdu help.")
}

let englishUI = try catalog("Localizable", language: "en")
for (key, value) in [
    ("Сводка", "Overview"),
    ("Чтобы показать имя сети, приложению нужен доступ к геолокации.",
     "Wi-Fi Logger needs location access to show the network name."),
    ("Начните запись, чтобы увидеть, когда пропадает связь и как меняется сигнал.",
     "Start recording to see when Wi-Fi drops and how the signal changes."),
    ("Без ответа за период: %lld", "No replies in this period: %lld"),
    ("Начать запись", "Start Recording"),
    ("Сбросить и начать", "Reset and Start"),
    ("Замеры Wi-Fi", "Wi-Fi Measurements"),
    ("Графики", "Charts"),
    ("Правая ось", "Right Axis"),
    ("Выкл.", "Off"),
    ("RTT до шлюза", "Gateway RTT"),
    ("Шлюз не ответил", "Gateway did not reply"),
    ("Время пробы · %@", "Probe Time · %@"),
    ("%@ мс", "%@ ms"),
    ("Проверить скорость интернета", "Check Internet Speed"),
    ("Тест нагружает интернет-канал.", "This test can temporarily slow down your internet connection."),
    ("Идёт проверка скорости интернета…", "Testing internet speed…"),
    ("Не удалось измерить скорость интернета. Проверьте подключение и повторите попытку.",
     "Couldn’t measure internet speed. Check your connection and try again."),
    ("Начало проверки скорости интернета", "Internet speed test started"),
    ("Конец проверки скорости интернета", "Internet speed test ended"),
    ("дБм", "dBm"),
] {
    require(englishUI[key] == value,
            "Missing English UI translation for \(key).")
}

let help = try catalog("Help", language: "en")
require(help["Записать замеры"] == "Record Wi-Fi Measurements", "Missing English help article title.")
let chartControlsHelp = "В разделе **«Графики»** включите нужные показатели. RSSI и шум читаются по левой шкале. "
    + "В группе **«Правая ось»** выберите RTT, SNR, PHY или «Выкл.». Курсор и диапазон времени общие."
require(help[chartControlsHelp]?.contains("Under **Right Axis**, choose RTT, SNR, PHY, or Off.") == true,
        "Missing English right-axis selection instructions in help.")

let permissions = try catalog("InfoPlist", language: "en")
for permission in ["NSLocationUsageDescription", "NSLocationWhenInUseUsageDescription"] {
    require(permissions[permission]?.contains("access point") == true,
            "Missing English location permission explanation for \(permission).")
}
let localNetworkKey = "NSLocalNetworkUsageDescription"
require((app.infoDictionary?[localNetworkKey] as? String)?.isEmpty == false,
        "Missing Local Network usage description in Info.plist.")
require(permissions[localNetworkKey]?.contains("Wi-Fi gateway") == true,
        "Missing English Local Network explanation for Wi-Fi gateway measurement.")
let russianPermissions = try catalog("InfoPlist", language: "ru")
require(russianPermissions[localNetworkKey]?.contains("шлюз") == true,
        "Missing Russian Local Network explanation for Wi-Fi gateway measurement.")

print("All eleven GUI languages and their expected strings, help, and permission descriptions are bundled.")

import Foundation

struct BusEntry: Identifiable {
    var id: String { route + "|" + dest + "|" + etas.map { String(Int($0.timeIntervalSince1970)) }.joined(separator: ",") }
    var route: String
    var dest: String
    var operatorName: String
    var remark: String = ""
    var etas: [Date] = []

    var hasEta: Bool { !etas.isEmpty }
    var firstEta: Date { etas.first ?? .distantFuture }
}

struct ExpectedRoute {
    let route: String
    let dest: String
    let operatorName: String
}

enum RouteData {
    static let westExpected: [ExpectedRoute] = [
        .init(route: "52X", dest: "屯門巿中心", operatorName: "九巴"),
        .init(route: "53", dest: "元朗 形點", operatorName: "九巴"),
        .init(route: "61M", dest: "屯門(海榮路)", operatorName: "九巴"),
        .init(route: "61P", dest: "掃管笏", operatorName: "九巴"),
        .init(route: "252", dest: "掃管笏(循環線)", operatorName: "九巴"),
        .init(route: "252S", dest: "屯門(置樂花園)", operatorName: "九巴"),
        .init(route: "252X", dest: "屯門(置樂花園)", operatorName: "九巴"),
        .init(route: "261X", dest: "粉嶺(祥華)", operatorName: "九巴"),
        .init(route: "N252", dest: "屯門(三聖邨)", operatorName: "九巴"),
        .init(route: "952", dest: "屯門(置樂花園)", operatorName: "城巴"),
        .init(route: "952C", dest: "掃管笏", operatorName: "城巴"),
        .init(route: "962", dest: "屯門(龍門居)", operatorName: "城巴"),
        .init(route: "N952", dest: "屯門(置樂花園)", operatorName: "城巴"),
        .init(route: "N962", dest: "屯門(龍門居)", operatorName: "城巴"),
        .init(route: "A33", dest: "機場(地面運輸中心)", operatorName: "龍運"),
        .init(route: "NA52", dest: "國泰城", operatorName: "龍運"),
        .init(route: "K51", dest: "富泰", operatorName: "港鐵巴士")
    ]

    static let eastExpected: [ExpectedRoute] = [
        .init(route: "52P", dest: "旺角(柏景灣)", operatorName: "九巴"),
        .init(route: "52X", dest: "旺角(柏景灣)", operatorName: "九巴"),
        .init(route: "53", dest: "荃灣(如心廣場)", operatorName: "九巴"),
        .init(route: "61M", dest: "荔景(北)", operatorName: "九巴"),
        .init(route: "61P", dest: "荃灣站", operatorName: "九巴"),
        .init(route: "252", dest: "屯門公路轉車站", operatorName: "九巴"),
        .init(route: "252B", dest: "尖沙咀", operatorName: "九巴"),
        .init(route: "252S", dest: "觀塘碼頭", operatorName: "九巴"),
        .init(route: "252X", dest: "藍田站", operatorName: "九巴"),
        .init(route: "261B", dest: "九龍站", operatorName: "九巴"),
        .init(route: "261X", dest: "青發街簡約公屋", operatorName: "九巴"),
        .init(route: "952", dest: "銅鑼灣(摩頓台)", operatorName: "城巴"),
        .init(route: "952C", dest: "太古(康怡廣場)", operatorName: "城巴"),
        .init(route: "952P", dest: "銅鑼灣(摩頓台)", operatorName: "城巴"),
        .init(route: "962", dest: "銅鑼灣(摩頓台)", operatorName: "城巴"),
        .init(route: "N952", dest: "銅鑼灣(摩頓台)", operatorName: "城巴"),
        .init(route: "N962", dest: "銅鑼灣(摩頓台)", operatorName: "城巴"),
        .init(route: "A33", dest: "屯門公路轉車站", operatorName: "龍運"),
        .init(route: "NA52", dest: "屯門公路轉車站(九龍方向)", operatorName: "龍運"),
        .init(route: "K51", dest: "大欖", operatorName: "港鐵巴士")
    ]

    static let ctbWest = ["952", "952C", "962", "N952", "N962"]
    static let ctbEast = ["952", "952C", "952P", "962", "N952", "N962"]
}

struct WeatherState {
    var tempText: String?
    var icon: Int = -1
    var raining = false
    var heavyRain = false
    var cloudy = false
}

struct TrafficLine {
    var text: String
    var level: Int // 0 grey, 1 green, 2 yellow, 3 red
}

enum HKTime {
    static let timeZone = TimeZone(identifier: "Asia/Hong_Kong")!

    static func calendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal
    }

    static func string(_ date: Date, format: String) -> String {
        let f = DateFormatter()
        f.timeZone = timeZone
        f.locale = Locale(identifier: "zh_HK")
        f.dateFormat = format
        return f.string(from: date)
    }
}

// MARK: - 股市自選（港股／美股，Yahoo Finance 延遲報價）
struct StockItem: Codable, Identifiable, Equatable {
    var symbol: String // Yahoo 代號，例：0700.HK、AAPL、^HSI
    var name: String   // 顯示名，例：騰訊控股 0700、Apple AAPL、恒生指數
    var id: String { symbol }
}

struct StockQuote {
    var symbol: String
    var name: String // API 回傳名稱（longName／shortName），可能為空
    var price: Double
    var change: Double
    var changePercent: Double
    var currency: String
    var isIndex: Bool

    /// 升跌方向：1 升、-1 跌、0 平（以顯示 2 位小數為準）
    var direction: Int {
        if change >= 0.005 { return 1 }
        if change <= -0.005 { return -1 }
        return 0
    }

    /// 走馬燈一段文字，例：「騰訊控股 0700 HK$347.20 ▼2.20 (-0.63%) ◆ 」
    /// 指數無貨幣符號，例：「恒生指數 22,227.41 ▼196.99 (-0.88%) ◆ 」
    func tickerText(displayName: String) -> String {
        let arrow = direction > 0 ? "▲" : (direction < 0 ? "▼" : "—")
        let pct = direction == 0
            ? "0.00%"
            : String(format: "%+.2f%%", changePercent)
        return "\(displayName) \(currencyPrefix)\(Self.format(price)) "
            + "\(arrow)\(Self.format(abs(change))) (\(pct)) ◆ "
    }

    private var currencyPrefix: String {
        if isIndex { return "" }
        switch currency {
        case "HKD": return "HK$"
        case "USD": return "US$"
        case "": return ""
        default: return currency + " "
        }
    }

    /// 千分位＋2 位小數，例：22,227.41
    static func format(_ value: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return f.string(from: NSNumber(value: value))
            ?? String(format: "%.2f", value)
    }
}

enum StockData {
    static let defaultStocks: [StockItem] = [
        StockItem(symbol: "^HSI", name: "恒生指數"),
        StockItem(symbol: "0700.HK", name: "騰訊控股 0700"),
        StockItem(symbol: "9988.HK", name: "阿里巴巴 9988"),
        StockItem(symbol: "0005.HK", name: "匯豐控股 0005"),
        StockItem(symbol: "^DJI", name: "道瓊斯指數"),
        StockItem(symbol: "^IXIC", name: "納斯達克指數"),
        StockItem(symbol: "AAPL", name: "Apple AAPL"),
        StockItem(symbol: "NVDA", name: "NVIDIA NVDA")
    ]

    /// 顯示用號碼：0700.HK→0700、BRK-B→BRK.B、AAPL→AAPL
    static func displayCode(_ symbol: String) -> String {
        if symbol.hasSuffix(".HK") {
            return String(symbol.dropLast(3))
        }
        return symbol.replacingOccurrences(of: "-", with: ".")
    }

    /// 用戶輸入 → Yahoo 代號；唔合格式回 nil。
    /// 港股：700／0700／0700.HK → 0700.HK（純數字補零至 4 位，5 位原樣）
    /// 美股：AAPL／BRK.B／AAPL.US → AAPL／BRK-B（「.」轉「-」）
    /// 指數：^HSI 原樣；HSI／DJI／IXIC／NDQ 亦可
    static func normalizeSymbol(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !s.isEmpty, !s.contains(" ") else { return nil }

        if s.hasPrefix("^") {
            let rest = String(s.dropFirst())
            guard !rest.isEmpty,
                  rest.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" })
            else { return nil }
            return s
        }

        switch s {
        case "HSI": return "^HSI"
        case "DJI": return "^DJI"
        case "IXIC", "NDQ": return "^IXIC"
        default: break
        }

        if s.hasSuffix(".HK") {
            let base = String(s.dropLast(3))
            guard let padded = paddedHKCode(base) else { return nil }
            return padded + ".HK"
        }
        if s.hasSuffix(".US") {
            let base = String(s.dropLast(3))
            guard isValidUSSymbol(base) else { return nil }
            return base.replacingOccurrences(of: ".", with: "-")
        }
        if s.allSatisfy({ $0.isNumber }) {
            guard let padded = paddedHKCode(s) else { return nil }
            return padded + ".HK"
        }
        guard isValidUSSymbol(s) else { return nil }
        return s.replacingOccurrences(of: ".", with: "-")
    }

    /// 港股號碼補零至 4 位（1–5 位數字，5 位原樣）
    private static func paddedHKCode(_ s: String) -> String? {
        guard !s.isEmpty, s.count <= 5, s.allSatisfy({ $0.isNumber }) else { return nil }
        return String(repeating: "0", count: max(0, 4 - s.count)) + s
    }

    /// 美股代號：字母開頭，之後容許字母／數字／「.」／「-」，尾唔可以係符號
    private static func isValidUSSymbol(_ s: String) -> Bool {
        guard let first = s.first, first.isLetter,
              let last = s.last, last.isLetter || last.isNumber
        else { return false }
        return s.allSatisfy {
            $0.isLetter || $0.isNumber || $0 == "." || $0 == "-"
        }
    }
}

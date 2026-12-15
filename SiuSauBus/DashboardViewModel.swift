import Foundation
import AVFoundation
import AudioToolbox

@MainActor
final class DashboardViewModel: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published var westEntries: [BusEntry] = []
    @Published var eastEntries: [BusEntry] = []
    @Published var hasData = false
    @Published var isRefreshing = false
    @Published var statusText = ""
    @Published var updatedText = "最後更新 —"
    @Published var tempText = "--°C"
    @Published var holidayText = "距離下個公眾假期：\n載入緊…"
    @Published var weather = WeatherState()

    @Published var trafficKowloon = TrafficLine(text: "往九龍（旺角）載入緊…", level: 0)
    @Published var trafficTuenMun = TrafficLine(text: "往屯門（市中心）載入緊…", level: 0)
    @Published var trafficNews = "交通消息載入緊…"
    @Published var trafficUpdatedText = ""
    @Published var newsTitles: [String] = []
    @Published var newsFailed = false
    @Published var favourites: Set<String> = []
    @Published var soundOn = true
    @Published var stocks: [StockItem] = []
    @Published var stockQuotes: [String: StockQuote] = [:]
    @Published var stocksFailed = false

    private var fetching = false
    private var trafficFetching = false
    private var newsFetching = false
    private var stocksFetching = false
    private var hasTraffic = false
    private var lastSuccess: Date?

    // 聲音提示狀態
    private var alertedEta: [String: Date] = [:] // 身份 -> 已提示班次 ETA
    private let synthesizer = AVSpeechSynthesizer()
    private var speechQueue: [String] = []
    private var speaking = false
    private var foreground = true
    private var lastAlertCheck = Date.distantPast

    override init() {
        super.init()
        stocks = Self.loadStocks()
        favourites = Set(UserDefaults.standard.stringArray(forKey: "favourites") ?? [])
        soundOn = UserDefaults.standard.object(forKey: "soundOn") as? Bool ?? true
        synthesizer.delegate = self
    }

    // MARK: - 喜愛路線 + 尚餘 5 分鐘到站聲音提示
    static func favouriteKey(direction: Int, entry e: BusEntry) -> String {
        "\(direction)|\(e.operatorName)|\(e.route)|\(e.dest)"
    }

    func isFavourite(direction: Int, entry e: BusEntry) -> Bool {
        favourites.contains(Self.favouriteKey(direction: direction, entry: e))
    }

    func toggleFavourite(direction: Int, entry e: BusEntry) {
        let key = Self.favouriteKey(direction: direction, entry: e)
        if favourites.contains(key) {
            favourites.remove(key)
            alertedEta[key] = nil // 取消後再加入，如已尚餘 5 分鐘內會即刻提示
        } else {
            favourites.insert(key)
        }
        UserDefaults.standard.set(Array(favourites), forKey: "favourites")
        checkAlerts(force: true) // 啱啱加入而該車已尚餘 5 分鐘內，即刻提示一次
    }

    func setSoundOn(_ on: Bool) {
        soundOn = on
        UserDefaults.standard.set(on, forKey: "soundOn")
        if !on { stopSpeech() } else { checkAlerts(force: true) }
    }

    func setForeground(_ active: Bool) {
        foreground = active
        if active { checkAlerts(force: true) } else { stopSpeech() } // 去背景唔好偷偷播
    }

    /// 純邏輯（同 Android 一致）：已喜愛、開聲、ETA 顯示 5 分鐘或以下（<360 秒、未過期太耐）、
    /// 同一班車未提示過（ETA 同上次提示相差 <=90 秒當同一班，跳動唔重播）。
    static func shouldAlert(isFav: Bool, sound: Bool, eta: Date, now: Date,
                            lastAlertedEta: Date?) -> Bool {
        guard isFav, sound else { return false }
        let diff = eta.timeIntervalSince(now)
        guard diff < 360, diff > -120 else { return false }
        if let last = lastAlertedEta, eta.timeIntervalSince(last) <= 90 { return false }
        return true
    }

    /// 尚餘分鐘（跟畫面顯示一致，1...5）：顯示 5 就係尚餘 5 分鐘。
    static func alertMinutes(eta: Date, now: Date) -> Int {
        let mins = Int(eta.timeIntervalSince(now) / 60)
        return min(5, max(1, mins))
    }

    static func alertMinutesText(eta: Date, now: Date) -> String {
        let mins = alertMinutes(eta: eta, now: now)
        return mins >= 5 ? "尚餘5分鐘" : "尚餘約\(mins)分鐘"
    }

    /// 語音內容：正常跌到顯示 5 分鐘講「尚餘5分鐘到站」；
    /// 首次發現已少過 5 分鐘就講實際尚餘約幾多分鐘。
    static func alertSpeech(route: String, dest: String, eta: Date, now: Date) -> String {
        "\(route)往\(dest)\(alertMinutesText(eta: eta, now: now))到站"
    }

    /// 檢查兩個方向所有喜愛路線；多條同時觸發排隊逐句播。
    func checkAlerts(now: Date = Date(), force: Bool = false) {
        guard foreground, hasData else { return }
        if !force, now.timeIntervalSince(lastAlertCheck) < 5 { return }
        lastAlertCheck = now
        alertedEta = alertedEta.filter { now.timeIntervalSince($0.value) <= 600 }
        for (dir, list) in [(0, westEntries), (1, eastEntries)] {
            for e in list where e.hasEta {
                let key = Self.favouriteKey(direction: dir, entry: e)
                let eta = e.etas[0]
                if Self.shouldAlert(isFav: favourites.contains(key), sound: soundOn,
                                    eta: eta, now: now, lastAlertedEta: alertedEta[key]) {
                    alertedEta[key] = eta
                    enqueueSpeech(Self.alertSpeech(route: e.route, dest: e.dest, eta: eta, now: now))
                }
            }
        }
    }

    private func enqueueSpeech(_ text: String) {
        guard soundOn, foreground else { return }
        speechQueue.append(text)
        playNext()
    }

    /// 逐句播：先提示音，隔一陣先廣東話語音；無 zh-HK 語音就只播提示音。
    private func playNext() {
        guard !speaking, !speechQueue.isEmpty, foreground, soundOn else { return }
        speaking = true
        let text = speechQueue.removeFirst()
        AudioServicesPlaySystemSound(1057) // 提示音
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self else { return }
            guard self.foreground, self.soundOn else { self.speaking = false; return }
            if let voice = AVSpeechSynthesisVoice(language: "zh-HK") {
                let utterance = AVSpeechUtterance(string: text)
                utterance.voice = voice
                utterance.rate = 0.48
                self.synthesizer.speak(utterance)
            } else {
                AudioServicesPlaySystemSound(1057)
                self.speaking = false
                self.playNext()
            }
        }
    }

    private func stopSpeech() {
        speechQueue.removeAll()
        speaking = false
        synthesizer.stopSpeaking(at: .immediate)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                           didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.speaking = false; self.playNext() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                           didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.speaking = false; self.playNext() }
    }

    func entries(direction: Int) -> [BusEntry] {
        direction == 0 ? westEntries : eastEntries
    }

    // MARK: - 巴士＋天氣＋假期（每 30 秒）
    func refresh() async {
        if fetching { return }
        fetching = true
        isRefreshing = true
        defer {
            fetching = false
            isRefreshing = false
        }

        var west: [BusEntry] = []
        var east: [BusEntry] = []
        var okCount = 0
        var totalCount = 0

        // 平行查詢：九巴／龍運 4 個站牌、城巴逐路線、K51
        await withTaskGroup(of: (Bool, [BusEntry], [BusEntry]).self) { group in
            func add(_ work: @escaping () async throws -> ([BusEntry], [BusEntry])) {
                totalCount += 1
                group.addTask {
                    do {
                        let r = try await work()
                        return (true, r.0, r.1)
                    } catch {
                        return (false, [], [])
                    }
                }
            }
            add { (try await APIService.fetchKmb(stopId: "B714B480F96C22D5"), []) }
            add { (try await APIService.fetchKmb(stopId: "CE16398D20C49547"), []) }
            add { ([], try await APIService.fetchKmb(stopId: "BF7FD3BC4994EBE5")) }
            add { ([], try await APIService.fetchKmb(stopId: "B715BB8D43DADED0")) }
            for route in RouteData.ctbWest {
                add { (try await APIService.fetchCtb(stopId: "001899", route: route, expectDir: "I"), []) }
            }
            for route in RouteData.ctbEast {
                add { ([], try await APIService.fetchCtb(stopId: "001892", route: route, expectDir: "O")) }
            }
            add {
                let r = try await APIService.fetchK51()
                return (r.west, r.east)
            }
            for await result in group {
                if result.0 { okCount += 1 }
                west.append(contentsOf: result.1)
                east.append(contentsOf: result.2)
            }
        }

        // 天氣＋假期（失敗唔影響巴士）
        if let w = try? await APIService.fetchWeather() {
            weather = w
            if let t = w.tempText { tempText = t }
        }
        if let h = try? await APIService.fetchHoliday(), let h {
            holidayText = h
        }

        if okCount > 0 {
            westEntries = Self.mergeExpected(api: west, expected: RouteData.westExpected)
            eastEntries = Self.mergeExpected(api: east, expected: RouteData.eastExpected)
            hasData = true
            lastSuccess = Date()
            updatedText = "最後更新 " + HKTime.string(Date(), format: "HH:mm:ss")
            statusText = okCount < totalCount ? "⚠ 部分路線資料未能更新，顯示其餘最新資料" : ""
            checkAlerts(force: true)
        } else {
            let time = lastSuccess.map { HKTime.string($0, format: "HH:mm:ss") } ?? "—"
            statusText = "⚠ 網絡連接失敗" + (hasData
                ? "，顯示 \(time) 嘅舊資料" : "，請檢查網絡後再更新")
            if !hasData {
                westEntries = Self.mergeExpected(api: [], expected: RouteData.westExpected)
                eastEntries = Self.mergeExpected(api: [], expected: RouteData.eastExpected)
                hasData = true
            }
        }
    }

    /// 合併 API 結果與預期路線；同一路線相同 ETA 去重。
    static func mergeExpected(api: [BusEntry], expected: [ExpectedRoute]) -> [BusEntry] {
        var byKey: [String: BusEntry] = [:]
        var order: [String] = []
        for e in api {
            let key = e.route + "|" + e.dest
            if byKey[key] == nil {
                byKey[key] = e
                order.append(key)
            } else {
                for t in e.etas where !(byKey[key]?.etas.contains(t) ?? true) {
                    byKey[key]?.etas.append(t)
                }
                if byKey[key]?.remark.isEmpty == true, !e.remark.isEmpty {
                    byKey[key]?.remark = e.remark
                }
            }
        }
        var dedup: [String: BusEntry] = [:]
        var dedupOrder: [String] = []
        for key in order {
            guard var e = byKey[key] else { continue }
            e.etas.sort()
            let dedupKey = e.route + "|" + e.etas.map { String(Int($0.timeIntervalSince1970)) }
                .joined(separator: ",")
            if dedup[dedupKey] == nil {
                let existsWithEta = dedup.values.contains { $0.route == e.route && $0.hasEta }
                if e.hasEta || !existsWithEta {
                    dedup[dedupKey] = e
                    dedupOrder.append(dedupKey)
                }
            }
        }
        var result = dedupOrder.compactMap { dedup[$0] }
        for exp in expected where !result.contains(where: { $0.route == exp.route }) {
            result.append(BusEntry(route: exp.route, dest: exp.dest,
                                   operatorName: exp.operatorName))
        }
        return result.filter { e in
            e.hasEta || !result.contains { $0.route == e.route && $0.hasEta }
        }
    }

    // MARK: - 交通消息（每 3 分鐘）
    func refreshTraffic() async {
        if trafficFetching { return }
        trafficFetching = true
        defer { trafficFetching = false }

        var ok = 0
        var partial = false
        do {
            trafficKowloon = try await APIService.fetchTdas(
                endLat: 22.3193, endLong: 114.1694, label: "往九龍（旺角）")
            ok += 1
        } catch { partial = true }
        do {
            trafficTuenMun = try await APIService.fetchTdas(
                endLat: 22.3915, endLong: 113.9760, label: "往屯門（市中心）")
            ok += 1
        } catch { partial = true }
        do {
            trafficNews = try await APIService.fetchTrafficNews()
            ok += 1
        } catch { partial = true }

        if ok > 0 {
            hasTraffic = true
            trafficUpdatedText = HKTime.string(Date(), format: "HH:mm") + " 更新"
            if partial {
                trafficNews += "（部分交通資料未能更新）"
            }
        } else if !hasTraffic {
            trafficKowloon = TrafficLine(text: "往九龍 交通資料未能更新", level: 0)
            trafficTuenMun = TrafficLine(text: "往屯門 交通資料未能更新", level: 0)
            trafficNews = "⚠ 交通消息連接失敗，稍後自動重試"
        }
        // 全部失敗但有舊資料：保留舊顯示，唔虛構
    }

    // MARK: - 交通走馬燈（香港電台交通消息，每 5 分鐘）
    func refreshNews() async {
        if newsFetching { return }
        newsFetching = true
        defer { newsFetching = false }
        do {
            let titles = try await APIService.fetchNewsTitles()
            if !titles.isEmpty {
                newsTitles = titles
                newsFailed = false
            }
        } catch {
            // 失敗保留舊消息繼續捲；首次失敗先顯示提示
            if newsTitles.isEmpty {
                newsFailed = true
            }
        }
    }

    // MARK: - 股市自選（UserDefaults 持久保存，key "stocks"）
    /// 無 key 用預設清單；刪晒存空陣列，唔會回復預設。
    private static func loadStocks() -> [StockItem] {
        guard let data = UserDefaults.standard.data(forKey: "stocks") else {
            return StockData.defaultStocks
        }
        guard let decoded = try? JSONDecoder().decode([StockItem].self, from: data) else {
            return StockData.defaultStocks
        }
        return decoded
    }

    private func saveStocks() {
        if let data = try? JSONEncoder().encode(stocks) {
            UserDefaults.standard.set(data, forKey: "stocks")
        }
    }

    func addStock(_ item: StockItem) {
        guard !stocks.contains(where: { $0.symbol == item.symbol }) else { return }
        stocks.append(item)
        saveStocks()
    }

    func removeStock(symbol: String) {
        stocks.removeAll { $0.symbol == symbol }
        stockQuotes[symbol] = nil
        if stocks.isEmpty { stocksFailed = false }
        saveStocks()
    }

    func removeStocks(at offsets: IndexSet) {
        let symbols = offsets.map { stocks[$0].symbol }
        stocks.remove(atOffsets: offsets)
        for symbol in symbols {
            stockQuotes[symbol] = nil
        }
        if stocks.isEmpty { stocksFailed = false }
        saveStocks()
    }

    // MARK: - 股市報價（每 2 分鐘，平行查詢）
    /// 個別失敗保留舊值／略過；全部失敗保留舊片段，
    /// 首次全部失敗先顯示提示。
    func refreshStocks() async {
        if stocksFetching { return }
        let symbols = stocks.map { $0.symbol }
        if symbols.isEmpty {
            stockQuotes = [:]
            stocksFailed = false
            return
        }
        stocksFetching = true
        defer { stocksFetching = false }

        var fetched: [String: StockQuote] = [:]
        await withTaskGroup(of: (String, StockQuote?).self) { group in
            for symbol in symbols {
                group.addTask {
                    (symbol, try? await APIService.fetchQuote(symbol: symbol))
                }
            }
            for await (symbol, quote) in group {
                if let quote {
                    fetched[symbol] = quote
                }
            }
        }

        // 只保留仍在自選清單嘅舊值，再用新報價覆蓋
        let currentSymbols = Set(stocks.map { $0.symbol })
        var merged = stockQuotes.filter { currentSymbols.contains($0.key) }
        for (symbol, quote) in fetched where currentSymbols.contains(symbol) {
            merged[symbol] = quote
        }
        stockQuotes = merged
        if fetched.isEmpty {
            if merged.isEmpty {
                stocksFailed = true
            }
            // 有舊報價：保留舊片段繼續捲，唔顯示失敗提示
        } else {
            stocksFailed = false
        }
    }
}

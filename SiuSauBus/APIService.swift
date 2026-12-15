import Foundation

/// 官方公開 API（同 Android v1.1 相同來源、站號同判斷邏輯）。
enum APIService {
private static func request(_ urlString: String, method: String = "GET",
body: Data? = nil, timeout: TimeInterval = 8) -> URLRequest {
var req = URLRequest(url: URL(string: urlString)!, timeoutInterval: timeout)
req.httpMethod = method
req.setValue("SiuSauBus/1.5 (iOS)", forHTTPHeaderField: "User-Agent")
if let body {
req.httpBody = body
req.setValue("application/json", forHTTPHeaderField: "Content-Type")
req.setValue("application/json", forHTTPHeaderField: "Accept")
}
return req
}

private static func getData(_ urlString: String) async throws -> Data {
let (data, _) = try await URLSession.shared.data(for: request(urlString))
return data
}

private static func getJSON(_ urlString: String) async throws -> [String: Any] {
let data = try await getData(urlString)
return (try JSONSerialization.jsonObject(with: data) as? [String: Any])?? [:]
}

private static func postJSON(_ urlString: String, body: [String: Any],
timeout: TimeInterval = 8) async throws -> [String: Any] {
let bodyData = try JSONSerialization.data(withJSONObject: body)
let (data, _) = try await URLSession.shared.data(
for: request(urlString, method: "POST", body: bodyData, timeout: timeout))
return (try JSONSerialization.jsonObject(with: data) as? [String: Any])?? [:]
}

static func parseISODate(_ s: String) -> Date? {
let f = ISO8601DateFormatter()
f.formatOptions = [.withInternetDateTime]
if let d = f.date(from: s) { return d}
f.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
return f.date(from: s)
}

private static func operatorName(route: String, fallback: String) -> String {
if route == "A33" || route == "NA52" { return "龍運"}
if route == "K51" { return "港鐵巴士"}
return fallback
}

// MARK: - 九巴／龍運
static func fetchKmb(stopId: String) async throws -> [BusEntry] {
let json = try await getJSON(
"https://data.etabus.gov.hk/v1/transport/kmb/stop-eta/\(stopId)")
guard let data = json["data"] as? [[String: Any]] else { return []}
var map: [String: BusEntry] = [:]
var order: [String] = []
for r in data {
let route = r["route"] as? String?? ""
let dest = r["dest_tc"] as? String?? ""
if route.isEmpty { continue}
let key = route + "|" + dest
if map[key] == nil {
map[key] = BusEntry(route: route, dest: dest,
operatorName: operatorName(route: route, fallback: "九巴"))
order.append(key)
}
if let etaStr = r["eta"] as? String, let eta = parseISODate(etaStr),
!(map[key]?.etas.contains(eta)?? true) {
map[key]?.etas.append(eta)
}
if let rmk = (r["rmk_tc"] as? String)?.trimmingCharacters(in:.whitespaces),
!rmk.isEmpty, map[key]?.remark.isEmpty == true {
map[key]?.remark = rmk
}
}
return order.compactMap { key in
guard var e = map[key] else { return nil}
e.etas.sort()
return e
}
}

// MARK: - 城巴
static func fetchCtb(stopId: String, route: String, expectDir: String) async throws -> [BusEntry] {
let json = try await getJSON(
"https://rt.data.gov.hk/v2/transport/citybus/eta/CTB/\(stopId)/\(route)")
guard let data = json["data"] as? [[String: Any]] else { return []}
var entry: BusEntry?
for r in data {
guard (r["dir"] as? String) == expectDir else { continue}
if entry == nil {
entry = BusEntry(route: route, dest: r["dest_tc"] as? String?? "",
operatorName: "城巴")
}
if let etaStr = r["eta"] as? String, let eta = parseISODate(etaStr),
!(entry?.etas.contains(eta)?? true) {
entry?.etas.append(eta)
}
if let rmk = (r["rmk_tc"] as? String)?.trimmingCharacters(in:.whitespaces),
!rmk.isEmpty, entry?.remark.isEmpty == true {
entry?.remark = rmk
}
}
guard var e = entry else { return []}
e.etas.sort()
return [e]
}

// MARK: - 港鐵巴士 K51（回傳 west, east）
static func fetchK51() async throws -> (west: [BusEntry], east: [BusEntry]) {
let json = try await postJSON(
"https://rt.data.gov.hk/v1/transport/mtr/bus/getSchedule",
body: ["language": "zh", "routeName": "K51"])
var west: [BusEntry] = []
var east: [BusEntry] = []
let now = Date()
for s in (json["busStop"] as? [[String: Any]])?? [] {
let id = s["busStopId"] as? String?? ""
let isWest = id == "K51-D070" // 小秀上村，往富泰
let isEast = id == "K51-U200" // 小秀村，往大欖
guard isWest || isEast else { continue}
var e = BusEntry(route: "K51", dest: isWest? "富泰": "大欖",
operatorName: "港鐵巴士")
for b in (s["bus"] as? [[String: Any]])?? [] {
guard let sec = Int(b["arrivalTimeInSecond"] as? String?? ""),
sec < 108000 else { continue}
let eta = now.addingTimeInterval(TimeInterval(sec))
if!e.etas.contains(eta) { e.etas.append(eta)}
if (b["isDelayed"] as? String) == "1", e.remark.isEmpty {
e.remark = "延誤"
}
if let rmk = (b["busRemark"] as? String)?
.trimmingCharacters(in:.whitespaces),
!rmk.isEmpty, e.remark.isEmpty {
e.remark = rmk
}
}
e.etas.sort()
if isWest { west.append(e)} else { east.append(e)}
}
return (west, east)
}

// MARK: - 天文台 rhrread
static func fetchWeather() async throws -> WeatherState {
let json = try await getJSON(
"https://data.weather.gov.hk/weatherAPI/opendata/weather.php?dataType=rhrread&lang=tc")
var state = WeatherState()
if let temp = json["temperature"] as? [String: Any],
let arr = temp["data"] as? [[String: Any]] {
for p in arr where (p["place"] as? String) == "屯門" {
if let v = p["value"] as? Int { state.tempText = "\(v)°C"}
else if let v = p["value"] as? Double { state.tempText = "\(Int(v))°C"}
}
}
if let icons = json["icon"] as? [Int], let first = icons.first {
state.icon = first
}
var rainMax = 0.0
if let rainfall = json["rainfall"] as? [String: Any],
let arr = rainfall["data"] as? [[String: Any]] {
for p in arr where (p["place"] as? String) == "屯門" {
if let v = p["max"] as? Double { rainMax = v}
else if let v = p["max"] as? Int { rainMax = Double(v)}
}
}
// icon 53/54=驟雨、62=微雨、63=雨、64=大雨、65=雷暴；60/61/76/83/84=多雲
let iconRain = [53, 54, 62, 63, 64, 65].contains(state.icon)
state.raining = iconRain || rainMax > 0
state.heavyRain = state.icon == 64 || state.icon == 65 || rainMax >= 10
state.cloudy = [60, 61, 76, 83, 84].contains(state.icon)
return state
}

// MARK: - 1823 公眾假期
static func fetchHoliday() async throws -> String? {
let data = try await getData("https://www.1823.gov.hk/common/ical/tc.ics")
let ics = String(data: data, encoding:.utf8)?? ""
let cal = HKTime.calendar()
let today = cal.startOfDay(for: Date())
var bestDate: Date?
var bestName: String?
var curDate: Date?
var curName: String?
let df = DateFormatter()
df.timeZone = HKTime.timeZone
df.dateFormat = "yyyyMMdd"
for raw in ics.components(separatedBy: "\n") {
let line = raw.trimmingCharacters(in:.whitespacesAndNewlines)
if line.hasPrefix("DTSTART"), let colon = line.lastIndex(of: ":") {
let v = String(line[line.index(after: colon)...])
curDate = v.count >= 8? df.date(from: String(v.prefix(8))): nil
} else if line.hasPrefix("SUMMARY:") {
curName = String(line.dropFirst("SUMMARY:".count))
.trimmingCharacters(in:.whitespaces)
} else if line == "END:VEVENT" {
if let d = curDate, let n = curName, d >= today,
bestDate == nil || d < bestDate! {
bestDate = d
bestName = n
}
curDate = nil
curName = nil
}
}
guard let d = bestDate, let n = bestName else { return nil}
let days = cal.dateComponents([.day], from: today, to: cal.startOfDay(for: d)).day?? 0
if days == 0 { return "今日係公眾假期：\n\(n)"}
return "距離下個公眾假期：\n\(n)還有\(days)天"
}

// MARK: - 運輸署 TDAS 行車時間
static func fetchTdas(endLat: Double, endLong: Double, label: String) async throws -> TrafficLine {
let body: [String: Any] = [
"start": ["lat": 22.368, "long": 113.999, "buffer": 100],
"end": ["lat": endLat, "long": endLong, "buffer": 200]
]
let json = try await postJSON("https://tdas-api.hkemobility.gov.hk/tdas/api/route",
body: body, timeout: 20)
let eta = json["eta"] as? String?? "" // hh:mm
let jSpeed = json["jSpeed"] as? String?? "" // 例：50公里/小時
var speed = -1
if let m = jSpeed.range(of: "\\d+", options:.regularExpression) {
speed = Int(jSpeed[m])?? -1
}
var minutes = -1
let parts = eta.split(separator: ":")
if parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) {
minutes = h * 60 + m
}
if minutes < 0 && speed <= 0 {
throw NSError(domain: "TDAS", code: 1,
userInfo: [NSLocalizedDescriptionKey: "TDAS empty response"])
}
let timeText: String
if minutes < 0 { timeText = "時間未明"}
else if minutes >= 60 { timeText = "約\(minutes / 60)小時\(minutes % 60)分鐘"}
else { timeText = "約\(minutes)分鐘"}
let status: String
let level: Int
if speed >= 40 { status = "暢順"; level = 1}
else if speed >= 25 { status = "緩慢"; level = 2}
else if speed > 0 { status = "擠塞"; level = 3}
else { status = ""; level = 0}
var text = "\(label) \(timeText)"
if speed > 0 { text += " · \(speed)km/h \(status)"}
return TrafficLine(text: text, level: level)
}

// MARK: - 特別交通消息（第二代，繁體）
static func fetchTrafficNews() async throws -> String {
let data = try await getData("https://www.td.gov.hk/tc/special_news/trafficnews.xml")
let parser = TrafficNewsParser()
let xml = XMLParser(data: data)
xml.delegate = parser
_ = xml.parse()
let keywords = ["屯門公路", "青山公路", "大欖", "小欖", "汀九橋", "掃管笏",
"屯門", "荃灣路", "青朗公路", "元朗公路", "三號幹線", "西九龍公路"]
var relevant: [(date: String, text: String)] = []
for msg in parser.messages {
let all = msg.heading + msg.location + msg.district + msg.direction + msg.content
guard keywords.contains(where: { all.contains($0)}) else { continue}
var prefix = ""
if all.contains("往九龍") || all.contains("往荃灣") || all.contains("往市區")
|| all.contains("九龍方向") || all.contains("東行") {
prefix = ""
} else if all.contains("往屯門") || all.contains("屯門方向") || all.contains("西行") {
prefix = ""
}
let body = msg.location.isEmpty? msg.content: msg.location + "：" + msg.content
relevant.append((msg.date, "⚠ " + prefix + body))
}
if relevant.isEmpty { return "暫無相關特別交通消息"}
relevant.sort { $0.date > $1.date}
return relevant.prefix(2).map { $0.text}.joined(separator: "；")
}

// MARK: - 交通走馬燈（香港電台交通消息）
// 官方頁 programme.rthk.hk/channel/radio/trafficnews：通用 HTML 文字解析，
// 消息後跟「yyyy-MM-dd HKT HH:mm」就配對；搵唔到時間格式就用頁面次序後備。
// 去重、最新排先，屯門／青山公路／屯門公路／大欖／小欖／荃灣／九龍相關排前，
// 其餘全港消息跟後，最多 12 則。
static func fetchNewsTitles() async throws -> [String] {
let data = try await getData(
"https://programme.rthk.hk/channel/radio/trafficnews/index.php")
guard let html = String(data: data, encoding: .utf8) else {
throw NSError(domain: "RTHK", code: 1,
userInfo: [NSLocalizedDescriptionKey: "RTHK traffic page not UTF-8"])
}
let lines = htmlToLines(html)
let stamp = try! NSRegularExpression(
pattern: "(\\d{4}-\\d{2}-\\d{2})\\s+HKT\\s+(\\d{2}:\\d{2})")
var paired: [(when: String, msg: String)] = []
var candidates: [String] = []
var prev = ""
for raw in lines {
var line = raw
if line.hasPrefix("- ") || line.hasPrefix("• ") {
line = String(line.dropFirst(2))
}
line = line.trimmingCharacters(in: .whitespaces)
if line.isEmpty { continue }
let range = NSRange(line.startIndex..., in: line)
if let m = stamp.firstMatch(in: line, range: range),
let whenRange = Range(m.range(at: 1), in: line),
let timeRange = Range(m.range(at: 2), in: line),
let wholeRange = Range(m.range, in: line) {
let when = String(line[whenRange]) + " " + String(line[timeRange])
var before = String(line[..<wholeRange.lowerBound])
.trimmingCharacters(in: .whitespaces)
if before.hasPrefix("- ") { before = String(before.dropFirst(2)) }
let msg = isTrafficCandidate(before) ? before : prev
if isTrafficCandidate(msg) { paired.append((when, msg)) }
prev = ""
continue
}
if isTrafficCandidate(line) {
candidates.append(line)
prev = line
}
}
var items: [(when: String, msg: String)] = []
if paired.count >= 3 {
items = paired.sorted { $0.when > $1.when }
} else {
items = candidates.map { ("", $0) }
}
let keywords = ["屯門", "青山公路", "屯門公路", "大欖", "小欖",
"掃管笏", "荃灣", "汀九橋", "青朗公路", "元朗公路",
"三號幹線", "西九龍", "九龍"]
var relevant: [(when: String, msg: String)] = []
var others: [(when: String, msg: String)] = []
var seen = Set<String>()
for item in items {
let msg = item.msg.components(separatedBy: .whitespacesAndNewlines)
.filter { !$0.isEmpty }.joined(separator: " ")
guard seen.insert(msg).inserted else { continue }
if keywords.contains(where: { msg.contains($0) }) {
relevant.append((item.when, msg))
} else {
others.append((item.when, msg))
}
}
let chosen = Array((relevant + others).prefix(12))
guard !chosen.isEmpty else {
throw NSError(domain: "RTHK", code: 2,
userInfo: [NSLocalizedDescriptionKey: "RTHK traffic page empty"])
}
return chosen.map { item in
item.when.isEmpty ? item.msg
: String(item.when.suffix(5)) + " " + item.msg
}
}

private static func isTrafficCandidate(_ line: String) -> Bool {
let s = line.trimmingCharacters(in: .whitespaces)
if s.count < 10 { return false }
if s.range(of: "^\\d{4}-\\d{2}-\\d{2}$", options: .regularExpression) != nil {
return false
}
let banned = ["交通消息", "香港電台網站", "可重溫", "熱門",
"電視", "電台節目", "rthk.hk"]
for b in banned where s == b || s.hasPrefix(b + " ") { return false }
let hints = ["：", "封閉", "擠塞", "車多", "龍尾", "改道",
"服務", "工程", "意外"]
return hints.contains { s.contains($0) }
}

private static func htmlToLines(_ html: String) -> [String] {
var s = html
for pattern in ["(?is)<script.*?</script>", "(?is)<style.*?</style>"] {
s = s.replacingOccurrences(of: pattern, with: "\n",
options: .regularExpression)
}
s = s.replacingOccurrences(of: "(?i)<br\\s*/?>", with: "\n",
options: .regularExpression)
s = s.replacingOccurrences(
of: "(?i)</(div|li|p|tr|h[1-6]|section|article)>", with: "\n",
options: .regularExpression)
s = s.replacingOccurrences(of: "<[^>]+>", with: " ",
options: .regularExpression)
s = s.replacingOccurrences(of: "&nbsp;", with: " ")
.replacingOccurrences(of: "&amp;", with: "&")
.replacingOccurrences(of: "&lt;", with: "<")
.replacingOccurrences(of: "&gt;", with: ">")
.replacingOccurrences(of: "&quot;", with: "\"")
.replacingOccurrences(of: "&#39;", with: "'")
return s.components(separatedBy: "\n").compactMap { line in
let t = line.components(separatedBy: .whitespaces)
.filter { !$0.isEmpty }.joined(separator: " ")
return t.isEmpty ? nil : t
}
}

// MARK: - 股市報價（Yahoo Finance chart API，延遲報價）
// 現價 = meta.regularMarketPrice；前收市 = close 陣列倒數第二個非 null
// （休市顯示上個交易日收市、開市顯示即市價，兩者都啱；唔用 chartPreviousClose）。
// query1 失敗（包括無效號碼 result=null）再試 query2 備援。
static func fetchQuote(symbol: String) async throws -> StockQuote {
    let allowed = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    let encoded = symbol.addingPercentEncoding(withAllowedCharacters: allowed) ?? symbol
    var lastError: Error = NSError(domain: "YahooFinance", code: 1,
        userInfo: [NSLocalizedDescriptionKey: "Yahoo Finance empty response"])
    for host in ["query1.finance.yahoo.com", "query2.finance.yahoo.com"] {
        do {
            let json = try await getJSON(
                "https://\(host)/v8/finance/chart/\(encoded)?range=5d&interval=1d")
            return try parseQuote(json: json, symbol: symbol)
        } catch {
            lastError = error
        }
    }
    throw lastError
}

private static func parseQuote(json: [String: Any], symbol: String) throws -> StockQuote {
    func fail() -> NSError {
        NSError(domain: "YahooFinance", code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Yahoo Finance no quote for \(symbol)"])
    }
    guard let chart = json["chart"] as? [String: Any],
          let results = chart["result"] as? [[String: Any]],
          let first = results.first,
          let meta = first["meta"] as? [String: Any],
          let price = doubleValue(meta["regularMarketPrice"])
    else { throw fail() }

    var closes: [Double] = []
    if let indicators = first["indicators"] as? [String: Any],
       let quotes = indicators["quote"] as? [[String: Any]],
       let closeArray = quotes.first?["close"] as? [Any] {
        closes = closeArray.compactMap { doubleValue($0) }
    }
    // 前收市：倒數第二個非 null close；得一個數據點就當無升跌
    let previous = closes.count >= 2 ? closes[closes.count - 2] : price
    let change = price - previous
    let name = ((meta["longName"] as? String) ?? (meta["shortName"] as? String) ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    return StockQuote(
        symbol: symbol,
        name: name,
        price: price,
        change: change,
        changePercent: previous != 0 ? change / previous * 100 : 0,
        currency: meta["currency"] as? String ?? "",
        isIndex: (meta["instrumentType"] as? String) == "INDEX"
            || symbol.hasPrefix("^"))
}

private static func doubleValue(_ value: Any?) -> Double? {
    if let number = value as? NSNumber { return number.doubleValue }
    if let string = value as? String { return Double(string) }
    return nil
}
}

final class TrafficNewsParser: NSObject, XMLParserDelegate {
struct Message {
var heading = "", content = "", location = "", district = "", direction = "", date = ""
}
var messages: [Message] = []
private var current: Message?
private var tag: String?
private var buffer = ""

func parser(_ parser: XMLParser, didStartElement elementName: String,
namespaceURI: String?, qualifiedName qName: String?,
attributes attributeDict: [String: String] = [:]) {
tag = elementName
buffer = ""
if elementName == "message" { current = Message()}
}

func parser(_ parser: XMLParser, foundCharacters string: String) {
buffer += string
}

func parser(_ parser: XMLParser, didEndElement elementName: String,
namespaceURI: String?, qualifiedName qName: String?) {
let v = buffer.trimmingCharacters(in:.whitespacesAndNewlines)
if var cur = current,!v.isEmpty {
switch elementName {
case "INCIDENT_HEADING_CN": cur.heading = v
case "CONTENT_CN": cur.content = v
case "LOCATION_CN": cur.location = v
case "DISTRICT_CN": cur.district = v
case "DIRECTION_CN": cur.direction = v
case "ANNOUNCEMENT_DATE": cur.date = v
default: break
}
current = cur
}
if elementName == "message", let cur = current {
messages.append(cur)
current = nil
}
tag = nil
buffer = ""
}
}

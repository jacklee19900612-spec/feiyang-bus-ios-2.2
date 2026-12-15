import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var vm = DashboardViewModel()
    @AppStorage("direction") private var direction = 0 // 0 往屯門，1 往市區
    @Environment(\.scenePhase) private var scenePhase
    @State private var now = Date()
    @State private var showStockManager = false

    private let clockTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    leftPanel(width: geo.size.width * 0.52,
                              height: geo.size.height * 0.86)
                        .frame(width: geo.size.width * 0.52,
                               height: geo.size.height * 0.86)
                    rightPanel(width: geo.size.width * 0.48)
                        .frame(width: geo.size.width * 0.48,
                               height: geo.size.height * 0.86)
                }
                stockBar(height: geo.size.height * 0.07)
                    .frame(width: geo.size.width,
                           height: geo.size.height * 0.07)
                tickerBar(height: geo.size.height * 0.07)
                    .frame(width: geo.size.width,
                           height: geo.size.height * 0.07)
            }
        }
        .ignoresSafeArea()
        .statusBarHidden(true)
        .sheet(isPresented: $showStockManager) {
            StockManagerView(vm: vm)
        }
        .onReceive(clockTimer) { now = $0; vm.checkAlerts(now: $0) }
        .onChange(of: scenePhase) { phase in
            vm.setForeground(phase == .active)
        }
        .task {
            await vm.refresh()
            await vm.refreshTraffic()
            await vm.refreshNews()
            await vm.refreshStocks()
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                if Task.isCancelled { break }
                await vm.refresh()
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 180_000_000_000)
                if Task.isCancelled { break }
                await vm.refreshTraffic()
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 300_000_000_000)
                if Task.isCancelled { break }
                await vm.refreshNews()
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 120_000_000_000)
                if Task.isCancelled { break }
                await vm.refreshStocks()
            }
        }
    }

    // MARK: - 股市走馬燈（港股／美股，升紅跌綠）
    private func stockBar(height: CGFloat) -> some View {
        HStack(spacing: 0) {
            Button {
                showStockManager = true
            } label: {
                Text("股市")
                    .font(.system(size: min(22, max(15, height * 0.4)),
                                  weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .frame(maxHeight: .infinity)
                    .background(Color(red: 13/255, green: 58/255, blue: 120/255))
            }
            MarqueeText(segments: stockSegments, height: height,
                        active: scenePhase == .active)
            Button {
                showStockManager = true
            } label: {
                Text("＋股票")
                    .font(.system(size: min(20, max(14, height * 0.38)),
                                  weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .frame(maxHeight: .infinity)
                    .background(Color(red: 21/255, green: 101/255, blue: 192/255))
            }
        }
        .background(Color(red: 8/255, green: 16/255, blue: 32/255))
        .clipped()
    }

    private var stockSegments: [MarqueeSegment] {
        if vm.stocks.isEmpty {
            return [MarqueeSegment(text: "未有自選股票，撳「＋股票」加入 ◆ ",
                                   color: .white)]
        }
        var segments = [MarqueeSegment(text: "延遲報價 ◆ ", color: .white)]
        var quoted = 0
        for item in vm.stocks {
            guard let quote = vm.stockQuotes[item.symbol] else { continue }
            quoted += 1
            let color: Color
            switch quote.direction {
            case 1: // 升：紅（香港慣例）
                color = Color(red: 255/255, green: 82/255, blue: 82/255)
            case -1: // 跌：綠
                color = Color(red: 76/255, green: 220/255, blue: 120/255)
            default:
                color = .white
            }
            segments.append(MarqueeSegment(
                text: quote.tickerText(displayName: item.name), color: color))
        }
        if quoted == 0 {
            let text = vm.stocksFailed
                ? "暫時未能取得股市報價，稍後自動重試 ◆ "
                : "股市報價載入緊… ◆ "
            return [MarqueeSegment(text: text, color: .white)]
        }
        return segments
    }

    // MARK: - 底部交通走馬燈（香港電台交通消息）
    private func tickerBar(height: CGFloat) -> some View {
        let text: String
        if !vm.newsTitles.isEmpty {
            text = "香港電台交通消息 ◆ " + vm.newsTitles.joined(separator: " ◆ ") + " ◆ "
        } else if vm.newsFailed {
            text = "暫時未能取得交通消息，稍後自動重試 ◆ "
        } else {
            text = "香港電台交通消息載入緊… ◆ "
        }
        return HStack(spacing: 0) {
            Text("交通")
                .font(.system(size: min(22, max(15, height * 0.4)),
                              weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .frame(maxHeight: .infinity)
                .background(Color(red: 198/255, green: 40/255, blue: 40/255))
            MarqueeText(text: text, height: height,
                        active: scenePhase == .active)
        }
        .background(Color(red: 8/255, green: 16/255, blue: 32/255))
        .clipped()
    }

    // MARK: - 左欄
    private var scene: SceneStyle {
        SceneStyle(now: now, weather: vm.weather)
    }

    private func leftPanel(width: CGFloat, height: CGFloat) -> some View {
        let s = scene
        let scale = width / 200 // 以約 200pt 闊為基準縮放字體
        return ZStack {
            Image("LeftBackground")
                .resizable()
                .scaledToFill()
                .frame(width: width, height: height)
                .clipped()
                .saturation(s.saturation)
                .brightness(s.brightness)
                .colorMultiply(s.multiply)
            LinearGradient(colors: s.tintColors,
                           startPoint: .top, endPoint: .bottom)
            if s.isNight {
                RadialGradient(colors: [Color.orange.opacity(0.35), .clear],
                               center: .bottom, startRadius: 10, endRadius: width)
                Text("🌙")
                    .font(.system(size: 30 * scale))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.top, 36)
                    .padding(.trailing, 12)
            }
            if vm.weather.raining {
                RainView(heavy: vm.weather.heavyRain)
            }
            VStack(alignment: .leading, spacing: 6 * scale) {
                HStack(spacing: 8) {
                    Text(vm.tempText)
                        .font(.system(size: 30 * scale, weight: .bold))
                    Text(s.label)
                        .font(.system(size: 14 * scale, weight: .semibold))
                }
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.6), radius: 3, x: 0, y: 1)

                VStack(alignment: .leading, spacing: 2) {
                    Text(HKTime.string(now, format: "HH:mm"))
                        .font(.system(size: 56 * scale, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(vm.holidayText)
                        .font(.system(size: 14 * scale, weight: .semibold))
                    Text(dateText)
                        .font(.system(size: 14 * scale, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(10 * scale)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.black.opacity(0.42))
                .cornerRadius(12)

                Spacer()

                trafficBox(scale: scale)

                HStack(spacing: 6) {
                    directionButton(title: "往屯門", value: 0, scale: scale)
                    directionButton(title: "往市區", value: 1, scale: scale)
                    Button {
                        Task {
                            await vm.refresh()
                            await vm.refreshTraffic()
                            await vm.refreshNews()
                            await vm.refreshStocks()
                        }
                    } label: {
                        Text(vm.isRefreshing ? "更新中…" : "⟳ 更新")
                            .font(.system(size: 13 * scale, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.vertical, 7 * scale)
                            .padding(.horizontal, 8 * scale)
                            .background(Color(red: 16/255, green: 52/255, blue: 96/255).opacity(0.9))
                            .cornerRadius(10)
                    }
                }
                Text(vm.updatedText + (vm.statusText.isEmpty ? "" : "\n" + vm.statusText))
                    .font(.system(size: 10.5 * scale))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.7), radius: 2, x: 0, y: 1)
                HStack(spacing: 6) {
                    Button {
                        vm.setSoundOn(!vm.soundOn)
                    } label: {
                        Text(vm.soundOn ? "🔊 提示聲開" : "🔇 提示聲關")
                            .font(.system(size: 12 * scale, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.vertical, 5 * scale)
                            .padding(.horizontal, 8 * scale)
                            .background(Color(red: 16/255, green: 52/255, blue: 96/255).opacity(0.9))
                            .cornerRadius(10)
                    }
                    Text("♥ 喜愛路線尚餘 5 分鐘到站時提示\n提示只喺 app 開啟時有效")
                        .font(.system(size: 9.5 * scale))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.7), radius: 2, x: 0, y: 1)
                }
            }
            .padding(.horizontal, 10 * scale)
            .padding(.top, 40)
            .padding(.bottom, 22)
        }
        .clipped()
    }

    private var dateText: String {
        let weekdays = ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"]
        let cal = HKTime.calendar()
        let weekday = cal.component(.weekday, from: now) // 1=星期日
        let idx = (weekday + 5) % 7
        return HKTime.string(now, format: "yyyy年M月d日") + " " + weekdays[idx]
    }

    private func directionButton(title: String, value: Int, scale: CGFloat) -> some View {
        Button {
            direction = value
        } label: {
            Text(title)
                .font(.system(size: 13 * scale, weight: .bold))
                .foregroundColor(.white)
                .padding(.vertical, 7 * scale)
                .frame(maxWidth: .infinity)
                .background(direction == value
                            ? Color(red: 216/255, green: 27/255, blue: 96/255)
                            : Color(red: 16/255, green: 52/255, blue: 96/255).opacity(0.85))
                .cornerRadius(10)
        }
    }

    private func trafficBox(scale: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 3 * scale) {
            HStack {
                Text("🚗 交通消息（估計行車時間）")
                    .font(.system(size: 11.5 * scale, weight: .bold))
                Spacer()
                Text(vm.trafficUpdatedText)
                    .font(.system(size: 10 * scale))
                    .opacity(0.85)
            }
            trafficLine(vm.trafficKowloon, scale: scale)
            trafficLine(vm.trafficTuenMun, scale: scale)
            Text(vm.trafficNews)
                .font(.system(size: 10.5 * scale))
                .lineLimit(2)
                .opacity(0.95)
        }
        .foregroundColor(.white)
        .padding(8 * scale)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.5))
        .cornerRadius(12)
    }

    private func trafficLine(_ line: TrafficLine, scale: CGFloat) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(dotColor(line.level))
                .frame(width: 9 * scale, height: 9 * scale)
            Text(line.text)
                .font(.system(size: 12 * scale, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private func dotColor(_ level: Int) -> Color {
        switch level {
        case 1: return Color(red: 76/255, green: 220/255, blue: 120/255)
        case 2: return Color(red: 255/255, green: 213/255, blue: 79/255)
        case 3: return Color(red: 255/255, green: 82/255, blue: 82/255)
        default: return .gray
        }
    }

    // MARK: - 右欄
    private func rightPanel(width: CGFloat) -> some View {
        let scale = width / 190
        let entries = vm.entries(direction: direction)
        let withEta = entries.filter { $0.hasEta }.sorted { $0.firstEta < $1.firstEta }
        let noEta = entries.filter { !$0.hasEta }.sorted { routeCompare($0.route, $1.route) }
        return VStack(spacing: 0) {
            HStack {
                Spacer()
                Text("分鐘 min(s)")
                    .font(.system(size: 17 * scale, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.trailing, 10)
            }
            .frame(height: 42)
            .background(Color(red: 216/255, green: 27/255, blue: 96/255))
            .padding(.top, 0)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    Text(direction == 0 ? "小秀上村站 · 往屯門方向" : "小秀村站 · 往市區方向")
                        .font(.system(size: 12 * scale, weight: .bold))
                        .foregroundColor(.gray)
                        .padding(.top, 6)

                    if !vm.hasData {
                        Text("載入緊到站資料…")
                            .foregroundColor(.gray)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    } else if withEta.isEmpty {
                        Text("暫時冇預計到站班次")
                            .foregroundColor(.gray)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 24)
                    }
                    ForEach(withEta) { e in
                        entryRow(e, scale: scale, dim: false, direction: direction)
                    }
                    if !noEta.isEmpty {
                        Text("暫無預計班次")
                            .font(.system(size: 13 * scale, weight: .bold))
                            .foregroundColor(.gray)
                            .padding(.top, 10)
                        ForEach(noEta) { e in
                            entryRow(e, scale: scale, dim: true, direction: direction)
                        }
                    }
                    Text("撳 ♥ 加入喜愛，喜愛路線尚餘 5 分鐘到站時會聲音提示（只喺 app 開啟時有效）。資料來源：九巴／龍運、城巴、港鐵巴士、天文台、1823 公眾假期、運輸署、香港電台交通消息、Yahoo Finance 股市延遲報價；預計時間僅供參考。")
                        .font(.system(size: 10 * scale))
                        .foregroundColor(.gray)
                        .padding(.top, 12)
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, 6)
            }
            .background(Color.white)
        }
        .background(Color.white)
        .padding(.top, 0)
        .offset(y: 0)
        .clipped()
    }

    private func entryRow(_ e: BusEntry, scale: CGFloat, dim: Bool, direction: Int) -> some View {
        let isFav = vm.isFavourite(direction: direction, entry: e)
        let dueSoon = isFav && e.hasEta
            && e.etas[0].timeIntervalSince(now) < 360
            && e.etas[0].timeIntervalSince(now) > -120
        return HStack(alignment: .center, spacing: 6) {
            // 左邊紅線（喜愛標示）
            Rectangle()
                .fill(isFav ? Color(red: 216/255, green: 27/255, blue: 96/255) : Color.clear)
                .frame(width: 4)
            // 喜愛掣（心形，撳一下加入／取消）
            Button {
                vm.toggleFavourite(direction: direction, entry: e)
            } label: {
                Text(isFav ? "♥" : "♡")
                    .font(.system(size: 26 * scale, weight: .bold))
                    .foregroundColor(isFav
                        ? Color(red: 216/255, green: 27/255, blue: 96/255)
                        : Color(white: 0.62))
                    .padding(.horizontal, 2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel((isFav ? "取消喜愛 " : "加入喜愛 ") + e.route + " 往 " + e.dest)
            VStack(alignment: .leading, spacing: 1) {
                Text(e.route)
                    .font(.system(size: (dim ? 19 : 27) * scale, weight: .bold))
                    .foregroundColor(dim ? .gray : .black)
                Text("往 " + e.dest)
                    .font(.system(size: 13 * scale))
                    .foregroundColor(dim ? .gray : Color(white: 0.13))
                    .lineLimit(3)
                Text(e.operatorName + (e.remark.isEmpty ? "" : " · " + e.remark))
                    .font(.system(size: 11 * scale))
                    .foregroundColor(.gray)
                    .lineLimit(2)
                if dueSoon {
                    Text("🔔 " + DashboardViewModel.alertMinutesText(eta: e.etas[0], now: now))
                        .font(.system(size: 12 * scale, weight: .bold))
                        .foregroundColor(Color(red: 216/255, green: 27/255, blue: 96/255))
                }
            }
            Spacer(minLength: 2)
            VStack(alignment: .trailing, spacing: 0) {
                if e.hasEta {
                    let first = minutesText(e.etas[0])
                    let soon = first == "即將到站"
                        || e.etas[0].timeIntervalSince(now) < 4 * 60
                    Text(first)
                        .font(.system(size: (first == "即將到站" ? 17 : 40) * scale,
                                      weight: .bold, design: .rounded))
                        .foregroundColor(soon
                                         ? Color(red: 216/255, green: 27/255, blue: 96/255)
                                         : Color(red: 21/255, green: 101/255, blue: 192/255))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if e.etas.count > 1 {
                        Text("下一班 " + minutesText(e.etas[1]))
                            .font(.system(size: 13 * scale))
                            .foregroundColor(.gray)
                    }
                } else {
                    Text("—")
                        .font(.system(size: 20 * scale, weight: .bold))
                        .foregroundColor(.gray)
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 7)
        .background(dueSoon
            ? Color(red: 1, green: 205/255, blue: 214/255)
            : isFav ? Color(red: 1, green: 235/255, blue: 238/255) : Color.white)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(isFav
                    ? Color(red: 216/255, green: 27/255, blue: 96/255)
                    : Color(white: 0.88), lineWidth: isFav ? 2 : 1)
        )
        .opacity(dueSoon && Int(now.timeIntervalSince1970) % 2 == 1 ? 0.6 : 1)
        .animation(.easeInOut(duration: 0.45), value: Int(now.timeIntervalSince1970))
    }

    private func minutesText(_ eta: Date) -> String {
        let diff = eta.timeIntervalSince(now)
        if diff < 60 { return "即將到站" }
        return String(Int(diff / 60))
    }

    private func routeCompare(_ a: String, _ b: String) -> Bool {
        let aNum = a.first?.isNumber ?? false
        let bNum = b.first?.isNumber ?? false
        if aNum != bNum { return aNum }
        let na = leadingNumber(a), nb = leadingNumber(b)
        if na != nb { return na < nb }
        return a < b
    }

    private func leadingNumber(_ s: String) -> Int {
        var digits = ""
        for ch in s {
            if ch.isNumber { digits.append(ch) } else { break }
        }
        return Int(digits) ?? Int.max
    }
}

// MARK: - 場景（日夜／天氣）
struct SceneStyle {
    var saturation: Double
    var brightness: Double
    var multiply: Color
    var tintColors: [Color]
    var label: String
    var isNight: Bool

    init(now: Date, weather: WeatherState) {
        let cal = HKTime.calendar()
        let mins = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        let night = mins >= 18 * 60 + 30 || mins < 6 * 60
        let twilight = !night && (mins < 7 * 60 || mins >= 17 * 60 + 30)
        isNight = night
        if night && weather.raining {
            saturation = 0.45; brightness = -0.32
            multiply = Color(red: 0.55, green: 0.65, blue: 0.9)
            tintColors = [Color(red: 4/255, green: 12/255, blue: 38/255).opacity(0.47),
                          Color(red: 4/255, green: 12/255, blue: 38/255).opacity(0.27),
                          Color(red: 2/255, green: 8/255, blue: 28/255).opacity(0.59)]
            label = "🌧 夜晚落雨"
        } else if night {
            saturation = 0.65; brightness = -0.28
            multiply = Color(red: 0.62, green: 0.72, blue: 0.95)
            tintColors = [Color(red: 5/255, green: 14/255, blue: 42/255).opacity(0.41),
                          Color(red: 5/255, green: 14/255, blue: 42/255).opacity(0.18),
                          Color(red: 3/255, green: 9/255, blue: 30/255).opacity(0.53)]
            label = weather.cloudy ? "🌙 夜晚多雲" : "🌙 夜晚"
        } else if weather.raining {
            saturation = 0.55; brightness = -0.12
            multiply = Color(red: 0.85, green: 0.9, blue: 0.98)
            tintColors = [Color(red: 40/255, green: 55/255, blue: 75/255).opacity(0.31),
                          Color(red: 40/255, green: 55/255, blue: 75/255).opacity(0.14),
                          Color(red: 25/255, green: 38/255, blue: 55/255).opacity(0.43)]
            label = weather.heavyRain ? "🌧 大雨" : "🌧 落雨"
        } else if twilight {
            saturation = 1.05; brightness = -0.06
            multiply = Color(red: 1.0, green: 0.88, blue: 0.76)
            tintColors = [Color(red: 60/255, green: 35/255, blue: 60/255).opacity(0.22),
                          Color(red: 1, green: 170/255, blue: 80/255).opacity(0.06),
                          Color(red: 30/255, green: 25/255, blue: 55/255).opacity(0.37)]
            label = mins < 12 * 60 ? "🌅 清晨" : "🌇 黃昏"
        } else if weather.cloudy {
            saturation = 0.68; brightness = -0.04
            multiply = Color(red: 0.93, green: 0.96, blue: 1.0)
            tintColors = [Color(red: 70/255, green: 85/255, blue: 105/255).opacity(0.18),
                          Color(red: 70/255, green: 85/255, blue: 105/255).opacity(0.05),
                          Color(red: 40/255, green: 55/255, blue: 75/255).opacity(0.31)]
            label = "☁ 陰天"
        } else {
            saturation = 1.10; brightness = 0.03
            multiply = Color(red: 1.0, green: 0.98, blue: 0.92)
            tintColors = [Color(red: 1, green: 210/255, blue: 120/255).opacity(0.11),
                          Color(red: 1, green: 210/255, blue: 120/255).opacity(0),
                          Color(red: 10/255, green: 30/255, blue: 55/255).opacity(0.27)]
            label = "☀ 陽光"
        }
    }
}

// MARK: - 雨絲動畫（約 20fps）
struct RainView: View {
    let heavy: Bool
    private static let drops: [(x: Double, y: Double, speed: Double, len: Double)] = {
        var result: [(Double, Double, Double, Double)] = []
        var seed: UInt64 = 42
        func rnd() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double((seed >> 33) % 10000) / 10000.0
        }
        for _ in 0..<110 {
            result.append((rnd(), rnd(), 0.55 + rnd() * 0.65, 0.025 + rnd() * 0.035))
        }
        return result
    }()

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.05)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let count = heavy ? Self.drops.count : 65
                var path = Path()
                for i in 0..<count {
                    let d = Self.drops[i]
                    let yFrac = (d.y + t * d.speed).truncatingRemainder(dividingBy: 1.1) - 0.05
                    let xFrac = d.x - (t * d.speed * 0.06).truncatingRemainder(dividingBy: 1.1)
                    let px = xFrac * size.width
                    let py = yFrac * size.height
                    path.move(to: CGPoint(x: px, y: py))
                    path.addLine(to: CGPoint(x: px - size.width * 0.012,
                                             y: py + d.len * size.height))
                }
                context.stroke(path,
                               with: .color(Color(red: 210/255, green: 230/255, blue: 1)
                                   .opacity(0.59)),
                               style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 走馬燈文字（右至左連續捲動、無縫循環；去背景暫停）
// 支援彩色片段（股市升紅跌綠）；交通走馬燈用單色 convenience init。
struct MarqueeSegment: Equatable {
    let text: String
    let color: Color
}

struct MarqueeText: View {
    let segments: [MarqueeSegment]
    let height: CGFloat
    let active: Bool
    @State private var offset: CGFloat = 0
    // 用 static 共用 timer：父畫面每秒時鐘重繪會重建 View struct，
    // 如果 timer 係 instance 屬性，onReceive 會不斷重新訂閱兼重置計時；
    // static 令 publisher 身份不變，訂閱唔會被打斷，捲動一定自己行。
    private static let timer = Timer.publish(every: 1.0 / 30.0, on: .main,
                                             in: .common).autoconnect()
    private let speed: CGFloat = 75 // pt/秒，可讀速度

    init(segments: [MarqueeSegment], height: CGFloat, active: Bool) {
        self.segments = segments
        self.height = height
        self.active = active
    }

    init(text: String, height: CGFloat, active: Bool) {
        self.init(segments: [MarqueeSegment(text: text, color: .white)],
                  height: height, active: active)
    }

    private var fontSize: CGFloat {
        min(22, max(14, height * 0.42))
    }

    private func width(of segments: [MarqueeSegment]) -> CGFloat {
        let font = UIFont.systemFont(ofSize: fontSize, weight: .bold)
        return segments.reduce(0) { total, segment in
            total + (segment.text as NSString)
                .size(withAttributes: [.font: font]).width
        }
    }

    private var textWidth: CGFloat {
        width(of: segments)
    }

    var body: some View {
        GeometryReader { geo in
            let segmentWidth = max(textWidth, 1)
            let copies = max(2, Int(ceil(geo.size.width / segmentWidth)) + 1)
            HStack(spacing: 0) {
                ForEach(0..<copies, id: \.self) { _ in
                    HStack(spacing: 0) {
                        ForEach(Array(segments.enumerated()),
                                id: \.offset) { _, segment in
                            Text(segment.text)
                                .font(.system(size: fontSize, weight: .bold))
                                .foregroundColor(segment.color)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                }
            }
            .frame(height: geo.size.height, alignment: .center)
            .offset(x: -offset)
        }
        .clipped()
        .onReceive(Self.timer) { _ in
            guard active, textWidth > 0 else { return }
            offset += speed / 30
            if offset >= textWidth {
                offset = offset.truncatingRemainder(dividingBy: textWidth)
            }
        }
        .onChange(of: segments) { newSegments in
            // 內容更新保留捲動位置（取模新寬度），唔跳返開頭、唔停低
            let newWidth = width(of: newSegments)
            offset = newWidth > 0
                ? offset.truncatingRemainder(dividingBy: newWidth) : 0
        }
    }
}

// MARK: - 自選股票管理頁
struct StockManagerView: View {
    @ObservedObject var vm: DashboardViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var message = ""
    @State private var messageIsError = false
    @State private var isValidating = false

    var body: some View {
        NavigationView {
            Form {
                Section {
                    Text("港股入號碼（如 700 或 0700）、美股入代號（如 AAPL、BRK.B）；亦可入 0700.HK / AAPL.US")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                    HStack {
                        TextField("股票號碼", text: $input)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled(true)
                            .keyboardType(.asciiCapable)
                            .onSubmit { addStock() }
                        Button(isValidating ? "驗證中…" : "加入") {
                            addStock()
                        }
                        .disabled(isValidating)
                        .buttonStyle(.borderless)
                    }
                    if !message.isEmpty {
                        Text(message)
                            .foregroundColor(messageIsError ? .red : .green)
                    }
                }
                Section(header: Text("自選清單")) {
                    if vm.stocks.isEmpty {
                        Text("未有自選股票")
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(vm.stocks) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name)
                                    Text(item.symbol)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Button("刪除", role: .destructive) {
                                    vm.removeStock(symbol: item.symbol)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                        .onDelete { offsets in
                            vm.removeStocks(at: offsets)
                        }
                    }
                }
            }
            .navigationTitle("自選股票")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func addStock() {
        guard !isValidating else { return }
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            message = "請輸入股票號碼"
            messageIsError = true
            return
        }
        guard let symbol = StockData.normalizeSymbol(trimmed) else {
            message = "股票號碼格式唔正確，請檢查後再試"
            messageIsError = true
            return
        }
        guard !vm.stocks.contains(where: { $0.symbol == symbol }) else {
            message = "已在自選清單"
            messageIsError = true
            return
        }
        isValidating = true
        message = ""
        Task { @MainActor in
            do {
                let quote = try await APIService.fetchQuote(symbol: symbol)
                let item = StockItem(symbol: symbol,
                                     name: Self.displayName(quote: quote))
                vm.addStock(item)
                input = ""
                message = "已加入 \(item.name)"
                messageIsError = false
                await vm.refreshStocks()
            } catch {
                message = "找不到此股票號碼，請檢查後再試"
                messageIsError = true
            }
            isValidating = false
        }
    }

    /// 顯示名：API 名稱＋號碼（例：Tencent Holdings Limited 0700）；
    /// 太長截斷；無名用號碼；指數只用名稱。
    private static func displayName(quote: StockQuote) -> String {
        var name = quote.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.count > 24 {
            name = String(name.prefix(24)) + "…"
        }
        if quote.isIndex {
            return name.isEmpty ? quote.symbol : name
        }
        let code = StockData.displayCode(quote.symbol)
        return name.isEmpty ? code : name + " " + code
    }
}

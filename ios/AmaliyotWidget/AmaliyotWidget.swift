import WidgetKit
import SwiftUI

// Flutter ilova (home_widget) bilan umumiy App Group. Runner va shu target'da bir xil bo'lsin.
private let appGroup = "group.uz.npuu.amaliyot"
private let baseURL = "https://amaliyot.uznpu.uz/ai/api"

struct Metric: Codable, Identifiable, Hashable {
    var id: String { key }
    let key: String
    let label: String
    let value: Int?
    let warn: Bool
}

struct Dashboard: Codable {
    let metrics: [Metric]
    let updatedAt: Double   // millisekund (Flutter bilan bir xil)
    let error: String?
    var attendance7: [Int?]? = nil

    func value(_ key: String) -> Int? { metrics.first { $0.key == key }?.value }

    var date: Date { Date(timeIntervalSince1970: updatedAt / 1000) }

    static let placeholder = Dashboard(metrics: [
        Metric(key: "students", label: "Talabalar", value: 21844, warn: false),
        Metric(key: "groups", label: "Guruhlar", value: 812, warn: false),
        Metric(key: "internships", label: "Amaliyotlar", value: 30, warn: false),
        Metric(key: "companies", label: "Amaliyot joylari", value: 1734, warn: false),
        Metric(key: "attendance", label: "Bugungi davomat", value: 1510, warn: false),
        Metric(key: "submissions", label: "Topshiriqlar", value: 239766, warn: false),
        Metric(key: "risk", label: "Xavf guruhi", value: 8354, warn: true),
    ], updatedAt: Date().timeIntervalSince1970 * 1000, error: nil,
       attendance7: [1320, 1410, 1388, 0, 1290, 1460, 1510])
}

enum Store {
    static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }
    static var token: String { defaults?.string(forKey: "token") ?? "" }

    static func cached() -> Dashboard? {
        guard let s = defaults?.string(forKey: "dashboard"), let d = s.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(Dashboard.self, from: d)
    }

    static func save(_ d: Dashboard) {
        if let data = try? JSONEncoder().encode(d), let s = String(data: data, encoding: .utf8) {
            defaults?.set(s, forKey: "dashboard")
        }
    }
}

// Ilova yopiq bo'lganda widget API'dan o'zi oladi
enum API {
    static var defs: [(String, String, String)] {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
        return [
            ("students", "Talabalar", "/students"),
            ("groups", "Guruhlar", "/groups"),
            ("internships", "Amaliyotlar", "/internships"),
            ("companies", "Amaliyot joylari", "/companies"),
            ("attendance", "Bugungi davomat", "/attendance?date=\(f.string(from: Date()))"),
            ("submissions", "Topshiriqlar", "/submissions"),
            ("risk", "Xavf guruhi", "/reports/risk"),
        ]
    }

    static func get(_ path: String, token: String) async throws -> Any? {
        let sep = path.contains("?") ? "&" : "?"
        var req = URLRequest(url: URL(string: "\(baseURL)\(path)\(sep)pageSize=10&compact=1")!)
        req.timeoutInterval = 20
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("AmaliyotWidget", forHTTPHeaderField: "X-AI-Client")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw NSError(domain: "amaliyot", code: code,
                          userInfo: [NSLocalizedDescriptionKey: code == 401 || code == 403 ? "Token noto'g'ri" : "HTTP \(code)"])
        }
        let json = try JSONSerialization.jsonObject(with: data)
        if let o = json as? [String: Any], let d = o["data"] { return d }
        return json
    }

    static func count(_ d: Any?) -> Int? {
        if let a = d as? [Any] { return a.count }
        guard let o = d as? [String: Any] else { return nil }
        if let t = o["total"] as? Int { return t }
        if let items = o["items"] as? [Any] { return items.count }
        for k in ["count", "atRisk", "risk", "high", "totalStudents"] { if let n = o[k] as? Int { return n } }
        return nil
    }

    static func load() async -> Dashboard? {
        let token = Store.token
        guard !token.isEmpty else { return nil }
        let defs = self.defs
        var values = [Int?](repeating: nil, count: defs.count)
        var ok = 0
        var lastError: String?
        await withTaskGroup(of: (Int, Int?, String?).self) { group in
            for (i, d) in defs.enumerated() {
                group.addTask {
                    do { return (i, count(try await get(d.2, token: token)), nil) }
                    catch { return (i, nil, error.localizedDescription) }
                }
            }
            for await (i, v, e) in group {
                values[i] = v
                if e == nil { ok += 1 } else { lastError = e }
            }
        }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
        var att = [Int?](repeating: nil, count: 7)
        await withTaskGroup(of: (Int, Int?).self) { group in
            for i in 0..<7 {
                let day = Calendar.current.date(byAdding: .day, value: i - 6, to: Date())!
                let path = "/attendance?date=\(f.string(from: day))"
                group.addTask {
                    let raw = try? await get(path, token: token)
                    return (i, count(raw ?? nil))
                }
            }
            for await (i, v) in group { att[i] = v }
        }
        if ok == 0 {
            guard let c = Store.cached() else { return nil }
            return Dashboard(metrics: c.metrics, updatedAt: c.updatedAt, error: lastError, attendance7: c.attendance7)
        }
        let d = Dashboard(
            metrics: defs.enumerated().map { i, def in Metric(key: def.0, label: def.1, value: values[i], warn: def.0 == "risk") },
            updatedAt: Date().timeIntervalSince1970 * 1000, error: nil, attendance7: att)
        Store.save(d)
        return d
    }
}

struct Entry: TimelineEntry {
    let date: Date
    let dashboard: Dashboard?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: Date(), dashboard: .placeholder) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: Date(), dashboard: Store.cached() ?? .placeholder))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        Task {
            let d = await API.load() ?? Store.cached()
            let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date())!
            completion(Timeline(entries: [Entry(date: Date(), dashboard: d)], policy: .after(next)))
        }
    }
}

// ───────── Dizayn ─────────

private let bgTop = Color(red: 0.09, green: 0.125, blue: 0.2)
private let bgBottom = Color(red: 0.05, green: 0.07, blue: 0.11)
private let green = Color(red: 0.063, green: 0.725, blue: 0.506)
private let amber = Color(red: 0.96, green: 0.62, blue: 0.04)

private let styleFor: [String: (String, Color)] = [
    "students": ("graduationcap.fill", .blue),
    "groups": ("person.3.fill", .purple),
    "internships": ("briefcase.fill", .cyan),
    "companies": ("building.2.fill", .pink),
    "attendance": ("checkmark.circle.fill", green),
    "submissions": ("checklist", Color(red: 0.52, green: 0.8, blue: 0.09)),
    "risk": ("exclamationmark.triangle.fill", amber),
]

private func fmt(_ v: Int?) -> String {
    guard let v else { return "—" }
    let f = NumberFormatter(); f.numberStyle = .decimal; f.groupingSeparator = " "
    return f.string(from: NSNumber(value: v)) ?? "\(v)"
}
private func pct(_ v: Double) -> String { v < 10 ? String(format: "%.1f%%", v) : String(format: "%.0f%%", v) }

struct Tile: View {
    let key: String
    let label: String
    let value: Int?
    var body: some View {
        let st = styleFor[key] ?? ("circle.fill", Color.blue)
        let icon = st.0
        let color = st.1
        return HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 28, height: 28)
                .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 1) {
                Text(fmt(value))
                    .font(.system(size: 15, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(key == "risk" ? amber : .white)
                    .minimumScaleFactor(0.6).lineLimit(1)
                Text(label).font(.system(size: 9.5)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// 7 kunlik davomat ustunlari
struct AttendanceBars: View {
    let values: [Int?]
    var body: some View {
        let maxV = max(1, values.compactMap { $0 }.max() ?? 1)
        let days = ["Ya", "Du", "Se", "Ch", "Pa", "Ju", "Sh"]
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                let last = i == values.count - 1
                let day = Calendar.current.date(byAdding: .day, value: i - (values.count - 1), to: Date())!
                VStack(spacing: 2) {
                    GeometryReader { g in
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(0.06))
                            RoundedRectangle(cornerRadius: 3)
                                .fill(green.opacity(last ? 1 : 0.5))
                                .frame(height: max(g.size.height * 0.06, g.size.height * CGFloat(v ?? 0) / CGFloat(maxV)))
                        }
                    }
                    Text(days[Calendar.current.component(.weekday, from: day) - 1])
                        .font(.system(size: 8)).foregroundStyle(last ? .white : .secondary)
                }
            }
        }
    }
}

struct Header: View {
    let date: Date?
    let error: Bool
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "chart.bar.fill")
                .font(.system(size: 10, weight: .bold)).foregroundStyle(.blue)
                .frame(width: 22, height: 22)
                .background(Color.blue.opacity(0.16), in: RoundedRectangle(cornerRadius: 7))
            Text("Amaliyot").font(.system(size: 13, weight: .bold))
            Spacer()
            if let date {
                Text(date, style: .time).font(.system(size: 10)).foregroundStyle(error ? .red : .secondary)
            }
        }
    }
}

struct Hero: View {
    let d: Dashboard
    var compact: Bool
    var body: some View {
        let att = d.attendance7 ?? []
        let today: Int? = d.value("attendance") ?? (att.last ?? nil)
        let prev: Int? = att.count >= 2 ? att[att.count - 2] : nil
        VStack(alignment: .leading, spacing: 2) {
            Label("Bugungi davomat", systemImage: "checkmark.circle.fill")
                .font(.system(size: 10, weight: .medium)).foregroundStyle(green)
            Text(fmt(today)).font(.system(size: compact ? 24 : 26, weight: .heavy, design: .rounded)).monospacedDigit()
                .minimumScaleFactor(0.6).lineLimit(1)
            if let t = today, let p = prev, p > 0 {
                let diff = Double(t - p) * 100 / Double(p)
                Text("\(diff >= 0 ? "▲" : "▼") \(pct(abs(diff))) kechaga nisbatan")
                    .font(.system(size: 9.5, weight: .semibold)).foregroundStyle(diff >= 0 ? green : .red).lineLimit(1)
            }
            if !compact, let t = today, let s = d.value("students"), s > 0 {
                Text("talabalarning \(pct(Double(t) * 100 / Double(s)))").font(.system(size: 9.5)).foregroundStyle(.secondary)
            }
        }
    }
}

struct AmaliyotWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: Entry

    var body: some View {
        Group {
            if let d = entry.dashboard {
                switch family {
                case .systemSmall: small(d)
                case .systemLarge: large(d)
                default: medium(d)
                }
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "key.fill").foregroundStyle(.blue)
                    Text("Ilovani ochib token kiriting").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .containerBackground(for: .widget) {
            LinearGradient(colors: [bgTop, bgBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .environment(\.colorScheme, .dark)
    }

    func tiles(_ d: Dashboard, _ keys: [String]) -> some View {
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(0..<2, id: \.self) { r in
                GridRow {
                    ForEach(keys[(r * 3)..<(r * 3 + 3)], id: \.self) { k in
                        let m = d.metrics.first { $0.key == k }
                        Tile(key: k, label: m?.label ?? k, value: m?.value)
                    }
                }
            }
        }
    }

    func small(_ d: Dashboard) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Hero(d: d, compact: true)
            if let a = d.attendance7, a.contains(where: { $0 != nil }) { AttendanceBars(values: a) }
        }
    }

    func medium(_ d: Dashboard) -> some View {
        VStack(spacing: 8) {
            Header(date: d.date, error: d.error != nil)
            tiles(d, ["students", "internships", "companies", "attendance", "submissions", "risk"])
        }
    }

    func large(_ d: Dashboard) -> some View {
        VStack(spacing: 10) {
            Header(date: d.date, error: d.error != nil)
            HStack(spacing: 12) {
                Hero(d: d, compact: false)
                if let a = d.attendance7, a.contains(where: { $0 != nil }) { AttendanceBars(values: a) }
            }
            .padding(10)
            .frame(height: 96)
            .background(LinearGradient(colors: [green.opacity(0.16), green.opacity(0.04)], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 14))
            tiles(d, ["students", "groups", "internships", "companies", "submissions", "risk"])
            if let r = d.value("risk"), let s = d.value("students"), s > 0 {
                let p = Double(r) * 100 / Double(s)
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10)).foregroundStyle(amber)
                    Text("Xavf ulushi").font(.system(size: 10)).foregroundStyle(.secondary)
                    ProgressView(value: min(p / 100, 1)).tint(amber)
                    Text(pct(p)).font(.system(size: 11, weight: .bold)).foregroundStyle(amber)
                }
            }
        }
    }
}

@main
struct AmaliyotWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AmaliyotWidget", provider: Provider()) { entry in
            AmaliyotWidgetView(entry: entry)
        }
        .configurationDisplayName("Amaliyot")
        .description("Talabalar, amaliyotlar, davomat va xavf ko'rsatkichlari")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

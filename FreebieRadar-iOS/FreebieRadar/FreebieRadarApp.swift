import SwiftUI

@main
struct FreebieRadarApp: App {
    var body: some Scene {
        WindowGroup { ContentView().preferredColorScheme(.dark) }
    }
}

struct Deal: Codable, Identifiable, Hashable {
    var brand: String
    var category: String
    var conditions: String?
    var currentPrice: String?
    var deadline: Double?
    var dealType: String
    var existingUsers: String?
    var favorite: Bool?
    var fingerprint: String
    var firstSeenAt: Double?
    var imageUrl: String?
    var needsCard: String?
    var officialUrl: String?
    var originalPrice: String?
    var potentialCost: String?
    var region: String
    var score: Int
    var source: String
    var sourceName: String
    var sourceUrl: String?
    var steps: String?
    var summary: String
    var title: String
    var updatedAt: Double?
    var verification: String
    var id: String { fingerprint }
    var deadlineDate: Date? { deadline.map { Date(timeIntervalSince1970: $0 / 1000) } }
    var link: URL? {
        if let s = officialUrl, let u = URL(string: s) { return u }
        if let s = sourceUrl, let u = URL(string: s) { return u }
        return nil
    }
}

struct BundleData: Codable { var asOf: String?; var deals: [Deal] }

let categoryNames: [(String, String)] = [
    ("all", "全部"), ("ai-member", "AI会员"), ("free-model", "免费模型"),
    ("game", "免费游戏"), ("software", "软件限免"), ("dev", "开发者"),
    ("cloud", "云服务"), ("shopping", "购物优惠"), ("fav", "收藏")
]
func catName(_ c: String) -> String { categoryNames.first { $0.0 == c }?.1 ?? c }
func typeName(_ t: String) -> String {
    ["limited": "限时免费", "quota": "免费额度", "trial": "免费试用",
     "permanent": "永久免费", "discount": "付费优惠"][t] ?? t
}
func verifyName(_ v: String) -> String {
    ["official": "官方核实", "source-noted": "来源标注", "unverified": "未核实"][v] ?? v
}

@MainActor
final class Store: ObservableObject {
    @Published var deals: [Deal] = []
    @Published var asOf: String = ""
    @Published var refreshing = false
    @Published var message: String?
    @Published var favorites: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "favorites") ?? [])

    init() { loadBundled() }

    func loadBundled() {
        guard let url = Bundle.main.url(forResource: "deals", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(BundleData.self, from: data) else { return }
        deals = decoded.deals.sorted { $0.score > $1.score }
        if let a = decoded.asOf { asOf = String(a.prefix(16)).replacingOccurrences(of: "T", with: " ") + " UTC" }
        if let cached = UserDefaults.standard.data(forKey: "cachedDeals"),
           let list = try? JSONDecoder().decode([Deal].self, from: cached), !list.isEmpty {
            merge(list)
            asOf = UserDefaults.standard.string(forKey: "cachedAsOf") ?? asOf
        }
    }

    func toggleFav(_ d: Deal) {
        if favorites.contains(d.fingerprint) { favorites.remove(d.fingerprint) } else { favorites.insert(d.fingerprint) }
        UserDefaults.standard.set(Array(favorites), forKey: "favorites")
    }

    private func merge(_ incoming: [Deal]) {
        var map = Dictionary(uniqueKeysWithValues: deals.map { ($0.fingerprint, $0) })
        for d in incoming { map[d.fingerprint] = d }
        deals = map.values.sorted { $0.score > $1.score }
    }

    func refresh() async {
        refreshing = true
        defer { refreshing = false }
        var fresh: [Deal] = []
        var notes: [String] = []
        if let epic = await fetchEpic() { fresh += epic; notes.append("Epic \(epic.count) 条") }
        if let models = await fetchOpenRouter() { fresh += models; notes.append("OpenRouter \(models.count) 条") }
        if fresh.isEmpty {
            message = "刷新失败，保留现有数据。请检查网络后重试。"
            return
        }
        merge(fresh)
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"
        asOf = f.string(from: Date())
        if let data = try? JSONEncoder().encode(fresh) {
            UserDefaults.standard.set(data, forKey: "cachedDeals")
            UserDefaults.standard.set(asOf, forKey: "cachedAsOf")
        }
        message = "已刷新：" + notes.joined(separator: "、") + "。其余来源以 Muse 里羊毛雷达巡检为准。"
    }

    private func getJSON(_ s: String) async -> Any? {
        guard let url = URL(string: s) else { return nil }
        var req = URLRequest(url: url); req.timeoutInterval = 20
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    private func fetchEpic() async -> [Deal]? {
        guard let obj = await getJSON("https://store-site-backend-static.ak.epicgames.com/freeGamesPromotions?locale=zh-CN&country=CN&allowCountries=CN") as? [String: Any],
              let data = obj["data"] as? [String: Any],
              let catalog = data["Catalog"] as? [String: Any],
              let search = catalog["searchStore"] as? [String: Any],
              let elements = search["elements"] as? [[String: Any]] else { return nil }
        var out: [Deal] = []
        let iso = ISO8601DateFormatter()
        for e in elements {
            guard let title = e["title"] as? String,
                  let promos = e["promotions"] as? [String: Any],
                  let offers = promos["promotionalOffers"] as? [[String: Any]],
                  let first = offers.first,
                  let list = first["promotionalOffers"] as? [[String: Any]],
                  let offer = list.first,
                  let discount = (offer["discountSetting"] as? [String: Any])?["discountPercentage"] as? Int,
                  discount == 0 else { continue }
            var deadline: Double?
            if let end = offer["endDate"] as? String, let d = iso.date(from: end) {
                deadline = d.timeIntervalSince1970 * 1000
            }
            out.append(Deal(brand: "Epic Games", category: "game",
                conditions: "需 Epic Games 账号；活动期内在商店页点击「获取」完成免费结账。",
                currentPrice: "免费", deadline: deadline, dealType: "limited", existingUsers: "yes",
                favorite: false, fingerprint: "epic:" + title.lowercased(), firstSeenAt: nil,
                imageUrl: nil, needsCard: "no",
                officialUrl: "https://store.epicgames.com/zh-CN/free-games", originalPrice: nil,
                potentialCost: "领取本身免费；游戏内购另计。", region: "cn", score: 100,
                source: "epic", sourceName: "Epic 官方接口（CN 区）",
                sourceUrl: "https://store.epicgames.com/zh-CN/free-games",
                steps: "打开 Epic 免费游戏页 → 登录账号 → 进入游戏页点「获取」→ 完成免费订单后入库。",
                summary: "Epic 本周免费游戏：领取后永久入库，不必在活动期内下载。",
                title: title + " 限时免费领取", updatedAt: nil, verification: "official"))
        }
        return out.isEmpty ? nil : out
    }

    private func fetchOpenRouter() async -> [Deal]? {
        guard let obj = await getJSON("https://openrouter.ai/api/v1/models") as? [String: Any],
              let models = obj["data"] as? [[String: Any]] else { return nil }
        var out: [Deal] = []
        for m in models {
            guard let id = m["id"] as? String, id.hasSuffix(":free"),
                  let name = m["name"] as? String else { continue }
            let brand = name.components(separatedBy: ":").first ?? "OpenRouter"
            let ctx = (m["context_length"] as? Int).map { "上下文 \($0) tokens。" } ?? ""
            out.append(Deal(brand: brand, category: "free-model",
                conditions: "需注册 OpenRouter 账号并创建 API Key；免费模型有调用速率与额度限制，以官方页面为准。",
                currentPrice: "免费（$0 / token）", deadline: nil, dealType: "quota", existingUsers: "yes",
                favorite: false, fingerprint: "openrouter:" + id, firstSeenAt: nil, imageUrl: nil,
                needsCard: "unknown", officialUrl: "https://openrouter.ai/collections/free-models",
                originalPrice: nil, potentialCost: "免费额度内不收费；超出或改用付费模型按量计费。",
                region: "overseas", score: 80, source: "openrouter", sourceName: "OpenRouter 官方 API",
                sourceUrl: "https://openrouter.ai/collections/free-models",
                steps: "打开官方免费模型页 → 选择模型 → 用 OpenRouter API Key 调用（模型 ID 带 :free 后缀）。",
                summary: ctx + ((m["description"] as? String) ?? ""),
                title: name + " 免费调用", updatedAt: nil, verification: "official"))
        }
        return out.isEmpty ? nil : Array(out.prefix(30))
    }
}

struct ContentView: View {
    @StateObject var store = Store()
    @State var category = "all"
    @State var query = ""
    @State var selected: Deal?

    var filtered: [Deal] {
        store.deals.filter { d in
            if let dl = d.deadlineDate, dl < Date() { return false }
            if category == "fav" { guard store.favorites.contains(d.fingerprint) else { return false } }
            else if category != "all" { guard d.category == category else { return false } }
            if !query.isEmpty {
                let q = query.lowercased()
                guard (d.title + d.brand + d.summary).lowercased().contains(q) else { return false }
            }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.02, green: 0.07, blue: 0.05).ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        header
                        chips
                        if let top = filtered.first, category == "all", query.isEmpty {
                            card(top, hero: true)
                            ForEach(filtered.dropFirst()) { card($0, hero: false) }
                        } else {
                            if filtered.isEmpty {
                                Text("没有符合的福利").foregroundStyle(.secondary).padding(.top, 40)
                                    .frame(maxWidth: .infinity)
                            }
                            ForEach(filtered) { card($0, hero: false) }
                        }
                        Text("数据内置自羊毛雷达巡检（\(store.asOf)）；点右上刷新可直连 Epic / OpenRouter 官方接口更新，其余来源每天 08:00、20:00 在 Muse 里巡检。未核实内容已标注，领取前请看官方页面。")
                            .font(.footnote).foregroundStyle(.secondary).padding(.vertical, 8)
                    }
                    .padding(.horizontal, 16)
                }
            }
            .navigationTitle("羊毛雷达")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await store.refresh() }
                    } label: {
                        if store.refreshing { ProgressView() } else { Image(systemName: "arrow.clockwise") }
                    }.disabled(store.refreshing)
                }
            }
            .searchable(text: $query, prompt: "搜索福利、品牌")
            .sheet(item: $selected) { DetailView(deal: $0, store: store) }
            .alert("提示", isPresented: Binding(get: { store.message != nil },
                                               set: { if !$0 { store.message = nil } })) {
                Button("好", role: .cancel) {}
            } message: { Text(store.message ?? "") }
        }
    }

    var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("今日推荐").font(.title2.bold())
            Text("共 \(store.deals.count) 条 · 更新 \(store.asOf)")
                .font(.subheadline).foregroundStyle(.secondary)
        }.padding(.top, 4)
    }

    var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(categoryNames, id: \.0) { c in
                    Button(c.1) { category = c.0 }
                        .font(.subheadline)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(category == c.0 ? Color.green : Color.white.opacity(0.1))
                        .foregroundStyle(category == c.0 ? .black : .primary)
                        .clipShape(Capsule())
                }
            }
        }
    }

    func card(_ d: Deal, hero: Bool) -> some View {
        Button { selected = d } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(d.brand).font(.caption.bold()).foregroundStyle(.green)
                    Text(catName(d.category)).font(.caption)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Color.white.opacity(0.12)).clipShape(Capsule())
                    Text(typeName(d.dealType)).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if d.currentPrice != nil {
                        Text("FREE").font(.caption.bold())
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Color.green).foregroundStyle(.black).clipShape(Capsule())
                    }
                }
                Text(d.title).font(hero ? .title3.bold() : .headline)
                    .multilineTextAlignment(.leading)
                Text(d.summary).font(.subheadline).foregroundStyle(.secondary)
                    .lineLimit(hero ? 4 : 2).multilineTextAlignment(.leading)
                HStack(spacing: 10) {
                    if let p = d.currentPrice { Text(p).font(.subheadline.bold()).foregroundStyle(.green) }
                    Text(verifyName(d.verification)).font(.caption)
                        .foregroundStyle(d.verification == "official" ? .green : .orange)
                    Text(d.region == "cn" ? "大陆可参与" : "海外").font(.caption).foregroundStyle(.secondary)
                    if let dl = d.deadlineDate {
                        Text("截止 " + dl.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(.orange)
                    }
                    Spacer()
                    Image(systemName: store.favorites.contains(d.fingerprint) ? "star.fill" : "star")
                        .foregroundStyle(.yellow)
                        .onTapGesture { store.toggleFav(d) }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(hero ? 0.12 : 0.07))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.green.opacity(hero ? 0.6 : 0.2)))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

struct DetailView: View {
    var deal: Deal
    @ObservedObject var store: Store
    @Environment(\.openURL) var openURL
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(deal.brand + " · " + catName(deal.category)).font(.subheadline).foregroundStyle(.green)
                    Text(deal.title).font(.title2.bold())
                    Text(deal.summary)
                    row("类型", typeName(deal.dealType))
                    if let p = deal.currentPrice { row("现价", p) }
                    if let p = deal.originalPrice { row("原价", p) }
                    row("核实状态", verifyName(deal.verification))
                    row("适用地区", deal.region == "cn" ? "中国大陆" : "海外")
                    if let dl = deal.deadlineDate {
                        row("截止时间", dl.formatted(date: .complete, time: .shortened))
                    }
                    if let c = deal.conditions { row("领取条件", c) }
                    if let s = deal.steps { row("领取步骤", s) }
                    if let c = deal.potentialCost { row("潜在费用", c) }
                    row("信息来源", deal.sourceName)
                    if let url = deal.link {
                        Button {
                            openURL(url)
                        } label: {
                            Text("打开官方领取页面").bold().frame(maxWidth: .infinity).padding()
                                .background(Color.green).foregroundStyle(.black)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    Button(store.favorites.contains(deal.fingerprint) ? "取消收藏" : "收藏") {
                        store.toggleFav(deal)
                    }.frame(maxWidth: .infinity)
                }
                .padding(18)
            }
            .navigationTitle("福利详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }

    func row(_ k: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(k).font(.caption).foregroundStyle(.secondary)
            Text(v)
        }
    }
}

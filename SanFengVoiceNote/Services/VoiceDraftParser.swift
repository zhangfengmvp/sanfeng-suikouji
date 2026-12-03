import Foundation

/// 本地规则解析：日期一律本地判断（绝不取模型日期），金额/分类/地点先本地解析。
enum VoiceDraftParser {

    // MARK: - 日期（本地计算）

    /// 解析优先级：相对词(今天/昨天/前天/大前天/N天前) → X月X日/号 → 仅月份 → 默认今天。
    /// "10月20号" → 今年10月20日；"10月份"（只有月份没有日期）→ 该月最后一天；
    /// 支持 去年/前年/今年 或 四位年份 前缀；解析结果若落在未来则回退到去年同日。
    static func parseDate(in text: String) -> Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        if text.contains("今天") || text.contains("今日") { return today }
        if text.contains("昨天") || text.contains("昨日") { return calendar.date(byAdding: .day, value: -1, to: today)! }
        if text.contains("大前天") { return calendar.date(byAdding: .day, value: -3, to: today)! }
        if text.contains("前天") { return calendar.date(byAdding: .day, value: -2, to: today)! }
        // N天前 / N天之前 / N 天前
        if let m = text.range(of: "([0-9一二三四五六七八九十]+)\\s*天(之前|前)", options: .regularExpression) {
            let sub = String(text[m])
            let n = parseChineseOrArabicNumber(sub.replacingOccurrences(of: "天", with: "")
                .replacingOccurrences(of: "之前", with: "")
                .replacingOccurrences(of: "前", with: ""))
            if let n, n > 0, n <= 3650 {
                return calendar.date(byAdding: .day, value: -n, to: today)!
            }
        }

        let cn = "[0-9一二两三四五六七八九十]{1,3}"
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)

        // X月X日 / X月X号（可带年份前缀）
        if let regex = try? NSRegularExpression(pattern: "(前年|去年|今年)?\\s*(\\d{4}年)?\\s*(\(cn))月(\(cn))[日号]") {
            if let m = regex.firstMatch(in: text, range: full) {
                let yearWord = m.range(at: 1).location != NSNotFound ? ns.substring(with: m.range(at: 1)) : ""
                let explicitYear = m.range(at: 2).location != NSNotFound ? Int(ns.substring(with: m.range(at: 2)).replacingOccurrences(of: "年", with: "")) : nil
                guard let month = parseChineseOrArabicNumber(ns.substring(with: m.range(at: 3))),
                      let day = parseChineseOrArabicNumber(ns.substring(with: m.range(at: 4))),
                      month >= 1, month <= 12, day >= 1, day <= 31 else { return today }
                return resolveDate(yearWord: yearWord, explicitYear: explicitYear,
                                   month: month, day: day, isMonthOnly: false, today: today)
            }
        }

        // 仅月份（后面不跟 日/号/数字，避免误吃"10月20号"）
        if let regex = try? NSRegularExpression(pattern: "(前年|去年|今年)?\\s*(\\d{4}年)?\\s*(\(cn))月(?![日号0-9一二两三四五六七八九十])") {
            if let m = regex.firstMatch(in: text, range: full) {
                let yearWord = m.range(at: 1).location != NSNotFound ? ns.substring(with: m.range(at: 1)) : ""
                let explicitYear = m.range(at: 2).location != NSNotFound ? Int(ns.substring(with: m.range(at: 2)).replacingOccurrences(of: "年", with: "")) : nil
                guard let month = parseChineseOrArabicNumber(ns.substring(with: m.range(at: 3))),
                      month >= 1, month <= 12 else { return today }
                return resolveDate(yearWord: yearWord, explicitYear: explicitYear,
                                   month: month, day: nil, isMonthOnly: true, today: today)
            }
        }

        return today
    }

    /// 由 年份前缀/显式年份 + 月（+日）构造日期；isMonthOnly 时取该月最后一天；
    /// 结果在未来则回退去年。
    private static func resolveDate(yearWord: String,
                                    explicitYear: Int?,
                                    month: Int,
                                    day: Int?,
                                    isMonthOnly: Bool,
                                    today: Date) -> Date {
        let calendar = Calendar.current
        let thisYear = calendar.component(.year, from: today)
        var year = explicitYear ?? thisYear
        if yearWord == "去年" { year = thisYear - 1 }
        if yearWord == "前年" { year = thisYear - 2 }

        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day ?? 1
        guard var date = calendar.date(from: comps) else { return today }

        if isMonthOnly {
            // 该月最后一天 = 下月1号 - 1天
            guard let nextFirst = calendar.date(byAdding: .month, value: 1, to: date),
                  let lastDay = calendar.date(byAdding: .day, value: -1, to: nextFirst) else { return today }
            date = lastDay
        }
        date = calendar.startOfDay(for: date)

        // 未来日期（如 1 月说"10月20号"）→ 回退一年
        if date > today, explicitYear == nil, yearWord.isEmpty,
           let prev = calendar.date(byAdding: .year, value: -1, to: date) {
            date = calendar.startOfDay(for: prev)
        }
        return date
    }

    // MARK: - 金额（分）

    /// 返回（分, 命中的原始片段）
    static func parseAmountCents(in text: String) -> (cents: Int, raw: String)? {
        let ns = text as NSString
        // 规则一：数字 + 块/元 单位（含 "38块5"、"38块半" 小数）
        let unitPattern = "([\\d零一二三四五六七八九十百千万两]+)\\s*(?:块钱|块五|块|元|圆|￥|¥|块钱人民币)(?:\\s*([0-9]|五|半))?"
        if let regex = try? NSRegularExpression(pattern: unitPattern) {
            var best: (Int, String)?
            for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let whole = ns.substring(with: m.range)
                let numStr = ns.substring(with: m.range(at: 1))
                guard var value = parseChineseOrArabicDecimal(numStr), value > 0 else { continue }
                if m.range(at: 2).location != NSNotFound {
                    let fracRaw = ns.substring(with: m.range(at: 2))
                    let fracValue: Double = {
                        if fracRaw == "半" { return 0.5 }
                        if let d = Int(fracRaw) { return Double(d) / 10.0 }
                        return 0.5
                    }()
                    value += fracValue
                }
                let cents = Int((value * 100).rounded())
                if best == nil || cents > best!.0 { best = (cents, whole) }
            }
            if let best { return best }
        }
        // 规则二：裸数字兜底（"加油 300"、"工资到账 12000"）
        if let regex = try? NSRegularExpression(pattern: "[0-9]{2,8}") {
            var best: (Int, String)?
            for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let raw = ns.substring(with: m.range)
                guard let v = Int(raw), v > 0 else { continue }
                let cents = v * 100
                if best == nil || cents > best!.0 { best = (cents, raw) }
            }
            if let best { return best }
        }
        return nil
    }

    // MARK: - 类型

    static func parseType(in text: String) -> TransactionType {
        let incomeKeywords = ["工资", "到账", "收入", "奖金", "红包", "报销", "进账", "理财收益", "分红", "收了", "入账", "发工资", "薪"]
        for k in incomeKeywords where text.contains(k) { return .income }
        return .expense
    }

    // MARK: - 分类

    static func parseCategory(in text: String, type: TransactionType) -> String {
        let expenseMap: [(keywords: [String], categoryId: String)] = [
            (["吃", "饭", "餐", "外卖", "咖啡", "奶茶", "早点", "早餐", "午餐", "晚餐", "宵夜", "面", "菜"], "food"),
            (["打车", "地铁", "公交", "加油", "火车", "机票", "停车", "洗车", "充电", "通勤"], "transport"),
            (["买", "淘宝", "京东", "拼多多", "购物", "衣服", "鞋", "裤子", "外卖"], "shopping"),
            (["房租", "水电", "物业", "燃气", "宽带", "话费", "网费"], "housing"),
            (["电影", "游戏", "旅游", "门票", "ktv", "KTV", "健身", "书"], "entertainment"),
            (["药", "医院", "看病", "挂号", "体检", "牙"], "health"),
            (["日用", "纸", "洗衣", "快递"], "daily"),
        ]
        if type == .income {
            if text.contains("工资") { return "salary" }
            if text.contains("奖金") { return "bonus" }
            if text.contains("理财") || text.contains("收益") || text.contains("分红") { return "investment" }
            return "other_income"
        }
        for entry in expenseMap {
            for k in entry.keywords where text.contains(k) { return entry.categoryId }
        }
        return "other_expense"
    }

    // MARK: - 地点（保留用户原话，不做行政归一化）

    static func parsePlace(in text: String) -> String? {
        let channels = ["美团", "饿了么", "京东", "淘宝", "天猫", "拼多多", "抖音", "微信", "支付宝", "加油站", "超市", "便利店", "菜市场", "食堂", "餐厅"]
        for c in channels where text.contains(c) { return c }

        // "在XX吃饭" → 提取"在"与动词之间的地点
        if let r = text.range(of: "在(.{1,12}?)(买|花|吃|点|加油|打车|充|坐|停|缴|叫)", options: .regularExpression) {
            var m = String(text[r])
            m.removeFirst() // 去掉"在"
            for verb in ["买", "花", "吃", "点", "加油", "打车", "充", "坐", "停", "缴", "叫"] where m.hasSuffix(verb) {
                m.removeLast(verb.count)
            }
            let trimmed = m.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && !isNumberLike(trimmed) { return trimmed }
        }
        return nil
    }

    // MARK: - 城市/省份（文本中出现地名时优先于定位/默认城市）

    /// 省份 + 主要城市/区县关键词（≥2 字，避免误匹配）
    static let provinceNames: [String] = [
        "北京", "上海", "天津", "重庆",
        "河北", "山西", "辽宁", "吉林", "黑龙江", "江苏", "浙江", "安徽",
        "福建", "江西", "山东", "河南", "湖北", "湖南", "广东", "海南",
        "四川", "贵州", "云南", "陕西", "甘肃", "青海", "台湾",
        "内蒙古", "广西", "西藏", "宁夏", "新疆", "香港", "澳门",
    ]
    static let cityNames: [String] = [
        // 直辖市
        "北京", "上海", "天津", "重庆",
        // 省会/首府
        "石家庄", "太原", "呼和浩特", "沈阳", "长春", "哈尔滨", "南京", "杭州",
        "合肥", "福州", "南昌", "济南", "郑州", "武汉", "长沙", "广州",
        "南宁", "海口", "成都", "贵阳", "昆明", "拉萨", "西安", "兰州",
        "西宁", "银川", "乌鲁木齐",
        // 主要城市
        "深圳", "苏州", "青岛", "大连", "厦门", "宁波", "无锡", "佛山",
        "东莞", "珠海", "温州", "烟台", "泉州", "常州", "绍兴", "嘉兴",
        "洛阳", "襄阳", "宜昌", "桂林", "丽江", "大理", "三亚", "绵阳",
    ]

    /// 从文本中识别地名：优先"省份+城市"连写（山西太原/山西省太原市），
    /// 其次单独城市，再次单独省份；未识别返回 nil。
    static func parseCity(in text: String) -> String? {
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)

        func firstOccurrence(_ names: [String]) -> (name: String, range: NSRange)? {
            var best: (String, NSRange)?
            for n in names {
                guard let regex = try? NSRegularExpression(pattern: NSRegularExpression.escapedPattern(for: n)) else { continue }
                if let m = regex.firstMatch(in: text, range: full) {
                    if best == nil || m.range.location < best!.1.location { best = (n, m.range) }
                }
            }
            return best
        }

        /// 去掉"省/市"行政后缀
        func clean(_ s: String) -> String {
            (s.hasSuffix("省") || s.hasSuffix("市")) ? String(s.dropLast()) : s
        }

        let p = firstOccurrence(provinceNames)
        let c = firstOccurrence(cityNames)

        switch (p, c) {
        case (nil, nil):
            return nil
        case (let p?, nil):
            return clean(p.name)
        case (nil, let c?):
            return clean(c.name)
        case (let p?, let c?):
            // 同一位置命中（直辖市等）→ 单一地名
            if p.range.location == c.range.location { return clean(p.name) }
            // 连写（山西太原 / 山西省太原市，中间最多隔一个"省"字或空白）→ 合并
            if c.range.location >= p.range.location + p.range.length,
               c.range.location - (p.range.location + p.range.length) <= 1 {
                return clean(p.name) + clean(c.name)
            }
            // 不相邻：城市更具体，优先城市
            return clean(c.name)
        }
    }

    // MARK: - 备注

    static func parseNote(in text: String, amountRaw: String?) -> String? {
        var cleaned = text
        if let raw = amountRaw { cleaned = cleaned.replacingOccurrences(of: raw, with: "") }
        for word in ["今天", "昨日", "昨天", "前天", "大前天"] { cleaned = cleaned.replacingOccurrences(of: word, with: "") }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.count > 20 { cleaned = String(cleaned.prefix(20)) }
        return cleaned.isEmpty ? nil : cleaned
    }

    /// 一句话 → 草稿。
    /// city 逻辑：文本中出现省/市/区县地名时优先使用文本地名（如"山西太原"），
    /// 否则使用传入的默认城市（定位/设置）。
    static func parse(transcript: String, city: String?) -> VoiceDraft {
        let type = parseType(in: transcript)
        let amount = parseAmountCents(in: transcript)
        let category = parseCategory(in: transcript, type: type)
        let textCity = parseCity(in: transcript)
        var place = parsePlace(in: transcript)
        // 地名归入 city 后，place 里若重复出现则剥离，避免两处展示同一地名
        if let textCity, let p = place {
            var stripped = p.replacingOccurrences(of: textCity, with: "")
            if stripped != p {
                stripped = stripped.trimmingCharacters(in: .whitespacesAndNewlines)
                stripped = stripped.hasPrefix("的") ? String(stripped.dropFirst()) : stripped
                place = stripped.isEmpty ? nil : stripped
            }
        }
        let note = parseNote(in: transcript, amountRaw: amount?.raw)
        return VoiceDraft(
            transcript: transcript,
            type: type,
            amountCents: amount?.cents,
            categoryId: category,
            note: note,
            place: place,
            occurredAt: parseDate(in: transcript),
            city: textCity ?? city
        )
    }

    // MARK: - 中文数字

    static func parseChineseOrArabicNumber(_ s: String) -> Int? {
        if let d = Int(s) { return d }
        let v = chineseNumberToValue(s)
        return v.map { Int($0) }
    }

    static func parseChineseOrArabicDecimal(_ s: String) -> Double? {
        if let d = Double(s) { return d }
        return chineseNumberToValue(s)
    }

    /// 支持"三十八""十三""一百二十""两万三千""三十八点五"等口述写法
    static func chineseNumberToValue(_ s: String) -> Double? {
        let digits: [String: Double] = ["零": 0, "一": 1, "二": 2, "两": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9]
        let units: [String: Double] = ["十": 10, "百": 100, "千": 1000, "万": 10000]

        if s.contains("点") {
            let parts = s.components(separatedBy: "点")
            guard parts.count == 2, let intVal = chineseNumberToValue(parts[0]) else { return nil }
            var frac = 0.0
            var scale = 0.1
            for ch in parts[1] {
                guard let d = digits[String(ch)] else { return nil }
                frac += d * scale
                scale /= 10
            }
            return intVal + frac
        }

        var total = 0.0
        var section = 0.0
        var number = 0.0
        for ch in s {
            let c = String(ch)
            if let d = digits[c] {
                number = d
            } else if let u = units[c] {
                if u == 10000 {
                    section = (section + max(number, 1)) * u
                    total += section
                    section = 0
                } else {
                    section += max(number, 1) * u
                }
                number = 0
            } else if c == "零" {
                continue
            } else {
                return nil
            }
        }
        let result = total + section + number
        return result > 0 ? result : nil
    }

    private static func isNumberLike(_ s: String) -> Bool {
        !s.isEmpty && s.allSatisfy { $0.isNumber || "零一二三四五六七八九十百千万".contains($0) }
    }
}

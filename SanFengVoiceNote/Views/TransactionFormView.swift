import SwiftUI

/// 手动记账 / 编辑 / 语音草稿预填（交互稿定稿版：含平台/渠道快捷芯片、日期快捷选择）。
struct TransactionFormView: View {
    @EnvironmentObject private var store: LedgerDataStore
    @Environment(\.dismiss) private var dismiss

    /// 新建时可从语音草稿预填
    var draft: VoiceDraft?
    /// 编辑已有账单
    var existing: Transaction?
    /// 保存成功回调（悬浮层补全场景用于回首页高亮）
    var onSaved: ((Transaction) -> Void)?

    private let quickPlaces = ["美团", "淘宝", "京东", "线下"]

    @State private var type: TransactionType = .expense
    @State private var amountInput: String = ""
    @State private var categoryId: String = "food"
    @State private var note: String = ""
    @State private var place: String = ""
    @State private var city: String = ""
    @State private var owner: String = OwnerID.me
    @State private var occurredAt: Date = Date()
    @State private var dateChoice: DateChoice = .today
    @State private var errorMessage: String?
    @State private var cityResolving = false

    enum DateChoice: String, CaseIterable, Identifiable {
        case today = "今天"
        case yesterday = "昨天"
        case dayBefore = "前天"
        case custom = "自选"
        var id: String { rawValue }
    }

    init(draft: VoiceDraft? = nil,
         existing: Transaction? = nil,
         onSaved: ((Transaction) -> Void)? = nil) {
        self.draft = draft
        self.existing = existing
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("类型") {
                    Picker("类型", selection: $type) {
                        ForEach(TransactionType.allCases) { t in
                            Text(t.displayName).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: type) { newValue in
                        categoryId = defaultCategory(for: newValue)
                    }
                }

                Section("金额") {
                    HStack {
                        Text("¥")
                        TextField("0.00", text: $amountInput)
                            .keyboardType(.decimalPad)
                            .font(.title3)
                    }
                }

                Section("分类") {
                    Picker("分类", selection: $categoryId) {
                        ForEach(Category.fallback.filter { $0.type == type }) { c in
                            Label {
                                Text(c.name)
                            } icon: {
                                Text(c.icon)
                            }
                            .tag(c.id)
                        }
                    }
                }

                Section("平台 / 渠道（可选）") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(quickPlaces, id: \.self) { name in
                                Button {
                                    place = (place == name) ? "" : name
                                } label: {
                                    Text(name)
                                        .font(.system(size: 13, weight: .semibold))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .background(
                                            Capsule().fill(place == name
                                                           ? Color(red: 0.42, green: 0.36, blue: 0.9)
                                                           : Color(.tertiarySystemFill))
                                            )
                                        .foregroundColor(place == name ? .white : .primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    TextField("自定义渠道（如 楼下超市）", text: $place)
                }

                Section("详情") {
                    TextField("备注", text: $note)
                    HStack {
                        TextField("城市/区县", text: $city)
                        Button {
                            resolveCity()
                        } label: {
                            if cityResolving {
                                ProgressView()
                            } else {
                                Image(systemName: "location")
                            }
                        }
                        .disabled(cityResolving)
                    }
                    Picker("日期", selection: $dateChoice) {
                        ForEach(DateChoice.allCases) { c in
                            Text(c.rawValue).tag(c)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: dateChoice) { choice in
                        applyDateChoice(choice)
                    }
                    if dateChoice == .custom {
                        DatePicker("具体日期", selection: $occurredAt, displayedComponents: .date)
                    }
                    Picker("归属人", selection: $owner) {
                        ForEach(store.settings.members) { m in
                            Text(m.displayName).tag(m.id)
                        }
                    }
                }

                if let error = errorMessage {
                    Text(error).foregroundColor(.red).font(.footnote)
                }
            }
            .navigationTitle(existing != nil ? "编辑账单" : "手动记账")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                }
            }
            .onAppear(perform: prefill)
        }
    }

    private func prefill() {
        if let t = existing {
            type = t.type
            amountInput = String(format: "%.2f", Double(t.amountCents) / 100.0)
            categoryId = t.categoryId
            note = t.note ?? ""
            place = t.place ?? ""
            city = t.city ?? store.settings.defaultCity
            owner = t.owner
            occurredAt = t.occurredDate ?? Date()
        } else if let d = draft {
            type = d.type
            if let cents = d.amountCents {
                amountInput = String(format: "%.2f", Double(cents) / 100.0)
            }
            categoryId = d.categoryId
            note = d.note ?? ""
            place = d.place ?? ""
            city = d.city ?? store.settings.defaultCity
            owner = OwnerID.me
            occurredAt = d.occurredAt
        } else {
            city = store.settings.defaultCity
        }
        syncDateChoice()
    }

    /// 按当前 occurredAt 反推日期快捷选择
    private func syncDateChoice() {
        if Calendar.current.isDateInToday(occurredAt) {
            dateChoice = .today
        } else if Calendar.current.isDateInYesterday(occurredAt) {
            dateChoice = .yesterday
        } else if let dayBefore = Calendar.current.date(byAdding: .day, value: -2, to: Date()),
                  Calendar.current.isDate(occurredAt, inSameDayAs: dayBefore) {
            dateChoice = .dayBefore
        } else {
            dateChoice = .custom
        }
    }

    private func defaultCategory(for t: TransactionType) -> String {
        t == .expense ? "food" : "other_income"
    }

    /// 日期快捷选择：保留原时间的时分秒（新建则用当前时分秒）
    private func applyDateChoice(_ choice: DateChoice) {
        let calendar = Calendar.current
        let base: Date
        if let d = draft {
            base = d.occurredAt
        } else if let t = existing {
            base = t.occurredDate ?? Date()
        } else {
            base = Date()
        }
        let dayOffset: Int
        switch choice {
        case .today: dayOffset = 0
        case .yesterday: dayOffset = -1
        case .dayBefore: dayOffset = -2
        case .custom: return // 交给 DatePicker
        }
        if let newDay = calendar.date(byAdding: .day, value: dayOffset, to: Date()) {
            var comps = calendar.dateComponents([.year, .month, .day], from: newDay)
            let time = calendar.dateComponents([.hour, .minute, .second], from: base)
            comps.hour = time.hour
            comps.minute = time.minute
            comps.second = time.second
            occurredAt = calendar.date(from: comps) ?? newDay
        }
    }

    /// 定位解析城市，失败静默保留默认城市（绝不阻塞记账）
    private func resolveCity() {
        cityResolving = true
        LocationService.shared.resolveCity { result in
            DispatchQueue.main.async {
                cityResolving = false
                if let result = result {
                    city = result
                }
            }
        }
    }

    private func save() {
        errorMessage = nil
        guard let cents = TransactionRepository.cents(fromYuan: amountInput), cents > 0 else {
            errorMessage = "请输入有效金额"
            return
        }
        do {
            if let t = existing {
                var updated = t
                updated.type = type
                updated.amountCents = cents
                updated.categoryId = categoryId
                updated.note = note.isEmpty ? nil : note
                updated.place = place.isEmpty ? nil : place
                updated.city = city.isEmpty ? store.settings.defaultCity : city
                updated.owner = owner
                updated.occurredAt = mergedOccurredAt(newDay: occurredAt, oldDate: t.occurredDate)
                try TransactionRepository.update(updated)
                onSaved?(updated)
            } else {
                let created = try TransactionRepository.create(
                    type: type,
                    amountCents: cents,
                    categoryId: categoryId,
                    note: note,
                    place: place,
                    city: city,
                    owner: owner,
                    occurredAt: occurredAt
                )
                onSaved?(created)
            }
            dismiss()
        } catch {
            // 保存校验失败必须明确报错，绝不误报成功（踩坑教训 #3）
            errorMessage = "保存失败：\(error.localizedDescription)"
        }
    }

    /// 保留原时间中的时分秒，只改日期部分
    private func mergedOccurredAt(newDay: Date, oldDate: Date?) -> String {
        let calendar = Calendar.current
        var comps = calendar.dateComponents([.year, .month, .day], from: newDay)
        if let old = oldDate {
            let oldTime = calendar.dateComponents([.hour, .minute, .second], from: old)
            comps.hour = oldTime.hour
            comps.minute = oldTime.minute
            comps.second = oldTime.second
        }
        let merged = calendar.date(from: comps) ?? newDay
        return Formatters.isoString(from: merged)
    }
}

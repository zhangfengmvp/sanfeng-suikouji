import Foundation

struct Member: Identifiable, Equatable {
    let id: String
    let displayName: String
}

enum OwnerID {
    static let me = "person.me"
    static let spouse = "person.spouse"
}

struct AppSettings: Codable, Equatable {
    var defaultCity: String = "北京"
    var useLocationForCity: Bool = true
    var ownerMeName: String = "我"
    var ownerSpouseName: String = "老公"
    var apiBaseURL: String = ""
    var apiToken: String = ""

    var members: [Member] {
        [Member(id: OwnerID.me, displayName: ownerMeName),
         Member(id: OwnerID.spouse, displayName: ownerSpouseName)]
    }

    /// 显示时按归属 id 动态取名：历史账单只保存 owner id，改名后无需更新任何历史数据。
    func memberName(for id: String) -> String {
        let trimmedMe = ownerMeName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSpouse = ownerSpouseName.trimmingCharacters(in: .whitespacesAndNewlines)
        if id == OwnerID.me { return trimmedMe.isEmpty ? "我" : trimmedMe }
        if id == OwnerID.spouse { return trimmedSpouse.isEmpty ? "配偶" : trimmedSpouse }
        return id
    }
}

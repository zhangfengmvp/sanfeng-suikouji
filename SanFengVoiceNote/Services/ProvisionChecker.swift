import Foundation

/// 读取 App 自身 embedded.mobileprovision 的签名有效期。
/// 免费签名 7 天有效；过期后 App 无法打开（数据不丢，重签覆盖安装即恢复）。
enum ProvisionChecker {

    /// 解析 mobileprovision（CMS 签名的 plist）中的 ExpirationDate
    static func expirationDate() -> Date? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              // mobileprovision = CMS 包装的 plist，直接定位 <plist>…</plist> 段解析
              let start = data.range(of: Data("<plist".utf8)),
              let end = data.range(of: Data("</plist>".utf8)),
              start.lowerBound < end.upperBound else { return nil }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(
            from: plistData, options: [], format: nil) as? [String: Any] else { return nil }
        return plist["ExpirationDate"] as? Date
    }

    /// 剩余天数（按自然日；到期当天为 0）。无法读取时返回 nil。
    static func daysRemaining(from now: Date = Date()) -> Int? {
        guard let exp = expirationDate() else { return nil }
        let cal = Calendar.current
        return cal.dateComponents([.day],
                                  from: cal.startOfDay(for: now),
                                  to: cal.startOfDay(for: exp)).day
    }
}

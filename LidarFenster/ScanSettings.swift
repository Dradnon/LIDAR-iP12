import UIKit

struct ScanSettings: Codable {
    var distanceColors = true
    var red: Float = 1
    var green: Float = 0.85
    var blue: Float = 0.1
    var lifetime: Double = 3
    var keepUntilLimit = false
    var sizeIndex = 1
    var maxPoints = 50_000
    var minimumConfidence = 0
    var smoothing = false
    var range: Float = 5

    var color: UIColor {
        UIColor(red: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: 1)
    }

    static func load() -> ScanSettings {
        guard let data = UserDefaults.standard.data(forKey: "scanSettings"),
              let value = try? JSONDecoder().decode(ScanSettings.self, from: data)
        else { return ScanSettings() }
        return value
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: "scanSettings")
        }
    }
}

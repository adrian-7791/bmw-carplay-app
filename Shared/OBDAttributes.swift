import ActivityKit

struct OBDAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var speed: Int          // -1 = necunoscut
        var coolant: Int        // -1 = necunoscut, -2 = nesuportat
        var oil: Int
        var trans: Int
        var coolantTarget: Int
        var oilTarget: Int
        var transTarget: Int
    }
    var name: String
}

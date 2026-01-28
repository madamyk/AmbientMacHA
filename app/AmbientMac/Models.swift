import Foundation

struct EngineConfig: Codable {
    var mode: String = "edges_lr"
    var displayIndex: Int = 1
    var fps: Double = 5.0
    var edgeThickness: Double = 0.12
    var smoothing: Double = 0.25
    var transition: Double = 0.0
    var sendHA: Bool = false
    var haURL: String = ""
    var entityId: String = ""

    enum CodingKeys: String, CodingKey {
        case mode
        case displayIndex = "display_index"
        case fps
        case edgeThickness = "edge_thickness"
        case smoothing
        case transition
        case sendHA = "send_ha"
        case haURL = "ha_url"
        case entityId = "entity_id"
    }

    init() {}

    init(mode: String,
         displayIndex: Int,
         fps: Double,
         edgeThickness: Double,
         smoothing: Double,
         transition: Double,
         sendHA: Bool,
         haURL: String,
         entityId: String) {
        self.mode = mode
        self.displayIndex = displayIndex
        self.fps = fps
        self.edgeThickness = edgeThickness
        self.smoothing = smoothing
        self.transition = transition
        self.sendHA = sendHA
        self.haURL = haURL
        self.entityId = entityId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = (try? c.decode(String.self, forKey: .mode)) ?? "edges_lr"
        displayIndex = (try? c.decode(Int.self, forKey: .displayIndex)) ?? 1
        fps = (try? c.decode(Double.self, forKey: .fps)) ?? 5.0
        edgeThickness = (try? c.decode(Double.self, forKey: .edgeThickness)) ?? 0.12
        smoothing = (try? c.decode(Double.self, forKey: .smoothing)) ?? 0.25
        transition = (try? c.decode(Double.self, forKey: .transition)) ?? 0.0
        sendHA = (try? c.decode(Bool.self, forKey: .sendHA)) ?? false
        haURL = (try? c.decode(String.self, forKey: .haURL)) ?? ""
        entityId = (try? c.decode(String.self, forKey: .entityId)) ?? ""
    }
}

struct EngineStatus: Codable {
    var type: String
    var hex: String?
    var rgb: [Int]?
    var config: EngineConfig?
    var message: String?
}

enum DefaultsKeys {
    static let mode = "mode"
    static let displayIndex = "displayIndex"
    static let fps = "fps"
    static let edgeThickness = "edgeThickness"
    static let smoothing = "smoothing"
    static let transition = "transition"
    static let sendHA = "sendHA"
    static let haURL = "haURL"
    static let entityId = "entityId"
}

struct Defaults {
    static func register() {
        UserDefaults.standard.register(defaults: [
            DefaultsKeys.mode: "edges_lr",
            DefaultsKeys.displayIndex: 1,
            DefaultsKeys.fps: 5.0,
            DefaultsKeys.edgeThickness: 0.12,
            DefaultsKeys.smoothing: 0.25,
            DefaultsKeys.transition: 0.0,
            DefaultsKeys.sendHA: false,
            DefaultsKeys.haURL: "",
            DefaultsKeys.entityId: "",
        ])
    }

    static var mode: String {
        get { UserDefaults.standard.string(forKey: DefaultsKeys.mode) ?? "edges_lr" }
        set { UserDefaults.standard.set(newValue, forKey: DefaultsKeys.mode) }
    }

    static var displayIndex: Int {
        get { UserDefaults.standard.integer(forKey: DefaultsKeys.displayIndex) }
        set { UserDefaults.standard.set(newValue, forKey: DefaultsKeys.displayIndex) }
    }

    static var fps: Double {
        get { UserDefaults.standard.double(forKey: DefaultsKeys.fps) }
        set { UserDefaults.standard.set(newValue, forKey: DefaultsKeys.fps) }
    }

    static var edgeThickness: Double {
        get { UserDefaults.standard.double(forKey: DefaultsKeys.edgeThickness) }
        set { UserDefaults.standard.set(newValue, forKey: DefaultsKeys.edgeThickness) }
    }

    static var smoothing: Double {
        get { UserDefaults.standard.double(forKey: DefaultsKeys.smoothing) }
        set { UserDefaults.standard.set(newValue, forKey: DefaultsKeys.smoothing) }
    }

    static var transition: Double {
        get { UserDefaults.standard.double(forKey: DefaultsKeys.transition) }
        set { UserDefaults.standard.set(newValue, forKey: DefaultsKeys.transition) }
    }

    static var sendHA: Bool {
        get { UserDefaults.standard.bool(forKey: DefaultsKeys.sendHA) }
        set { UserDefaults.standard.set(newValue, forKey: DefaultsKeys.sendHA) }
    }

    static var haURL: String {
        get { UserDefaults.standard.string(forKey: DefaultsKeys.haURL) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: DefaultsKeys.haURL) }
    }

    static var entityId: String {
        get { UserDefaults.standard.string(forKey: DefaultsKeys.entityId) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: DefaultsKeys.entityId) }
    }

    static func currentConfig() -> EngineConfig {
        return EngineConfig(
            mode: mode,
            displayIndex: max(1, displayIndex),
            fps: clamp(fps, min: 1.0, max: 15.0),
            edgeThickness: clamp(edgeThickness, min: 0.05, max: 0.25),
            smoothing: clamp(smoothing, min: 0.05, max: 0.6),
            transition: clamp(transition, min: 0.0, max: 2.0),
            sendHA: sendHA,
            haURL: haURL,
            entityId: entityId
        )
    }
}

func clamp<T: Comparable>(_ v: T, min: T, max: T) -> T {
    if v < min { return min }
    if v > max { return max }
    return v
}

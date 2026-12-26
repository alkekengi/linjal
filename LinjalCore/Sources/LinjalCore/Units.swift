import Foundation

public enum RulerUnit: String, Codable, CaseIterable, Sendable {
    case px, pt, mm, cm, inch = "in"

    public var symbol: String { rawValue }

    public func pointsPerUnit(_ context: DisplayContext) -> Double {
        switch self {
        case .px: 1 / context.pixelsPerPoint
        case .pt: 1
        case .mm: 72 / 25.4
        case .cm: 72 / 2.54
        case .inch: 72
        }
    }
}

public struct DisplayContext: Equatable, Sendable {
    public let pixelsPerPoint: Double

    public init(pixelsPerPoint: Double) {
        self.pixelsPerPoint = pixelsPerPoint.isFinite && pixelsPerPoint > 0 ? pixelsPerPoint : 2
    }
}

public enum RulerConversion {
    public static func points(_ value: Double, _ unit: RulerUnit, _ context: DisplayContext) -> Double {
        value * unit.pointsPerUnit(context)
    }

    public static func value(_ points: Double, _ unit: RulerUnit, _ context: DisplayContext) -> Double {
        points / unit.pointsPerUnit(context)
    }
}

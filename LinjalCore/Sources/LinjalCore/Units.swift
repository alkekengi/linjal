import Foundation

public enum RulerUnit: String, Codable, CaseIterable, Sendable {
    case px, pt, mm, cm, inch = "in"

    public var symbol: String { rawValue }

    public func pointsPerUnit(_ context: DisplayContext) -> Double {
        switch self {
        case .px: 1 / context.pixelsPerPoint
        case .pt: 1
        case .mm: context.pointsPerMillimeter
        case .cm: context.pointsPerMillimeter * 10
        case .inch: context.pointsPerMillimeter * 25.4
        }
    }
}

public struct DisplayContext: Equatable, Sendable {
    public let pixelsPerPoint: Double
    /// Physical density of the display, so that mm, cm and in are real sizes.
    public let pointsPerMillimeter: Double
    public static let defaultPointsPerMillimeter = 72 / 25.4

    public init(pixelsPerPoint: Double, pointsPerMillimeter: Double = defaultPointsPerMillimeter) {
        self.pointsPerMillimeter = pointsPerMillimeter.isFinite && pointsPerMillimeter > 0
            ? pointsPerMillimeter : Self.defaultPointsPerMillimeter
        self.pixelsPerPoint = pixelsPerPoint.isFinite && pixelsPerPoint > 0 ? pixelsPerPoint : 2
    }
}

extension DisplayContext {
    /// Compares diagonals: displays often report sides rounded to a centimeter, and the
    /// two errors mostly cancel out. Displays of unknown size fall back to 72 points per inch.
    public static func pointsPerMillimeter(widthPoints: Double, heightPoints: Double,
                                           widthMillimeters: Double, heightMillimeters: Double) -> Double {
        let points = (widthPoints * widthPoints + heightPoints * heightPoints).squareRoot()
        let millimeters = (widthMillimeters * widthMillimeters + heightMillimeters * heightMillimeters).squareRoot()
        guard points.isFinite, points > 0, millimeters.isFinite, millimeters > 0 else {
            return defaultPointsPerMillimeter
        }
        return points / millimeters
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

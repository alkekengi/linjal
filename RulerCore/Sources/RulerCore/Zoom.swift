import Foundation

public struct Zoom: RawRepresentable, Codable, Equatable, Sendable {
    public static let min = 0.25
    public static let max = 4.0
    public static let standard = Zoom(1)
    public let rawValue: Double

    public init(_ raw: Double) {
        rawValue = raw.isFinite ? Swift.min(Self.max, Swift.max(Self.min, raw)) : 1
    }

    public init(rawValue: Double) {
        self.init(rawValue)
    }

    public init(from decoder: Decoder) throws {
        self.init(try decoder.singleValueContainer().decode(Double.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public func doubled() -> Zoom { Zoom(rawValue * 2) }
    public func halved() -> Zoom { Zoom(rawValue / 2) }
}

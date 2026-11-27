import Foundation

public enum RulerMode: String, Codable, Sendable {
    case floating, screenPinned
}

public enum RulerSide: String, CaseIterable, Codable, Sendable {
    case top, bottom, left, right
}

public enum RulerTheme: String, Codable, CaseIterable, Sendable {
    case apple, cyberpunk, brutalism, minimal, windows, cartoon, architect, invisible
}

public struct RulerMarker: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let side: RulerSide
    public var points: Double
    public let colorIndex: Int

    public init(id: UUID, side: RulerSide, points: Double, colorIndex: Int) {
        self.id = id
        self.side = side
        self.points = points
        self.colorIndex = colorIndex
    }
}

public struct RulerMeasurement: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let side: RulerSide
    public var startPoints: Double
    public var endPoints: Double
    public let colorIndex: Int

    public init(id: UUID, side: RulerSide, startPoints: Double, endPoints: Double, colorIndex: Int) {
        self.id = id
        self.side = side
        self.startPoints = startPoints
        self.endPoints = endPoints
        self.colorIndex = colorIndex
    }
}

public struct RulerSettings: Codable, Equatable, Sendable {
    public var mode: RulerMode = .screenPinned
    public var sides: Set<RulerSide> = [.top, .left]
    public var unit: RulerUnit = .px
    public var zoom = Zoom.standard
    public var markers: [RulerMarker] = []
    public var measurements: [RulerMeasurement] = []
    public var theme: RulerTheme = .apple
    public var alwaysVisible: Bool = true
    public var appearInCapture: Bool = false

    public init(mode: RulerMode = .screenPinned, sides: Set<RulerSide> = [.top, .left],
                unit: RulerUnit = .px, zoom: Zoom = .standard, markers: [RulerMarker] = [], measurements: [RulerMeasurement] = [],
                theme: RulerTheme = .apple, alwaysVisible: Bool = true, appearInCapture: Bool = false) {
        self.mode = mode
        self.sides = sides
        self.unit = unit
        self.zoom = zoom
        self.markers = markers
        self.measurements = measurements
        self.theme = theme
        self.alwaysVisible = alwaysVisible
        self.appearInCapture = appearInCapture
    }

    private enum CodingKeys: String, CodingKey { case mode, sides, unit, zoom, markers, measurements, theme, alwaysVisible, appearInCapture }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        mode = try values.decodeIfPresent(String.self, forKey: .mode).flatMap(RulerMode.init(rawValue:)) ?? .screenPinned
        let decodedSides = try values.decodeIfPresent([String].self, forKey: .sides)?.compactMap(RulerSide.init(rawValue:)) ?? []
        sides = decodedSides.isEmpty ? [.top, .left] : Set(decodedSides)
        unit = try values.decodeIfPresent(String.self, forKey: .unit).flatMap(RulerUnit.init(rawValue:)) ?? .px
        zoom = try values.decodeIfPresent(Double.self, forKey: .zoom).map { Zoom($0) } ?? .standard
        markers = try values.decodeIfPresent([RulerMarker].self, forKey: .markers) ?? []
        measurements = (try? values.decodeIfPresent([RulerMeasurement].self, forKey: .measurements)) ?? []
        theme = try values.decodeIfPresent(String.self, forKey: .theme).flatMap(RulerTheme.init(rawValue:)) ?? .apple
        alwaysVisible = (try? values.decodeIfPresent(Bool.self, forKey: .alwaysVisible)) ?? true
        appearInCapture = (try? values.decodeIfPresent(Bool.self, forKey: .appearInCapture)) ?? false
    }
}

public enum RulerCommand: Equatable, Sendable {
    case setMode(RulerMode), toggleSide(RulerSide), setUnit(RulerUnit), setZoom(Double)
    case setTheme(RulerTheme), toggleAlwaysVisible, toggleAppearInCapture
    case attachSide(RulerSide)
    case zoomIn, zoomOut, resetZoom, reset
    case addMarker(side: RulerSide, points: Double)
    case removeMarker(id: UUID), moveMarker(id: UUID, pointsDelta: Double), clearMarkers
    case addMeasurement(side: RulerSide, startPoints: Double, endPoints: Double)
    case removeMeasurement(id: UUID), clearMeasurements
}

public enum RulerReducer {
    public static func apply(_ command: RulerCommand, to settings: RulerSettings) -> RulerSettings {
        var result = settings
        switch command {
        case .setMode(let mode): result.mode = mode
        case .setTheme(let theme): result.theme = theme
        case .toggleAlwaysVisible: result.alwaysVisible.toggle()
        case .toggleAppearInCapture: result.appearInCapture.toggle()
        case .attachSide(let side):
            result.mode = .screenPinned
            result.sides = [side]
        case .toggleSide(let side):
            if result.sides.contains(side) {
                if result.sides.count > 1 { result.sides.remove(side) }
            } else {
                result.sides.insert(side)
            }
        case .setUnit(let unit): result.unit = unit
        case .setZoom(let raw): result.zoom = Zoom(raw)
        case .zoomIn: result.zoom = result.zoom.doubled()
        case .zoomOut: result.zoom = result.zoom.halved()
        case .resetZoom: result.zoom = .standard
        case .addMarker(let side, let points):
            if points.isFinite, points >= 0 {
                result.markers.append(RulerMarker(id: UUID(), side: side, points: points,
                                                  colorIndex: result.markers.count % 6))
            }
        case .removeMarker(let id): result.markers.removeAll { $0.id == id }
        case .moveMarker(let id, let delta):
            if delta.isFinite, let index = result.markers.firstIndex(where: { $0.id == id }) {
                let points = result.markers[index].points + delta
                if points.isFinite { result.markers[index].points = max(0, points) }
            }
        case .clearMarkers: result.markers.removeAll()
        case .addMeasurement(let side, let startPoints, let endPoints):
            guard startPoints.isFinite, endPoints.isFinite else { break }
            let start = max(0, min(startPoints, endPoints))
            let end = max(0, max(startPoints, endPoints))
            guard start < end, !result.measurements.contains(where: {
                $0.side == side && $0.startPoints == start && $0.endPoints == end
            }) else { break }
            result.measurements.append(RulerMeasurement(id: UUID(), side: side, startPoints: start,
                                                        endPoints: end, colorIndex: result.measurements.count % 6))
        case .removeMeasurement(let id): result.measurements.removeAll { $0.id == id }
        case .clearMeasurements: result.measurements.removeAll()
        case .reset: result = RulerSettings()
        }
        return result
    }
}

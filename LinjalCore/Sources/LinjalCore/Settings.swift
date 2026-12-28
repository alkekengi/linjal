import Foundation

public enum RulerMode: String, Codable, Sendable {
    case floating, screenPinned
}

public enum RulerSide: String, CaseIterable, Codable, Sendable {
    case top, bottom, left, right
}

public enum RulerTheme: String, Codable, CaseIterable, Sendable {
    case normal, invisible
}

public struct RulerMeasurement: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let side: RulerSide
    public var startPoints: Double
    public var endPoints: Double
    public var colorIndex: Int

    public init(id: UUID, side: RulerSide, startPoints: Double, endPoints: Double, colorIndex: Int) {
        self.id = id
        self.side = side
        self.startPoints = startPoints
        self.endPoints = endPoints
        self.colorIndex = colorIndex
    }
}

public enum GuideAxis: String, Codable, Sendable {
    case horizontal, vertical
}

/// A line across the screen. `points` is measured from the ruler's zero: downwards for a
/// horizontal guide, rightwards for a vertical one.
public struct RulerGuide: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let axis: GuideAxis
    public var points: Double
    public var colorIndex: Int

    public init(id: UUID, axis: GuideAxis, points: Double, colorIndex: Int) {
        self.id = id
        self.axis = axis
        self.points = points
        self.colorIndex = colorIndex
    }
}

/// Everything the user has placed on one display.
public struct RulerAnnotations: Codable, Equatable, Sendable {
    public var measurements: [RulerMeasurement]
    public var guides: [RulerGuide]

    public init(measurements: [RulerMeasurement] = [], guides: [RulerGuide] = []) {
        self.measurements = measurements
        self.guides = guides
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        measurements = (try? values.decodeIfPresent([RulerMeasurement].self, forKey: .measurements)) ?? []
        guides = (try? values.decodeIfPresent([RulerGuide].self, forKey: .guides)) ?? []
    }
}

public struct RulerSettings: Codable, Equatable, Sendable {
    public var mode: RulerMode = .screenPinned
    public var sides: Set<RulerSide> = [.top, .left]
    public var unit: RulerUnit = .px
    public var measurements: [RulerMeasurement] = []
    public var theme: RulerTheme = .normal
    public var alwaysVisible: Bool = true
    public var appearInCapture: Bool = false
    public var guides: [RulerGuide] = []
    public var guidesLocked: Bool = false
    /// Color given to new guides and measurements, as an index in the palette.
    public var currentColor: Int = RulerSettings.defaultColor
    public static let defaultColor = 4
    public static let colorCount = 6
    public var guidesHidden: Bool = false
    /// Guides stop at the steps of the unit, such as every 0.1 cm, instead of at every pixel.
    public var guidesSnap: Bool = false
    /// The display that `measurements` and `guides` belong to.
    public var activeDisplay: String?
    /// Annotations of every other display, connected or not.
    public var otherDisplays: [String: RulerAnnotations] = [:]

    public var annotations: RulerAnnotations {
        get { RulerAnnotations(measurements: measurements, guides: guides) }
        set {
            measurements = newValue.measurements
            guides = newValue.guides
        }
    }

    public init(mode: RulerMode = .screenPinned, sides: Set<RulerSide> = [.top, .left],
                unit: RulerUnit = .px, measurements: [RulerMeasurement] = [],
                theme: RulerTheme = .normal, alwaysVisible: Bool = true, appearInCapture: Bool = false) {
        self.mode = mode
        self.sides = sides
        self.unit = unit
        self.measurements = measurements
        self.theme = theme
        self.alwaysVisible = alwaysVisible
        self.appearInCapture = appearInCapture
    }

    private enum CodingKeys: String, CodingKey { case mode, sides, unit, measurements, theme, alwaysVisible, appearInCapture
        case guides, currentColor, guidesLocked, guidesHidden, guidesSnap, activeDisplay, otherDisplays
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        mode = try values.decodeIfPresent(String.self, forKey: .mode).flatMap(RulerMode.init(rawValue:)) ?? .screenPinned
        let decodedSides = try values.decodeIfPresent([String].self, forKey: .sides)?.compactMap(RulerSide.init(rawValue:)) ?? []
        sides = decodedSides.isEmpty ? [.top, .left] : Set(decodedSides)
        unit = try values.decodeIfPresent(String.self, forKey: .unit).flatMap(RulerUnit.init(rawValue:)) ?? .px
        annotations = try RulerAnnotations(from: decoder)
        theme = try values.decodeIfPresent(String.self, forKey: .theme).flatMap(RulerTheme.init(rawValue:)) ?? .normal
        alwaysVisible = (try? values.decodeIfPresent(Bool.self, forKey: .alwaysVisible)) ?? true
        appearInCapture = (try? values.decodeIfPresent(Bool.self, forKey: .appearInCapture)) ?? false
        let color = (try? values.decodeIfPresent(Int.self, forKey: .currentColor)) ?? Self.defaultColor
        currentColor = (0..<Self.colorCount).contains(color) ? color : Self.defaultColor
        guidesLocked = (try? values.decodeIfPresent(Bool.self, forKey: .guidesLocked)) ?? false
        guidesHidden = (try? values.decodeIfPresent(Bool.self, forKey: .guidesHidden)) ?? false
        guidesSnap = (try? values.decodeIfPresent(Bool.self, forKey: .guidesSnap)) ?? false
        activeDisplay = try? values.decodeIfPresent(String.self, forKey: .activeDisplay)
        otherDisplays = (try? values.decodeIfPresent([String: RulerAnnotations].self, forKey: .otherDisplays)) ?? [:]
    }
}

public enum RulerCommand: Equatable, Sendable {
    case setMode(RulerMode), toggleSide(RulerSide), setUnit(RulerUnit)
    case setTheme(RulerTheme), toggleAlwaysVisible, toggleAppearInCapture
    case attachSide(RulerSide)
    case reset
    case addMeasurement(side: RulerSide, startPoints: Double, endPoints: Double)
    case removeMeasurement(id: UUID), clearMeasurements
    case addGuide(id: UUID, axis: GuideAxis, points: Double)
    case moveGuide(id: UUID, points: Double), removeGuide(id: UUID)
    case setCurrentColor(Int), setGuideColor(id: UUID, color: Int)
    case setMeasurementColor(id: UUID, color: Int)
    case toggleGuidesLocked, toggleGuidesHidden, toggleGuidesSnap
    case activateDisplay(String)
    case clearLines(sides: Set<RulerSide>)
    case clearAllAnnotations
}

public enum RulerReducer {
    /// Applies an annotation command to the given display, leaving the others alone.
    public static func apply(_ command: RulerCommand, to settings: RulerSettings,
                             display: String) -> RulerSettings {
        guard display != settings.activeDisplay else { return apply(command, to: settings) }
        var target = settings
        target.annotations = settings.otherDisplays[display] ?? RulerAnnotations()
        var result = settings
        result.otherDisplays[display] = apply(command, to: target).annotations
        return result
    }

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
        case .addMeasurement(let side, let startPoints, let endPoints):
            guard startPoints.isFinite, endPoints.isFinite else { break }
            let start = max(0, min(startPoints, endPoints))
            let end = max(0, max(startPoints, endPoints))
            guard start < end, !result.measurements.contains(where: {
                $0.side == side && $0.startPoints == start && $0.endPoints == end
            }) else { break }
            result.measurements.append(RulerMeasurement(id: UUID(), side: side, startPoints: start,
                                                        endPoints: end, colorIndex: result.currentColor))
        case .removeMeasurement(let id): result.measurements.removeAll { $0.id == id }
        case .clearMeasurements: result.measurements.removeAll()
        case .clearLines(let sides):
            result.measurements.removeAll { sides.contains($0.side) }
            if sides.contains(.top) || sides.contains(.bottom) { result.guides.removeAll { $0.axis == .horizontal } }
            if sides.contains(.left) || sides.contains(.right) { result.guides.removeAll { $0.axis == .vertical } }
        case .clearAllAnnotations:
            result.measurements.removeAll()
            result.guides.removeAll()
        case .addGuide(let id, let axis, let points):
            guard points.isFinite, !result.guides.contains(where: { $0.id == id }) else { break }
            result.guides.append(RulerGuide(id: id, axis: axis, points: max(0, points),
                                            colorIndex: result.currentColor))
        case .moveGuide(let id, let points):
            if points.isFinite, let index = result.guides.firstIndex(where: { $0.id == id }) {
                result.guides[index].points = max(0, points)
            }
        case .setCurrentColor(let color):
            if (0..<RulerSettings.colorCount).contains(color) { result.currentColor = color }
        case .setGuideColor(let id, let color):
            if (0..<RulerSettings.colorCount).contains(color),
               let index = result.guides.firstIndex(where: { $0.id == id }) {
                result.guides[index].colorIndex = color
            }
        case .setMeasurementColor(let id, let color):
            if (0..<RulerSettings.colorCount).contains(color),
               let index = result.measurements.firstIndex(where: { $0.id == id }) {
                result.measurements[index].colorIndex = color
            }
        case .removeGuide(let id): result.guides.removeAll { $0.id == id }
        case .toggleGuidesLocked: result.guidesLocked.toggle()
        case .toggleGuidesHidden: result.guidesHidden.toggle()
        case .toggleGuidesSnap: result.guidesSnap.toggle()
        case .activateDisplay(let display):
            guard display != result.activeDisplay else { break }
            // The very first display takes what was placed before any display was known.
            if let previous = result.activeDisplay {
                result.otherDisplays[previous] = result.annotations
                result.annotations = result.otherDisplays[display] ?? RulerAnnotations()
            }
            result.otherDisplays[display] = nil
            result.activeDisplay = display
        case .reset: result = RulerSettings()
        }
        return result
    }
}

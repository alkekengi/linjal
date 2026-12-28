import Foundation

public enum TickKind: Equatable, Sendable {
    case minor, major
}

public struct Tick: Equatable, Sendable {
    public let value: Double
    public let offsetInPoints: Double
    public let kind: TickKind
    public let label: String?

    public init(value: Double, offsetInPoints: Double, kind: TickKind, label: String?) {
        self.value = value
        self.offsetInPoints = offsetInPoints
        self.kind = kind
        self.label = label
    }
}

public enum RulerMath {
    public static func majorStepValue(unit: RulerUnit, context: DisplayContext,
                                      targetMajorSpacing: Double = 80) -> Double {
        let pointsPerUnit = unit.pointsPerUnit(context)
        guard targetMajorSpacing.isFinite, targetMajorSpacing > 0,
              pointsPerUnit.isFinite, pointsPerUnit > 0 else { return 0 }
        let desired = targetMajorSpacing / pointsPerUnit
        guard desired.isFinite, desired > 0 else { return 0 }
        let magnitude = pow(10, floor(log10(desired)))
        guard magnitude.isFinite, magnitude > 0 else { return 0 }
        let fraction = desired / magnitude
        let step = (fraction <= 1 ? 1 : fraction <= 2 ? 2 : fraction <= 5 ? 5 : 10) * magnitude
        return step.isFinite ? step : 0
    }

    public static func ticks(
        lengthInPoints: Double, unit: RulerUnit, context: DisplayContext,
        zeroInset: Double, targetMajorSpacing: Double = 80, minMinorSpacing: Double = 6,
        maxTicks: Int = 4096
    ) -> [Tick] {
        let pointsPerUnit = unit.pointsPerUnit(context)
        guard lengthInPoints.isFinite, lengthInPoints >= 0, zeroInset.isFinite,
              targetMajorSpacing.isFinite, targetMajorSpacing > 0,
              minMinorSpacing.isFinite, minMinorSpacing >= 0, maxTicks > 0,
              pointsPerUnit.isFinite, pointsPerUnit > 0 else { return [] }

        let majorStep = majorStepValue(unit: unit, context: context, targetMajorSpacing: targetMajorSpacing)
        guard majorStep.isFinite, majorStep > 0 else { return [] }
        let minorStep = majorStep / 5
        let useMinor = minorStep > 0 && minorStep * pointsPerUnit >= minMinorSpacing
        let step = useMinor ? minorStep : majorStep
        let spacing = step * pointsPerUnit
        guard spacing.isFinite, spacing > 0 else { return [] }
        let firstIndex = max(0, ceil(-zeroInset / spacing))
        guard firstIndex.isFinite else { return [] }

        var result: [Tick] = []
        for index in 0..<maxTicks {
            let tickIndex = firstIndex + Double(index)
            let tickValue = tickIndex * step
            let offset = zeroInset + tickValue * pointsPerUnit
            guard offset.isFinite, offset <= lengthInPoints else { break }
            guard offset >= 0 else { continue }
            let major = !useMinor || tickIndex.truncatingRemainder(dividingBy: 5) == 0
            result.append(Tick(value: tickValue, offsetInPoints: offset, kind: major ? .major : .minor,
                               label: major ? format(tickValue, step: majorStep) : nil))
        }
        return result
    }

    public static func value(at offsetInPoints: Double, unit: RulerUnit,
                             context: DisplayContext, zeroInset: Double) -> Double {
        (offsetInPoints - zeroInset) / unit.pointsPerUnit(context)
    }

    public static func precisionStep(for unit: RulerUnit) -> Double {
        switch unit {
        case .px, .pt, .mm: 1
        case .cm: 0.1
        case .inch: 0.01
        }
    }

    /// The nearest step of the unit that is not past `maximum`.
    public static func snapped(_ points: Double, unit: RulerUnit, context: DisplayContext, maximum: Double) -> Double {
        let step = precisionStep(for: unit) * unit.pointsPerUnit(context)
        guard points.isFinite, maximum.isFinite, step.isFinite, step > 0 else { return points }
        return max(0, min((points / step).rounded(), (maximum / step).rounded(.down))) * step
    }

    /// The position of a guide: ten times finer than the steps of px, pt and mm, and hundredths of cm and in.
    public static func guideText(_ value: Double, unit: RulerUnit) -> String {
        let whole = abs(value - value.rounded()) < 0.0005
        let step = switch unit {
        case .px, .pt, .mm: 0.1
        case .cm, .inch: 0.01
        }
        return format(value, step: whole ? 1 : step)
    }

    public static func format(_ value: Double, step: Double) -> String {
        let decimals: Int
        if !step.isFinite || step >= 1 || step <= 0 { decimals = 0 }
        else if step >= 0.1 { decimals = 1 }
        else if step >= 0.01 { decimals = 2 }
        else { decimals = 3 }
        return String(format: "%.*f", locale: Locale(identifier: "en_US_POSIX"), decimals, value == 0 ? 0 : value)
    }
}

import Foundation
import XCTest
@testable import LinjalCore

final class LinjalCoreTests: XCTestCase {
    let display = DisplayContext(pixelsPerPoint: 2)

    func testConversions() {
        XCTAssertEqual(RulerConversion.points(100, .px, display), 50)
        XCTAssertEqual(RulerConversion.value(50, .px, display), 100)
        XCTAssertEqual(RulerConversion.value(RulerConversion.points(1, .inch, display), .mm, display), 25.4, accuracy: 1e-10)
        XCTAssertEqual(DisplayContext(pixelsPerPoint: .nan).pixelsPerPoint, 2)
        XCTAssertEqual(DisplayContext(pixelsPerPoint: 0).pixelsPerPoint, 2)
    }

    func testNiceMajorStepAndMinorSuppression() {
        let ticks = RulerMath.ticks(lengthInPoints: 500, unit: .pt, context: display, zeroInset: 0)
        XCTAssertEqual(ticks.filter { $0.kind == .major }.prefix(3).map(\.value), [0, 100, 200])
        XCTAssertTrue(ticks.contains { $0.kind == .minor })
        let majorOnly = RulerMath.ticks(lengthInPoints: 500, unit: .pt, context: display, zeroInset: 0, minMinorSpacing: 21)
        XCTAssertTrue(majorOnly.allSatisfy { $0.kind == .major })
    }

    func testOrderingInsetInverseAndBounds() {
        let ticks = RulerMath.ticks(lengthInPoints: 245, unit: .px, context: display, zeroInset: 30)
        XCTAssertEqual(ticks.first?.offsetInPoints, 30)
        XCTAssertTrue(zip(ticks, ticks.dropFirst()).allSatisfy { $0.offsetInPoints < $1.offsetInPoints })
        XCTAssertTrue(ticks.allSatisfy { $0.offsetInPoints <= 245 && $0.offsetInPoints >= 0 })
        for tick in ticks {
            XCTAssertEqual(RulerMath.value(at: tick.offsetInPoints, unit: .px, context: display, zeroInset: 30), tick.value, accuracy: 1e-10)
        }
        XCTAssertEqual(RulerMath.ticks(lengthInPoints: 10000, unit: .pt, context: display, zeroInset: 0, maxTicks: 3).count, 3)
        XCTAssertTrue(RulerMath.ticks(lengthInPoints: .nan, unit: .pt, context: display, zeroInset: 0).isEmpty)
    }

    func testReducerBoundsAndCodable() throws {
        let settings = RulerSettings(mode: .floating, sides: [.bottom], unit: .mm)
        XCTAssertEqual(try JSONDecoder().decode(RulerSettings.self, from: JSONEncoder().encode(settings)), settings)
    }

    func testDefaultSettingsAndReset() {
        let defaults = RulerSettings()
        XCTAssertEqual(defaults.mode, .screenPinned)
        XCTAssertEqual(defaults.sides, [.top, .left])
        XCTAssertEqual(defaults.unit, .px)
        XCTAssertEqual(defaults.theme, .normal)
        XCTAssertTrue(defaults.alwaysVisible)
        XCTAssertEqual(RulerReducer.apply(.reset, to: RulerSettings(mode: .floating, sides: [.right], unit: .cm, theme: .invisible, alwaysVisible: false)), defaults)
    }

    func testAlwaysVisibleToggleAndCodable() throws {
        let defaults = RulerSettings()
        let hidden = RulerReducer.apply(.toggleAlwaysVisible, to: defaults)
        XCTAssertFalse(hidden.alwaysVisible)
        XCTAssertEqual(RulerReducer.apply(.toggleAlwaysVisible, to: hidden), defaults)
        for settings in [defaults, hidden] {
            XCTAssertEqual(try JSONDecoder().decode(RulerSettings.self, from: JSONEncoder().encode(settings)), settings)
        }
        for json in ["{}", "{\"alwaysVisible\":null}", "{\"alwaysVisible\":\"invalid\"}"] {
            XCTAssertTrue(try JSONDecoder().decode(RulerSettings.self, from: Data(json.utf8)).alwaysVisible)
        }
    }

    func testThemesAndCodable() throws {
        for theme in RulerTheme.allCases {
            let settings = RulerReducer.apply(.setTheme(theme), to: RulerSettings(unit: .mm))
            XCTAssertEqual(settings.theme, theme)
            XCTAssertEqual(settings.unit, .mm)
            XCTAssertEqual(try JSONDecoder().decode(RulerSettings.self, from: JSONEncoder().encode(settings)), settings)
        }
    }

    func testUnknownThemesBecomeNormal() throws {
        for name in ["apple", "future"] {
            let settings = try JSONDecoder().decode(RulerSettings.self, from: Data("{\"theme\":\"\(name)\",\"unit\":\"cm\"}".utf8))
            XCTAssertEqual(settings.theme, .normal)
            XCTAssertEqual(settings.unit, .cm)
        }
    }

    func testToggleSides() {
        var settings = RulerSettings()
        settings = RulerReducer.apply(.toggleSide(.top), to: settings)
        XCTAssertEqual(settings.sides, [.left])
        XCTAssertEqual(RulerReducer.apply(.toggleSide(.left), to: settings), settings)
        settings = RulerReducer.apply(.toggleSide(.right), to: settings)
        XCTAssertEqual(settings.sides, [.left, .right])
        settings = RulerReducer.apply(.toggleSide(.bottom), to: settings)
        XCTAssertEqual(settings.sides, [.left, .bottom, .right])
        settings = RulerReducer.apply(.toggleSide(.top), to: settings)
        XCTAssertEqual(settings.sides, [.top, .left, .bottom, .right])
    }

    func testAttachSide() {
        let settings = RulerSettings(mode: .floating, sides: [.top, .left], unit: .mm)
        for side in RulerSide.allCases {
            let result = RulerReducer.apply(.attachSide(side), to: settings)
            XCTAssertEqual(result.mode, .screenPinned)
            XCTAssertEqual(result.sides, [side])
            XCTAssertEqual(result.unit, settings.unit)
        }
    }

    func testEverySidePairAndModeRoundTrip() throws {
        for first in RulerSide.allCases {
            for second in RulerSide.allCases where first != second {
                let single = RulerSettings(sides: [first])
                let pair = RulerReducer.apply(.toggleSide(second), to: single)
                XCTAssertEqual(pair.sides, [first, second])
                for next in RulerSide.allCases {
                    let result = RulerReducer.apply(.toggleSide(next), to: pair)
                    XCTAssertTrue((1...3).contains(result.sides.count))
                }
            }
        }
        for mode in [RulerMode.floating, .screenPinned] {
            let settings = RulerReducer.apply(.setMode(mode), to: RulerSettings())
            XCTAssertEqual(settings.sides, [.top, .left])
            XCTAssertEqual(try JSONDecoder().decode(RulerSettings.self, from: JSONEncoder().encode(settings)), settings)
        }
    }

    func testFormatting() {
        XCTAssertEqual(RulerMath.format(1.5, step: 0.5), "1.5")
        XCTAssertEqual(RulerMath.format(1.25, step: 0.05), "1.25")
        XCTAssertEqual(RulerMath.format(1.125, step: 0.005), "1.125")
    }

    func testPhysicalUnitsFollowTheDisplay() {
        // MacBook Air 13.6": 1470 x 956 points on 290.6 x 189 mm.
        let density = DisplayContext.pointsPerMillimeter(widthPoints: 1470, heightPoints: 956,
                                                         widthMillimeters: 290.57, heightMillimeters: 188.97)
        let laptop = DisplayContext(pixelsPerPoint: 2, pointsPerMillimeter: density)
        XCTAssertEqual(RulerConversion.value(1470, .cm, laptop), 29.06, accuracy: 0.01)
        XCTAssertEqual(RulerConversion.value(1470, .inch, laptop), 11.44, accuracy: 0.01)
        XCTAssertEqual(RulerConversion.value(1470, .px, laptop), 2940)
        XCTAssertEqual(DisplayContext.pointsPerMillimeter(widthPoints: 1920, heightPoints: 1080, widthMillimeters: 0,
                                                          heightMillimeters: 0), DisplayContext.defaultPointsPerMillimeter)
    }

    func testSettingsDecodeUnknownAndMissingValues() throws {
        let json = """
        {"mode":"future", "sides":["future", "right"], "unit":"future", "theme":"future",
         "guides":[{"id":"00000000-0000-0000-0000-000000000001", "axis":"vertical", "points":42, "colorIndex":1}]}
        """
        let settings = try JSONDecoder().decode(RulerSettings.self, from: Data(json.utf8))
        XCTAssertEqual(settings.mode, .screenPinned)
        XCTAssertEqual(settings.sides, [.right])
        XCTAssertEqual(settings.unit, .px)
        XCTAssertEqual(settings.theme, .normal)
        XCTAssertEqual(settings.guides, [RulerGuide(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, axis: .vertical, points: 42, colorIndex: 1)])

        let missing = try JSONDecoder().decode(RulerSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(missing, RulerSettings())

        let unknownSides = try JSONDecoder().decode(RulerSettings.self, from: Data("{\"sides\":[\"future\"],\"mode\":\"floating\",\"unit\":\"mm\",\"theme\":\"invisible\"}".utf8))
        XCTAssertEqual(unknownSides, RulerSettings(mode: .floating, unit: .mm, theme: .invisible))

        let emptySides = try JSONDecoder().decode(RulerSettings.self, from: Data("{\"sides\":[]}".utf8))
        XCTAssertEqual(emptySides, RulerSettings())
    }

    func testMajorStepValueMatchesTicks() {
        for unit in RulerUnit.allCases {
            let step = RulerMath.majorStepValue(unit: unit, context: display)
            let major = RulerMath.ticks(lengthInPoints: 500, unit: unit, context: display, zeroInset: 0)
                .filter { $0.kind == .major }
            XCTAssertEqual(major[1].value, step, accuracy: 1e-9)
        }
        XCTAssertEqual(RulerMath.majorStepValue(unit: .pt, context: display, targetMajorSpacing: .nan), 0)
    }

    func testPrecisionStep() {
        XCTAssertEqual(RulerMath.precisionStep(for: .px), 1)
        XCTAssertEqual(RulerMath.precisionStep(for: .pt), 1)
        XCTAssertEqual(RulerMath.precisionStep(for: .mm), 1)
        XCTAssertEqual(RulerMath.precisionStep(for: .cm), 0.1)
        XCTAssertEqual(RulerMath.precisionStep(for: .inch), 0.01)
        XCTAssertEqual(RulerMath.format(756, step: RulerMath.precisionStep(for: .px)), "756")
    }

    func testGuideTextShowsWhereTheGuideIs() {
        XCTAssertEqual(RulerMath.guideText(14.28, unit: .cm), "14.28")
        XCTAssertEqual(RulerMath.guideText(15.34, unit: .cm), "15.34")
        XCTAssertEqual(RulerMath.guideText(14, unit: .cm), "14")
        XCTAssertEqual(RulerMath.guideText(1.25, unit: .inch), "1.25")
        XCTAssertEqual(RulerMath.guideText(142.8, unit: .mm), "142.8")
        XCTAssertEqual(RulerMath.guideText(10.5, unit: .pt), "10.5")
    }

    func testGuidesSnapToTheUnit() throws {
        let display = DisplayContext(pixelsPerPoint: 1, pointsPerMillimeter: 3.6)
        func snap(_ value: Double, _ unit: RulerUnit, maximum: Double = 1000) -> Double {
            RulerConversion.value(RulerMath.snapped(RulerConversion.points(value, unit, display), unit: unit,
                                                    context: display, maximum: maximum), unit, display)
        }
        XCTAssertEqual(snap(14.28, .cm), 14.3, accuracy: 1e-9)
        XCTAssertEqual(snap(15.34, .cm), 15.3, accuracy: 1e-9)
        XCTAssertEqual(snap(142.8, .mm), 143, accuracy: 1e-9)
        XCTAssertEqual(snap(-1, .cm), 0)
        // Never past the end, even when the nearest step is.
        XCTAssertEqual(snap(2.79, .cm, maximum: 100), 2.7, accuracy: 1e-9)

        XCTAssertFalse(RulerSettings().guidesSnap)
        let snapping = RulerReducer.apply(.toggleGuidesSnap, to: RulerSettings())
        XCTAssertTrue(snapping.guidesSnap)
        XCTAssertEqual(try JSONDecoder().decode(RulerSettings.self, from: JSONEncoder().encode(snapping)), snapping)
        XCTAssertFalse(try JSONDecoder().decode(RulerSettings.self, from: Data("{}".utf8)).guidesSnap)
    }

    func testMeasurementAddNormalizeAndRejectInvalid() {
        var settings = RulerReducer.apply(.addMeasurement(side: .top, startPoints: 78, endPoints: 51), to: RulerSettings())
        XCTAssertEqual(settings.measurements.count, 1)
        XCTAssertEqual(settings.measurements[0].startPoints, 51)
        XCTAssertEqual(settings.measurements[0].endPoints, 78)
        XCTAssertEqual(settings.measurements[0].colorIndex, RulerSettings.defaultColor)
        let delta = RulerConversion.value(settings.measurements[0].endPoints - settings.measurements[0].startPoints, .px, display)
        XCTAssertEqual("\(RulerMath.format(delta, step: RulerMath.precisionStep(for: .px))) \(RulerUnit.px.symbol)", "54 px")
        for (start, end) in [(51.0, 78.0), (2, 2), (-2, -1), (.nan, 3), (3, .infinity)] {
            XCTAssertEqual(RulerReducer.apply(.addMeasurement(side: .top, startPoints: start, endPoints: end), to: settings), settings)
        }
        settings = RulerReducer.apply(.addMeasurement(side: .left, startPoints: -5, endPoints: 3), to: settings)
        XCTAssertEqual(settings.measurements[1].startPoints, 0)
        XCTAssertEqual(settings.measurements[1].endPoints, 3)
        XCTAssertEqual(settings.measurements[1].colorIndex, RulerSettings.defaultColor)
    }

    func testMeasurementRemoveClearResetAndCodable() throws {
        var settings = RulerReducer.apply(.addMeasurement(side: .right, startPoints: 51, endPoints: 78), to: RulerSettings())
        let id = settings.measurements[0].id
        let data = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(RulerSettings.self, from: data), settings)
        XCTAssertTrue(RulerReducer.apply(.removeMeasurement(id: id), to: settings).measurements.isEmpty)
        XCTAssertTrue(RulerReducer.apply(.clearMeasurements, to: settings).measurements.isEmpty)
        XCTAssertTrue(RulerReducer.apply(.reset, to: settings).measurements.isEmpty)
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        legacy.removeValue(forKey: "measurements")
        settings = try JSONDecoder().decode(RulerSettings.self, from: JSONSerialization.data(withJSONObject: legacy))
        XCTAssertTrue(settings.measurements.isEmpty)
        legacy["measurements"] = "invalid"
        XCTAssertTrue(try JSONDecoder().decode(RulerSettings.self, from: JSONSerialization.data(withJSONObject: legacy)).measurements.isEmpty)
    }

    func testClearActionsPreserveRemainingAnnotationsAndSettings() {
        var settings = RulerSettings(mode: .floating, sides: [.left], unit: .mm,
                                     theme: .invisible, alwaysVisible: false, appearInCapture: true)
        for side in RulerSide.allCases {
            settings = RulerReducer.apply(.addGuide(id: UUID(), axis: side == .top || side == .bottom ? .horizontal : .vertical, points: 30), to: settings)
            settings = RulerReducer.apply(.addMeasurement(side: side, startPoints: 10, endPoints: 20), to: settings)
        }

        let cases: [(command: RulerCommand, guideAxes: [GuideAxis], measurementSides: [RulerSide])] = [
            (.clearLines(sides: [.top, .bottom]), [.vertical], [.left, .right]),
            (.clearLines(sides: [.left, .right]), [.horizontal], [.top, .bottom]),
            (.clearMeasurements, [.horizontal, .vertical], []),
            (.clearAllAnnotations, [], [])
        ]

        for (command, guideAxes, measurementSides) in cases {
            var expected = settings
            expected.guides = settings.guides.filter { guideAxes.contains($0.axis) }
            expected.measurements = settings.measurements.filter { measurementSides.contains($0.side) }

            let result = RulerReducer.apply(command, to: settings)
            XCTAssertEqual(result, expected, "\(command)")
            XCTAssertEqual(RulerReducer.apply(command, to: result), expected, "Repeated \(command)")
        }
    }

    func testCaptureVisibility() throws {
        let defaults = RulerSettings()
        XCTAssertFalse(defaults.appearInCapture)
        let shown = RulerReducer.apply(.toggleAppearInCapture, to: defaults)
        XCTAssertTrue(shown.appearInCapture)
        XCTAssertFalse(RulerReducer.apply(.toggleAppearInCapture, to: shown).appearInCapture)
        let data = try JSONEncoder().encode(shown)
        XCTAssertTrue(try JSONDecoder().decode(RulerSettings.self, from: data).appearInCapture)
        XCTAssertFalse(RulerReducer.apply(.reset, to: shown).appearInCapture)
        XCTAssertFalse(try JSONDecoder().decode(RulerSettings.self, from: Data("{\"appearInCapture\":\"invalid\"}".utf8)).appearInCapture)
    }

    func testGuideAddMoveRemove() {
        let id = UUID()
        var settings = RulerReducer.apply(.addGuide(id: id, axis: .horizontal, points: 300), to: RulerSettings())
        XCTAssertEqual(settings.guides.first?.points, 300)
        settings = RulerReducer.apply(.addGuide(id: UUID(), axis: .vertical, points: .nan), to: settings)
        XCTAssertEqual(settings.guides.count, 1)
        settings = RulerReducer.apply(.moveGuide(id: id, points: 400), to: settings)
        XCTAssertEqual(settings.guides.first?.points, 400)
        settings = RulerReducer.apply(.moveGuide(id: id, points: -5), to: settings)
        XCTAssertEqual(settings.guides.first?.points, 0)
        settings = RulerReducer.apply(.removeGuide(id: id), to: settings)
        XCTAssertTrue(settings.guides.isEmpty)
    }

    func testGuidesSurviveCodable() throws {
        var settings = RulerReducer.apply(.addGuide(id: UUID(), axis: .vertical, points: 120.5), to: RulerSettings())
        settings = RulerReducer.apply(.activateDisplay("A"), to: settings)
        settings = RulerReducer.apply(.addGuide(id: UUID(), axis: .horizontal, points: 7), to: settings, display: "B")
        settings = RulerReducer.apply(.toggleGuidesLocked, to: settings)
        let data = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(RulerSettings.self, from: data), settings)
    }

    func testColorsAreChosenNotRotated() throws {
        let first = UUID(), second = UUID()
        var settings = RulerReducer.apply(.addGuide(id: first, axis: .vertical, points: 1), to: RulerSettings())
        settings = RulerReducer.apply(.addGuide(id: second, axis: .vertical, points: 2), to: settings)
        XCTAssertEqual(settings.guides.map(\.colorIndex), [RulerSettings.defaultColor, RulerSettings.defaultColor])
        settings = RulerReducer.apply(.setCurrentColor(3), to: settings)
        settings = RulerReducer.apply(.addGuide(id: UUID(), axis: .vertical, points: 3), to: settings, display: "B")
        XCTAssertEqual(settings.otherDisplays["B"]?.guides.first?.colorIndex, 3)
        settings = RulerReducer.apply(.setGuideColor(id: first, color: 0), to: settings)
        XCTAssertEqual(settings.guides.map(\.colorIndex), [0, RulerSettings.defaultColor])
        settings = RulerReducer.apply(.addMeasurement(side: .top, startPoints: 1, endPoints: 5), to: settings)
        settings = RulerReducer.apply(.setMeasurementColor(id: settings.measurements[0].id, color: 1), to: settings)
        XCTAssertEqual(settings.measurements[0].colorIndex, 1)
        XCTAssertEqual(RulerReducer.apply(.setCurrentColor(99), to: settings), settings)
        XCTAssertEqual(RulerReducer.apply(.setGuideColor(id: first, color: -1), to: settings), settings)
        XCTAssertEqual(try JSONDecoder().decode(RulerSettings.self, from: JSONEncoder().encode(settings)), settings)
    }

    func testClearLinesByAxisIncludesGuides() {
        var settings = RulerReducer.apply(.addGuide(id: UUID(), axis: .vertical, points: 1), to: RulerSettings())
        settings = RulerReducer.apply(.addGuide(id: UUID(), axis: .horizontal, points: 2), to: settings)
        let cleared = RulerReducer.apply(.clearLines(sides: [.top, .bottom]), to: settings)
        XCTAssertEqual(cleared.guides.map(\.axis), [.vertical])
        XCTAssertTrue(RulerReducer.apply(.clearAllAnnotations, to: settings).guides.isEmpty)
    }

    func testEachDisplayKeepsItsOwnAnnotations() {
        // What was placed before any display was known moves to the first one shown.
        var settings = RulerReducer.apply(.addGuide(id: UUID(), axis: .horizontal, points: 10), to: RulerSettings())
        settings = RulerReducer.apply(.activateDisplay("A"), to: settings)
        XCTAssertEqual(settings.guides.count, 1)
        settings = RulerReducer.apply(.addGuide(id: UUID(), axis: .vertical, points: 50), to: settings, display: "B")
        XCTAssertEqual(settings.guides.map(\.points), [10])
        settings = RulerReducer.apply(.activateDisplay("B"), to: settings)
        XCTAssertEqual(settings.guides.map(\.points), [50])
        XCTAssertNil(settings.otherDisplays["B"])
        settings = RulerReducer.apply(.activateDisplay("A"), to: settings)
        XCTAssertEqual(settings.guides.count, 1)
        XCTAssertEqual(settings.otherDisplays["B"]?.guides.map(\.points), [50])
    }
}

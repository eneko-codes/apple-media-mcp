import Foundation

public final class Arguments {
    private let values: [String: Value]
    private let context: String?

    public private(set) var notices: [String] = []

    public init(_ values: [String: Value]?, context: String? = nil) {
        self.values = values ?? [:]
        self.context = context
    }

    private func label(_ name: String) -> String {
        context.map { "\($0).\(name)" } ?? name
    }

    public func requireOnly(_ allowed: [String]) throws {
        let unknown = values.keys.filter { !allowed.contains($0) }.sorted()
        guard !unknown.isEmpty else { return }
        throw ToolError.unknownArguments(unknown, allowed: allowed, in: context)
    }

    private func given(_ name: String) -> Value? {
        guard let raw = values[name], !raw.isNull else { return nil }
        return raw
    }

    public func has(_ name: String) -> Bool { given(name) != nil }

    public func requiredString(_ name: String) throws -> String {
        guard let raw = given(name) else { throw ToolError.missingArgument(label(name)) }
        guard let text = raw.stringValue else {
            throw ToolError.badArgument(name: label(name), reason: "text was expected")
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ToolError.badArgument(name: label(name), reason: "it is empty")
        }
        return trimmed
    }

    public func optionalString(_ name: String) throws -> String? {
        guard given(name) != nil else { return nil }
        return try requiredString(name)
    }

    public func requiredChoice(_ name: String, from choices: [String]) throws -> String {
        let text = try requiredString(name)
        guard choices.contains(text) else {
            let shown = choices.prefix(ToolError.listedCandidates).joined(separator: ", ")
            let more = choices.count > ToolError.listedCandidates ? " and \(choices.count - ToolError.listedCandidates) more" : ""
            throw ToolError.badArgument(name: label(name), reason: "one of \(shown)\(more) was expected; the schema lists them all")
        }
        return text
    }

    public func optionalChoice(_ name: String, from choices: [String]) throws -> String? {
        guard given(name) != nil else { return nil }
        return try requiredChoice(name, from: choices)
    }

    public func bool(_ name: String, default fallback: Bool = false) throws -> Bool {
        guard let raw = given(name) else { return fallback }
        guard let flag = raw.boolValue else {
            throw ToolError.badArgument(name: label(name), reason: "true or false was expected")
        }
        return flag
    }

    public func optionalBool(_ name: String) throws -> Bool? {
        guard given(name) != nil else { return nil }
        return try bool(name)
    }

    private func wholeNumber(_ name: String) throws -> Int? {
        guard let raw = given(name) else { return nil }
        guard let number = raw.intValue else {
            throw ToolError.badArgument(name: label(name), reason: "a whole number was expected")
        }
        return number
    }

    public func int(_ name: String, default fallback: Int, in range: ClosedRange<Int>) throws -> Int {
        guard let number = try wholeNumber(name) else { return fallback }
        return ToolStandard.clamp(number, to: range, argument: name, notices: &notices)
    }

    public func optionalIdentifier(_ name: String, in range: ClosedRange<Int>) throws -> Int? {
        guard let number = try wholeNumber(name) else { return nil }
        try Self.check(number, named: label(name), in: range)
        return number
    }

    public func requiredIdentifier(_ name: String, in range: ClosedRange<Int>) throws -> Int {
        guard let number = try optionalIdentifier(name, in: range) else {
            throw ToolError.missingArgument(label(name))
        }
        return number
    }

    static func check(_ number: Int, named name: String, in range: ClosedRange<Int>) throws {
        guard range.contains(number) else {
            throw ToolError.badArgument(
                name: name,
                reason: "a whole number from \(range.lowerBound) to \(range.upperBound) was expected")
        }
    }

    public func page(defaultLimit: Int, limits: ClosedRange<Int>) throws -> (limit: Int, offset: Int) {
        (
            try int("limit", default: defaultLimit, in: limits),
            try int("offset", default: 0, in: ToolCatalog.offsetRange)
        )
    }

    public struct Window: Sendable, Equatable {
        public let characterOffset: Int
        public let maxCharacters: Int
    }

    public func window() throws -> Window {
        Window(
            characterOffset: try int("character_offset", default: 0, in: ToolCatalog.characterOffsetRange),
            maxCharacters: try int("max_characters", default: ToolCatalog.defaultWindow, in: ToolCatalog.windowRange))
    }

    public func item() throws -> (position: Int, window: Window)? {
        guard let position = try optionalIdentifier("item", in: 1...ToolCatalog.offsetRange.upperBound) else {
            for name in ["character_offset", "max_characters"] where has(name) {
                throw ToolError.badArgument(name: name, reason: "it reads one item in full, so it needs item")
            }
            return nil
        }
        for name in ["limit", "offset"] where has(name) {
            throw ToolError.badArgument(name: name, reason: "it pages a listing and does not apply together with item")
        }
        return (position, try window())
    }

    public func optionalDouble(_ name: String) throws -> Double? {
        guard let raw = given(name) else { return nil }
        guard let value = raw.doubleValue, value.isFinite else {
            throw ToolError.badArgument(name: label(name), reason: "a number was expected")
        }
        return value
    }

    public func requiredDouble(_ name: String) throws -> Double {
        guard let value = try optionalDouble(name) else { throw ToolError.missingArgument(label(name)) }
        return value
    }

    public func double(_ name: String, default fallback: Double, in range: ClosedRange<Double>) throws
        -> Double
    {
        guard let asked = try optionalDouble(name) else { return fallback }
        let used = Swift.min(Swift.max(asked, range.lowerBound), range.upperBound)
        if used != asked {
            notices.append(Notice.adjusted(argument: name, asked: asked, range: range, used: used))
        }
        return used
    }

    public func optionalClamped(_ name: String, in range: ClosedRange<Double>) throws -> Double? {
        guard let asked = try optionalDouble(name) else { return nil }
        let used = Swift.min(Swift.max(asked, range.lowerBound), range.upperBound)
        if used != asked {
            notices.append(Notice.adjusted(argument: name, asked: asked, range: range, used: used))
        }
        return used
    }

    public func clampedSize(_ name: String, in range: ClosedRange<Double>) throws -> MediaSize? {
        guard let object = try optionalObject(name) else { return nil }
        try object.requireOnly(["width", "height"])
        let width = try object.optionalClamped("width", in: range)
        let height = try object.optionalClamped("height", in: range)
        notices += object.notices.map { "\(label(name)).\($0)" }
        guard let width, let height else { throw ToolError.badArgument(name: label(name), reason: "width and height are both required") }
        return MediaSize(width: width, height: height)
    }

    public func requiredRefusedOutside(_ name: String, in range: ClosedRange<Double>) throws -> Double {
        let value = try requiredDouble(name)
        try Self.check(value, named: label(name), in: range)
        return value
    }

    public func optionalRefusedOutside(_ name: String, in range: ClosedRange<Double>) throws -> Double? {
        guard let value = try optionalDouble(name) else { return nil }
        try Self.check(value, named: label(name), in: range)
        return value
    }

    static func check(_ value: Double, named name: String, in range: ClosedRange<Double>) throws {
        guard range.contains(value) else {
            throw ToolError.badArgument(
                name: name, reason: "a number from \(range.lowerBound) to \(range.upperBound) was expected")
        }
    }

    public func optionalArray(_ name: String, limit: Int) throws -> [Value]? {
        guard let raw = given(name) else { return nil }
        guard case .array(let array) = raw else {
            throw ToolError.badArgument(name: label(name), reason: "a list was expected")
        }
        guard array.count <= limit else {
            throw ToolError.badArgument(
                name: label(name), reason: "it holds \(array.count) entries; at most \(limit) are accepted")
        }
        return array
    }

    public func requiredArray(_ name: String, limit: Int) throws -> [Value] {
        guard let array = try optionalArray(name, limit: limit) else {
            throw ToolError.missingArgument(label(name))
        }
        guard !array.isEmpty else {
            throw ToolError.badArgument(name: label(name), reason: "it is empty")
        }
        return array
    }

    public func objects(_ name: String, limit: Int, required: Bool = false) throws -> [Arguments]? {
        let array = required ? try requiredArray(name, limit: limit) : try optionalArray(name, limit: limit)
        guard let array else { return nil }
        return try array.enumerated().map { index, element in
            guard case .object(let fields) = element else {
                throw ToolError.badArgument(
                    name: "\(label(name))[\(index)]", reason: "an object was expected")
            }
            return Arguments(fields, context: "\(label(name))[\(index)]")
        }
    }

    public func optionalObject(_ name: String) throws -> Arguments? {
        guard let raw = given(name) else { return nil }
        guard case .object(let fields) = raw else {
            throw ToolError.badArgument(name: label(name), reason: "an object was expected")
        }
        return Arguments(fields, context: label(name))
    }

    public func requiredObject(_ name: String) throws -> Arguments {
        guard let object = try optionalObject(name) else { throw ToolError.missingArgument(label(name)) }
        return object
    }

    public func optionalTime(_ name: String) throws -> MediaTime? {
        guard let object = try optionalObject(name) else { return nil }
        try object.requireOnly(["value", "timescale"])
        let value = try object.requiredIdentifier("value", in: 0...Int(Int64.max))
        let timescale = try object.requiredIdentifier("timescale", in: 1...Int(Int32.max))
        return MediaTime(value: Int64(value), timescale: Int32(timescale))
    }

    public func requiredTime(_ name: String) throws -> MediaTime {
        guard let time = try optionalTime(name) else { throw ToolError.missingArgument(label(name)) }
        return time
    }

    public func optionalTimeRange(_ name: String) throws -> MediaTimeRange? {
        guard let object = try optionalObject(name) else { return nil }
        try object.requireOnly(["start", "duration"])
        return MediaTimeRange(
            start: try object.requiredTime("start"), duration: try object.requiredTime("duration"))
    }

    public func requiredTimeRange(_ name: String) throws -> MediaTimeRange {
        guard let range = try optionalTimeRange(name) else { throw ToolError.missingArgument(label(name)) }
        return range
    }

    public func optionalSize(_ name: String, in range: ClosedRange<Double>) throws -> MediaSize? {
        guard let object = try optionalObject(name) else { return nil }
        try object.requireOnly(["width", "height"])
        return MediaSize(
            width: try object.requiredRefusedOutside("width", in: range),
            height: try object.requiredRefusedOutside("height", in: range))
    }

    public func requiredSize(_ name: String, in range: ClosedRange<Double>) throws -> MediaSize {
        guard let size = try optionalSize(name, in: range) else { throw ToolError.missingArgument(label(name)) }
        return size
    }

    public func requiredRectangle(_ name: String) throws -> MediaRectangle {
        let object = try requiredObject(name)
        try object.requireOnly(["x", "y", "width", "height"])
        let limit = ToolCatalog.coordinateRange
        return MediaRectangle(
            x: try object.requiredRefusedOutside("x", in: limit),
            y: try object.requiredRefusedOutside("y", in: limit),
            width: try object.requiredRefusedOutside("width", in: 0...limit.upperBound),
            height: try object.requiredRefusedOutside("height", in: 0...limit.upperBound))
    }

    public func requiredTransform(_ name: String) throws -> AffineTransformValues {
        let object = try requiredObject(name)
        try object.requireOnly(["a", "b", "c", "d", "tx", "ty"])
        let limit = ToolCatalog.coordinateRange
        return AffineTransformValues(
            a: try object.requiredRefusedOutside("a", in: limit),
            b: try object.requiredRefusedOutside("b", in: limit),
            c: try object.requiredRefusedOutside("c", in: limit),
            d: try object.requiredRefusedOutside("d", in: limit),
            tx: try object.requiredRefusedOutside("tx", in: limit),
            ty: try object.requiredRefusedOutside("ty", in: limit))
    }

    public func optionalTransform(_ name: String) throws -> AffineTransformValues? {
        guard has(name) else { return nil }
        return try requiredTransform(name)
    }

    public func metadataInputs(_ name: String) throws -> [MetadataInput]? {
        guard let entries = try objects(name, limit: ToolCatalog.metadataEntryLimit) else { return nil }
        return try entries.map { entry in
            try entry.requireOnly(["identifier", "value", "extendedLanguageTag"])
            let identifier = try entry.requiredString("identifier")
            guard let raw = entry.values["value"], !raw.isNull else {
                throw ToolError.missingArgument(entry.label("value"))
            }
            let value: MetadataInputValue
            switch raw {
            case .string(let text): value = .string(text)
            case .int(let number): value = .integer(number)
            case .double(let number) where number.isFinite: value = .double(number)
            default:
                throw ToolError.badArgument(
                    name: entry.label("value"), reason: "text or a finite number was expected")
            }
            return MetadataInput(
                identifier: identifier, value: value,
                extendedLanguageTag: try entry.optionalString("extendedLanguageTag"))
        }
    }
}

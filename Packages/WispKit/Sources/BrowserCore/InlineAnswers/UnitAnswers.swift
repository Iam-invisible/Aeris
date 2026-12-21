import Foundation

/// "12 oz in g", "5 km to miles", "350 f in c", "2 cups in ml", "1.5 gb in mb", "70 kg in lb".
/// Conversions use Foundation's `Measurement`, so the factors are Apple's.
enum UnitAnswers {
    struct Entry {
        let unit: Dimension
        /// How the answer names it ("g", "°C", "miles").
        let symbol: String
    }

    static func answer(for text: String, locale: Locale) -> InlineAnswer? {
        guard let (left, right) = InlineAnswers.split(text) else { return nil }
        guard let (value, fromWord) = amount(left), let from = unit(fromWord), let to = unit(right.lowercased()),
              type(of: from.unit) == type(of: to.unit), from.unit != to.unit else { return nil }
        let converted = Measurement(value: value, unit: from.unit).converted(to: to.unit).value
        let result = "\(InlineAnswers.format(converted, digits: 2, locale: locale)) \(to.symbol)"
        let detail = "\(InlineAnswers.format(value, digits: 4, locale: locale)) \(from.symbol)"
        return InlineAnswer(kind: .unit, result: result, detail: detail, copyText: InlineAnswers.format(converted, digits: 4, locale: locale))
    }

    /// "12 oz", "12oz", "1.5 gb" → (12, "oz").
    static func amount(_ text: String) -> (Double, String)? {
        let lower = text.lowercased().trimmingCharacters(in: .whitespaces)
        guard let split = lower.firstIndex(where: { !($0.isNumber || $0 == "." || $0 == "," || $0 == "-") }) else { return nil }
        guard let value = InlineAnswers.number(String(lower[..<split])) else { return nil }
        let word = lower[split...].trimmingCharacters(in: .whitespaces)
        return word.isEmpty ? nil : (value, word)
    }

    static func unit(_ raw: String) -> Entry? {
        let word = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "?.")))
        if let entry = table[word] { return entry }
        if word.hasSuffix("s"), let entry = table[String(word.dropLast())] { return entry } // "inches" is in the table
        return nil
    }

    private static func e(_ unit: Dimension, _ symbol: String) -> Entry { Entry(unit: unit, symbol: symbol) }

    static let table: [String: Entry] = {
        var t: [String: Entry] = [:]
        func add(_ names: [String], _ entry: Entry) { for name in names { t[name] = entry } }
        // Mass
        add(["g", "gram", "grams", "gr"], e(UnitMass.grams, "g"))
        add(["kg", "kilo", "kilos", "kilogram", "kilograms"], e(UnitMass.kilograms, "kg"))
        add(["mg", "milligram", "milligrams"], e(UnitMass.milligrams, "mg"))
        add(["oz", "ounce", "ounces"], e(UnitMass.ounces, "oz"))
        add(["lb", "lbs", "pound", "pounds"], e(UnitMass.pounds, "lb"))
        add(["st", "stone", "stones"], e(UnitMass.stones, "st"))
        add(["t", "tonne", "tonnes", "metric ton"], e(UnitMass.metricTons, "t"))
        // Length
        add(["mm", "millimeter", "millimeters", "millimetre", "millimetres"], e(UnitLength.millimeters, "mm"))
        add(["cm", "centimeter", "centimeters", "centimetre", "centimetres"], e(UnitLength.centimeters, "cm"))
        add(["m", "meter", "meters", "metre", "metres"], e(UnitLength.meters, "m"))
        add(["km", "kilometer", "kilometers", "kilometre", "kilometres"], e(UnitLength.kilometers, "km"))
        add(["in", "inch", "inches", "\""], e(UnitLength.inches, "in"))
        add(["ft", "foot", "feet", "'"], e(UnitLength.feet, "ft"))
        add(["yd", "yard", "yards"], e(UnitLength.yards, "yd"))
        add(["mi", "mile", "miles"], e(UnitLength.miles, "miles"))
        add(["nmi", "nautical mile", "nautical miles"], e(UnitLength.nauticalMiles, "nmi"))
        // Volume
        add(["ml", "milliliter", "milliliters", "millilitre", "millilitres"], e(UnitVolume.milliliters, "ml"))
        add(["l", "liter", "liters", "litre", "litres"], e(UnitVolume.liters, "L"))
        add(["cup", "cups"], e(UnitVolume.cups, "cups"))
        add(["tbsp", "tablespoon", "tablespoons"], e(UnitVolume.tablespoons, "tbsp"))
        add(["tsp", "teaspoon", "teaspoons"], e(UnitVolume.teaspoons, "tsp"))
        add(["fl oz", "floz", "fluid ounce", "fluid ounces"], e(UnitVolume.fluidOunces, "fl oz"))
        add(["pt", "pint", "pints"], e(UnitVolume.pints, "pints"))
        add(["qt", "quart", "quarts"], e(UnitVolume.quarts, "quarts"))
        add(["gal", "gallon", "gallons"], e(UnitVolume.gallons, "gal"))
        // Temperature
        add(["c", "°c", "celsius", "centigrade", "degrees c"], e(UnitTemperature.celsius, "°C"))
        add(["f", "°f", "fahrenheit", "degrees f"], e(UnitTemperature.fahrenheit, "°F"))
        add(["k", "kelvin"], e(UnitTemperature.kelvin, "K"))
        // Speed
        add(["mph", "miles per hour"], e(UnitSpeed.milesPerHour, "mph"))
        add(["kmh", "km/h", "kph", "kilometers per hour", "kilometres per hour"], e(UnitSpeed.kilometersPerHour, "km/h"))
        add(["m/s", "meters per second", "metres per second"], e(UnitSpeed.metersPerSecond, "m/s"))
        add(["knot", "knots", "kn"], e(UnitSpeed.knots, "knots"))
        // Area
        add(["sq ft", "square feet", "ft2", "sqft"], e(UnitArea.squareFeet, "sq ft"))
        add(["sq m", "square meters", "square metres", "m2"], e(UnitArea.squareMeters, "m²"))
        add(["acre", "acres"], e(UnitArea.acres, "acres"))
        add(["hectare", "hectares", "ha"], e(UnitArea.hectares, "ha"))
        add(["sq km", "km2", "square kilometers", "square kilometres"], e(UnitArea.squareKilometers, "km²"))
        add(["sq mi", "square miles"], e(UnitArea.squareMiles, "sq mi"))
        // Data
        add(["b", "byte", "bytes"], e(UnitInformationStorage.bytes, "bytes"))
        add(["kb", "kilobyte", "kilobytes"], e(UnitInformationStorage.kilobytes, "KB"))
        add(["mb", "megabyte", "megabytes"], e(UnitInformationStorage.megabytes, "MB"))
        add(["gb", "gigabyte", "gigabytes"], e(UnitInformationStorage.gigabytes, "GB"))
        add(["tb", "terabyte", "terabytes"], e(UnitInformationStorage.terabytes, "TB"))
        add(["mib", "mebibyte", "mebibytes"], e(UnitInformationStorage.mebibytes, "MiB"))
        add(["gib", "gibibyte", "gibibytes"], e(UnitInformationStorage.gibibytes, "GiB"))
        // Time
        add(["sec", "secs", "second", "seconds"], e(UnitDuration.seconds, "seconds"))
        add(["min", "mins", "minute", "minutes"], e(UnitDuration.minutes, "minutes"))
        add(["hr", "hrs", "hour", "hours", "h"], e(UnitDuration.hours, "hours"))
        // Energy
        add(["kcal", "calorie", "calories", "cal"], e(UnitEnergy.kilocalories, "kcal"))
        add(["kj", "kilojoule", "kilojoules"], e(UnitEnergy.kilojoules, "kJ"))
        add(["j", "joule", "joules"], e(UnitEnergy.joules, "J"))
        return t
    }()
}

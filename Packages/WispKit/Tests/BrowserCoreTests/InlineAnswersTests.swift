import Foundation
import Testing
@testable import BrowserCore

@Suite("Inline answers in the command bar")
struct InlineAnswersTests {
    let locale = Locale(identifier: "en_US")
    let newYork = TimeZone(identifier: "America/New_York")!
    /// 2026-06-15 16:00 UTC (12:00 in New York, 01:00 next day in Tokyo).
    let now = Date(timeIntervalSince1970: 1_781_539_200)

    func answer(_ text: String, rates: CurrencyRates? = nil) -> InlineAnswer? {
        InlineAnswers.answer(for: text, now: now, timeZone: newYork, locale: locale, rates: rates)
    }

    // MARK: Time zones

    @Test func timeInACity() throws {
        let tokyo = try #require(answer("time in tokyo"))
        #expect(tokyo.kind == .time)
        #expect(tokyo.result.hasPrefix("1:00"))
        #expect(tokyo.result.hasSuffix("in Tokyo"))
        #expect(tokyo.detail.lowercased().contains("next day"))
        #expect(answer("time in london")?.result.hasPrefix("5:00") == true)
    }

    @Test func convertsATimeBetweenZones() throws {
        let converted = try #require(answer("3pm PST in London"))
        // 3 pm Pacific (daylight time in June) is 11 pm in London.
        #expect(converted.result.hasPrefix("11:00"))
        #expect(converted.result.hasSuffix("in London"))
        #expect(answer("9:30 am est to tokyo")?.result.hasPrefix("10:30") == true)
    }

    // MARK: Units

    @Test func convertsUnits() throws {
        #expect(answer("5 km in miles")?.result == "3.11 miles")
        #expect(answer("12 oz to grams")?.result == "340.19 g")
        #expect(answer("100 f to c")?.result == "37.78 °C")
        #expect(answer("2 gb in mb")?.result == "2,000 MB")
        let feet = try #require(answer("6 ft in cm"))
        #expect(feet.kind == .unit)
        #expect(feet.copyText == "182.88")
    }

    @Test func ignoresThingsThatAreNotQuestions() {
        #expect(answer("how to cook rice") == nil)
        #expect(answer("5 km in apples") == nil)
        #expect(answer("5 kg in km") == nil) // mass to length
        #expect(answer("https://example.com/5 km in miles") == nil)
        #expect(answer("/cite") == nil)
        #expect(answer("time") == nil)
    }

    // MARK: Currency

    let rates = CurrencyRates(perEuro: ["USD": 1.10, "GBP": 0.85, "JPY": 160.0], date: Date(timeIntervalSince1970: 1_781_481_600),
                              fetched: Date(timeIntervalSince1970: 1_781_500_000))

    @Test func convertsCurrencyWithCachedRates() throws {
        let dollars = try #require(answer("100 usd in eur", rates: rates))
        #expect(dollars.kind == .currency)
        #expect(dollars.copyText == "90.91")
        #expect(answer("€50 to $", rates: rates)?.copyText == "55")
        #expect(answer("20 pounds to yen", rates: rates)?.copyText == "3,764.71")
        #expect(InlineAnswers.wantsCurrencyRates("40 eur in usd"))
        #expect(!InlineAnswers.wantsCurrencyRates("40 km in miles"))
    }

    @Test func currencyWithoutRatesSaysSo() throws {
        let pending = try #require(answer("100 usd in eur"))
        #expect(pending.detail == "Rates load the first time you're online")
        #expect(pending.copyText.isEmpty)
    }

    @Test func ratesGoStaleAfterADay() {
        #expect(!rates.isStale(now: rates.fetched.addingTimeInterval(3600)))
        #expect(rates.isStale(now: rates.fetched.addingTimeInterval(25 * 3600)))
    }

    @Test func parsesTheECBFile() throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <gesmes:Envelope xmlns:gesmes="http://www.gesmes.org/xml/2002-08-01" xmlns="http://www.ecb.int/vocabulary/2002-08-01/eurofxref">
          <gesmes:subject>Reference rates</gesmes:subject>
          <Cube>
            <Cube time="2026-06-15">
              <Cube currency="USD" rate="1.0950"/>
              <Cube currency="JPY" rate="161.20"/>
              <Cube currency="GBP" rate="0.8420"/>
              <Cube currency="CHF" rate="0.9610"/>
              <Cube currency="CAD" rate="1.4900"/>
            </Cube>
          </Cube>
        </gesmes:Envelope>
        """
        let parsed = try #require(CurrencyRates.parseECB(Data(xml.utf8), fetched: now))
        #expect(parsed.perEuro["USD"] == 1.095)
        #expect(parsed.perEuro["EUR"] == 1)
        #expect(parsed.convert(1.095, from: "USD", to: "EUR") == 1)
        #expect(CurrencyRates.parseECB(Data("not xml".utf8), fetched: now) == nil)
    }
}

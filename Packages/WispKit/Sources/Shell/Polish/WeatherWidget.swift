import BrowserCore
import DesignSystem
import SwiftUI
import WebEngine

/// City-only weather, requested on demand through the Space's proxy. Never asks for device location.
struct WeatherWidget: View {
    let model: BrowserWindowModel
    let city: String
    @State private var reading: Reading?
    @State private var failed = false
    @State private var retry = 0

    private struct Cities: Decodable {
        let results: [City]?
        struct City: Decodable {
            let name: String
            let country_code: String?
            let latitude, longitude: Double
        }
    }
    private struct Forecast: Decodable {
        let current: Conditions
        struct Conditions: Decodable {
            let temperature_2m: Double
            let wind_speed_10m: Double
        }
    }
    private struct Reading {
        let place: String
        let conditions: Forecast.Conditions
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if city.isEmpty {
                Button("Choose city in Appearance") { model.showAppPage(.settings, pane: .appearance) }
            } else if let reading {
                Text(reading.place).font(.headline)
                Text("\(reading.conditions.temperature_2m.formatted(.number.precision(.fractionLength(0))))°C").wispTitleFont(40)
                Label("\(reading.conditions.wind_speed_10m.formatted(.number.precision(.fractionLength(0)))) km/h", systemImage: "wind")
            } else if failed {
                Text("Couldn’t get weather for \(city).")
                Button("Try again") { retry += 1 }
            } else { ProgressView().controlSize(.small) }
            Button("Weather by Open-Meteo") { model.openStartLink(URL(string: "https://open-meteo.com/")!) }
                .buttonStyle(.plain).font(.caption).foregroundStyle(.secondary)
        }
        .task(id: "\(city)-\(retry)-\(model.canUseBoards)") {
            reading = nil
            failed = false
            guard !city.isEmpty, model.canUseBoards else { return }
            let session = model.profile.proxiedSession ?? URLSession.shared
            do {
                let search = URL(string: "https://geocoding-api.open-meteo.com/v1/search")!
                    .appending(queryItems: [URLQueryItem(name: "name", value: city), URLQueryItem(name: "count", value: "1")])
                let (data, _) = try await session.data(from: search)
                guard let place = try JSONDecoder().decode(Cities.self, from: data).results?.first else {
                    throw URLError(.badServerResponse)
                }
                let forecast = URL(string: "https://api.open-meteo.com/v1/forecast")!.appending(queryItems: [
                    URLQueryItem(name: "latitude", value: String(place.latitude)),
                    URLQueryItem(name: "longitude", value: String(place.longitude)),
                    URLQueryItem(name: "current", value: "temperature_2m,wind_speed_10m")
                ])
                repeat {
                    let (data, _) = try await session.data(from: forecast)
                    try Task.checkCancellation()
                    let conditions = try JSONDecoder().decode(Forecast.self, from: data).current
                    reading = Reading(place: [place.name, place.country_code].compactMap { $0 }.joined(separator: ", "),
                                      conditions: conditions)
                    try await Task.sleep(for: .seconds(1800))
                } while !Task.isCancelled
            } catch { if !Task.isCancelled { reading = nil; failed = true } }
        }
    }
}

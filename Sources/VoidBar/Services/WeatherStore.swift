import Foundation
import Combine

struct HourlyWeather: Identifiable {
    let id = UUID()
    let time: Date
    let temperature: Double
    let condition: Int
}

struct WeatherData {
    let temperature: Double
    let condition: Int
    let locationName: String?
    let hourly: [HourlyWeather]
}

/// Whole degrees. Adding zero turns the "-0" of a light frost into "0".
func degrees(_ temperature: Double) -> String {
    String(format: "%.0f°", temperature.rounded(.toNearestOrEven) + 0)
}

@MainActor
final class WeatherStore: ObservableObject {
    @Published var weather: WeatherData?
    /// Shown only while there is no forecast at all: an older one beats none.
    @Published var error: String?

    private var timer: Timer?
    private var isLoading = false
    private var updatedAt: Date?
    /// The place rarely changes, and the service that names it limits how
    /// often it can be asked.
    private var place: (value: Place, at: Date)?
    #if DEBUG
    /// Set by `showDemo`: no location or forecast request is made.
    fileprivate(set) var showsDemo = false
    #endif

    private static let interval: TimeInterval = 30 * 60
    private static let placeLifetime: TimeInterval = 6 * 3600

    /// Called on every visit to the tab; asks the network only when the
    /// forecast is missing or old.
    func start() {
        #if DEBUG
        if showsDemo { return }
        #endif
        if timer == nil {
            let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
                Task { @MainActor in await self?.fetchWeather() }
            }
            timer.tolerance = 60
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        if let updatedAt, Date().timeIntervalSince(updatedAt) < Self.interval { return }
        Task { await fetchWeather() }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    struct Place: Decodable {
        let latitude: Double
        let longitude: Double
        let city: String?
    }

    private func fetchWeather() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let place = try await currentPlace()
            let fahrenheit = UnitTemperature(forLocale: .current) == .fahrenheit
            guard let url = Self.forecastURL(for: place, fahrenheit: fahrenheit) else { throw URLError(.badURL) }
            weather = try Self.forecast(from: await Self.load(url), city: place.city, now: Date())
            updatedAt = Date()
            error = nil
        } catch {
            self.error = weather == nil ? error.localizedDescription : nil
        }
    }

    private func currentPlace() async throws -> Place {
        if let place, Date().timeIntervalSince(place.at) < Self.placeLifetime { return place.value }
        guard let url = URL(string: "https://ipapi.co/json/") else { throw URLError(.badURL) }
        do {
            let found = try JSONDecoder().decode(Place.self, from: await Self.load(url))
            place = (found, Date())
            return found
        } catch {
            // The last known place is still the best guess.
            if let place { return place.value }
            throw error is DecodingError ? URLError(.cannotParseResponse) : error
        }
    }

    private static func load(_ url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    nonisolated static func forecastURL(for place: Place, fahrenheit: Bool) -> URL? {
        var parts = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        parts?.queryItems = [
            URLQueryItem(name: "latitude", value: String(place.latitude)),
            URLQueryItem(name: "longitude", value: String(place.longitude)),
            URLQueryItem(name: "current_weather", value: "true"),
            URLQueryItem(name: "hourly", value: "temperature_2m,weathercode"),
            URLQueryItem(name: "forecast_days", value: "2"),
            URLQueryItem(name: "timezone", value: "auto"),
            // Plain instants, so neither the Mac's time zone nor its calendar
            // can shift the hours.
            URLQueryItem(name: "timeformat", value: "unixtime"),
        ] + (fahrenheit ? [URLQueryItem(name: "temperature_unit", value: "fahrenheit")] : [])
        return parts?.url
    }

    nonisolated static func forecast(from data: Data, city: String?, now: Date) throws -> WeatherData {
        struct Response: Decodable {
            struct Current: Decodable {
                let temperature: Double
                let weathercode: Int
            }
            struct Hourly: Decodable {
                let time: [Double]
                let temperature_2m: [Double?]
                let weathercode: [Int?]
            }
            let current_weather: Current
            let hourly: Hourly?
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        var hours: [HourlyWeather] = []
        if let hourly = response.hourly {
            for (time, (temperature, code)) in zip(hourly.time, zip(hourly.temperature_2m, hourly.weathercode)) {
                let date = Date(timeIntervalSince1970: time)
                guard date > now.addingTimeInterval(-3600), let temperature, let code else { continue }
                hours.append(HourlyWeather(time: date, temperature: temperature, condition: code))
                if hours.count == 24 { break }
            }
        }
        return WeatherData(
            temperature: response.current_weather.temperature,
            condition: response.current_weather.weathercode,
            locationName: city,
            hourly: hours
        )
    }
}

#if DEBUG
extension WeatherStore {
    /// Capture-only: an invented forecast. See `DemoCapture`.
    func showDemo(_ demo: WeatherData) {
        showsDemo = true
        weather = demo
        error = nil
    }
}
#endif

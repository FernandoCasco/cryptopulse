import SwiftUI

/// Activo del catálogo que la app monitorea.
struct Asset: Identifiable, Hashable {
    let symbol: String
    let name: String
    let colorHex: UInt32
    /// Precio de partida solo para el modo de datos simulados.
    let seedPrice: Double

    var id: String { symbol }
    var pair: String { symbol + "USDT" }
    var streamName: String { pair.lowercased() + "@ticker" }
    var color: Color { Color(hex: colorHex) }

    static let catalog: [Asset] = [
        Asset(symbol: "BTC", name: "Bitcoin", colorHex: 0xF7931A, seedPrice: 100_000),
        Asset(symbol: "ETH", name: "Ethereum", colorHex: 0x627EEA, seedPrice: 3_500),
        Asset(symbol: "SOL", name: "Solana", colorHex: 0x9945FF, seedPrice: 180),
        Asset(symbol: "BNB", name: "BNB", colorHex: 0xF3BA2F, seedPrice: 650),
        Asset(symbol: "XRP", name: "XRP", colorHex: 0x23A6E0, seedPrice: 2.5),
        Asset(symbol: "ADA", name: "Cardano", colorHex: 0x3468D1, seedPrice: 0.8),
        Asset(symbol: "DOGE", name: "Dogecoin", colorHex: 0xC2A633, seedPrice: 0.2),
        Asset(symbol: "AVAX", name: "Avalanche", colorHex: 0xE84142, seedPrice: 35),
        Asset(symbol: "DOT", name: "Polkadot", colorHex: 0xE6007A, seedPrice: 7),
        Asset(symbol: "LINK", name: "Chainlink", colorHex: 0x2A5ADA, seedPrice: 20)
    ]

    static func find(_ symbol: String?) -> Asset? {
        guard let symbol = symbol else { return nil }
        return catalog.first { $0.symbol == symbol }
    }
}

/// Último dato recibido de un activo.
struct Ticker: Equatable {
    let symbol: String
    var price: Double
    var changePercent: Double
    var high: Double
    var low: Double
    var quoteVolume: Double
    var updatedAt: Date
    var source: String
}

/// Vela para el gráfico de detalle.
struct Candle: Identifiable, Equatable {
    let date: Date
    var open: Double
    var high: Double
    var low: Double
    var close: Double

    var id: Date { date }
    var isBullish: Bool { close >= open }
}

enum ChartRange: String, CaseIterable, Identifiable {
    case hour = "1H"
    case day = "1D"
    case week = "1S"
    case month = "1M"

    var id: String { rawValue }

    /// Intervalo y cantidad de velas que se piden a Binance.
    var interval: String {
        switch self {
        case .hour: return "1m"
        case .day: return "15m"
        case .week: return "2h"
        case .month: return "12h"
        }
    }

    var limit: Int {
        switch self {
        case .hour: return 60
        case .day: return 96
        case .week: return 84
        case .month: return 60
        }
    }

    var seconds: TimeInterval {
        switch self {
        case .hour: return 3_600
        case .day: return 86_400
        case .week: return 604_800
        case .month: return 2_592_000
        }
    }
}

enum ChartStyle: String, CaseIterable, Identifiable {
    case line = "Línea"
    case candles = "Velas"
    var id: String { rawValue }
}

enum ConnectionState: Equatable {
    case idle
    case connecting(String)
    case live(String)
    case simulated
    case failed(String)

    var label: String {
        switch self {
        case .idle: return "Sin conexión"
        case .connecting: return "Conectando…"
        case .live: return "En vivo · Binance"
        case .simulated: return "Datos simulados"
        case .failed(let reason): return reason
        }
    }

    var color: Color {
        switch self {
        case .live: return Theme.positive
        case .connecting: return .yellow
        case .simulated: return Theme.analysis
        case .failed, .idle: return Theme.negative
        }
    }

    var isLive: Bool {
        if case .live = self { return true }
        return false
    }

    var isSimulated: Bool {
        if case .simulated = self { return true }
        return false
    }
}

/// Formato de precios y porcentajes.
enum PriceFormatter {
    private static let formatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US")
        return formatter
    }()

    static func string(_ usd: Double, currency: String = "USD", eurRate: Double = 1) -> String {
        let isEUR = currency == "EUR" && eurRate > 0
        let value = isEUR ? usd / eurRate : usd
        let symbol = isEUR ? "€" : "$"
        let magnitude = abs(value)
        let digits: Int
        if magnitude >= 1 {
            digits = 2
        } else if magnitude >= 0.01 {
            digits = 4
        } else {
            digits = 6
        }
        formatter.minimumFractionDigits = digits
        formatter.maximumFractionDigits = digits
        return symbol + (formatter.string(from: NSNumber(value: value)) ?? "\(value)")
    }

    static func usd(_ value: Double) -> String {
        string(value, currency: "USD")
    }

    static func percent(_ value: Double) -> String {
        (value >= 0 ? "+" : "") + String(format: "%.2f%%", value)
    }

    static func compact(_ value: Double) -> String {
        let magnitude = abs(value)
        if magnitude >= 1_000_000_000 {
            return String(format: "%.2fB", value / 1_000_000_000)
        } else if magnitude >= 1_000_000 {
            return String(format: "%.2fM", value / 1_000_000)
        } else if magnitude >= 1_000 {
            return String(format: "%.1fK", value / 1_000)
        }
        return String(format: "%.0f", value)
    }

    static func decimal(_ value: Double, digits: Int = 1) -> String {
        String(format: "%.\(digits)f", value)
    }

    /// Convierte el texto escrito por el usuario ("65,000.50", "65000,5") a número.
    static func parse(_ text: String) -> Double? {
        var cleaned = text.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: " ", with: "")
        guard !cleaned.isEmpty else { return nil }
        if cleaned.contains(",") && cleaned.contains(".") {
            cleaned = cleaned.replacingOccurrences(of: ",", with: "")
        } else {
            cleaned = cleaned.replacingOccurrences(of: ",", with: ".")
        }
        return Double(cleaned)
    }
}

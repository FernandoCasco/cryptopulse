import Foundation

/// Consulta de velas históricas a la API REST pública de Binance.
enum BinanceREST {
    private static let hosts = ["https://api.binance.com", "https://data-api.binance.vision"]

    static func klines(symbol: String, range: ChartRange) async throws -> [Candle] {
        var lastError: Error = URLError(.badServerResponse)
        for host in hosts {
            let address = "\(host)/api/v3/klines?symbol=\(symbol)USDT&interval=\(range.interval)&limit=\(range.limit)"
            guard let url = URL(string: address) else { continue }
            var request = URLRequest(url: url)
            request.timeoutInterval = 8
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                    lastError = URLError(.badServerResponse)
                    continue
                }
                let candles = try parse(data)
                if !candles.isEmpty { return candles }
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    /// Cada vela llega como arreglo: [tiempoApertura, apertura, máximo, mínimo, cierre, volumen, ...]
    private static func parse(_ data: Data) throws -> [Candle] {
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [[Any]] else {
            throw URLError(.cannotParseResponse)
        }
        return rows.compactMap { row -> Candle? in
            guard row.count >= 5,
                  let openTime = (row[0] as? NSNumber)?.doubleValue,
                  let open = (row[1] as? String).flatMap(Double.init),
                  let high = (row[2] as? String).flatMap(Double.init),
                  let low = (row[3] as? String).flatMap(Double.init),
                  let close = (row[4] as? String).flatMap(Double.init) else { return nil }
            return Candle(date: Date(timeIntervalSince1970: openTime / 1000),
                          open: open, high: high, low: low, close: close)
        }
    }
}

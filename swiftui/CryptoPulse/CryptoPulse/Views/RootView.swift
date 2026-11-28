import SwiftUI

struct RootView: View {
    @EnvironmentObject private var market: MarketService
    @EnvironmentObject private var performance: PerformanceMonitor
    @State private var showSplash = true

    var body: some View {
        ZStack(alignment: .top) {
            if showSplash {
                SplashView()
                    .transition(.opacity)
            } else {
                MainTabView()
                    .transition(.opacity)
            }

            if let banner = market.banner, !showSplash {
                BannerView(text: banner)
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onTapGesture { market.banner = nil }
                    .zIndex(2)
            }

            FPSHudOverlay()
                .zIndex(3)
        }
        .animation(.easeInOut(duration: 0.4), value: showSplash)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: market.banner)
        .task {
            performance.start()
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            showSplash = false
        }
        .onChange(of: market.banner) { newValue in
            guard let text = newValue else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                if market.banner == text { market.banner = nil }
            }
        }
    }
}

struct MainTabView: View {
    var body: some View {
        TabView {
            DashboardView()
                .tabItem { Image(systemName: "house.fill") }
            WatchlistView()
                .tabItem { Image(systemName: "star.fill") }
            AlertsView()
                .tabItem { Image(systemName: "bell.fill") }
            ComparativeAnalysisView()
                .tabItem { Image(systemName: "chart.bar.fill") }
            SettingsView()
                .tabItem { Image(systemName: "gearshape.fill") }
        }
        .tint(Theme.accent)
    }
}

struct SplashView: View {
    @State private var pulse = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x0D0F14), Color(hex: 0x14213D)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(Theme.accent.opacity(0.18))
                        .frame(width: 120, height: 120)
                        .scaleEffect(pulse ? 1.12 : 0.95)
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 48, weight: .semibold))
                        .foregroundColor(Theme.accent)
                }
                Text("CryptoPulse")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                Text("Mercado cripto en tiempo real")
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.7))
                ProgressView()
                    .tint(.white)
                    .padding(.top, 12)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

struct BannerView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundColor(.white)
            .multilineTextAlignment(.leading)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(hex: 0x1F2937))
                    .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
            )
    }
}

/// Medidor flotante de FPS: visible durante una prueba o si se activa en Análisis.
struct FPSHudOverlay: View {
    @EnvironmentObject private var performance: PerformanceMonitor

    var body: some View {
        VStack {
            Spacer()
            if performance.showHUD || performance.isRecording {
                FPSHudContent()
            }
        }
    }
}

private struct FPSHudContent: View {
    @EnvironmentObject private var performance: PerformanceMonitor
    @EnvironmentObject private var market: MarketService

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "speedometer")
            Text("\(Int(performance.currentFPS.rounded())) FPS")
                .monospacedDigit()
            Text("·")
            Text("\(Int(market.eventsPerSecond)) ev/s")
                .monospacedDigit()
            if performance.isRecording {
                Text("·")
                Text("\(Int(performance.progress * 100))%")
                    .monospacedDigit()
            }
        }
        .font(.caption.weight(.bold))
        .foregroundColor(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Capsule().fill(Theme.analysis.opacity(0.92)))
        .padding(.bottom, 60)
        .allowsHitTesting(false)
    }
}

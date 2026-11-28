> Esta carpeta ya incluye el proyecto de Xcode listo para abrir: `CryptoPulse/CryptoPulse.xcodeproj`. Las instrucciones de abajo son para armarlo desde cero.

# CryptoPulse — código fuente (SwiftUI + Core Data)

Requisitos: macOS Monterey con Xcode 14.2 (iOS 16.2). No usa librerías externas.

## Cómo armar el proyecto en Xcode

1. Xcode → File → New → Project → iOS → **App** → Next.
2. Product Name: `CryptoPulse` · Team: None · Organization Identifier: `com.utec`
   Interface: **SwiftUI** · Language: **Swift** · **Use Core Data: DESMARCADO** · Include Tests: desmarcado.
3. Guarda el proyecto y marca **Create Git repository on my Mac**.
4. En el panel izquierdo, borra `ContentView.swift` y `CryptoPulseApp.swift` (clic derecho → Delete → **Move to Trash**).
5. Arrastra las carpetas `App`, `Models`, `Persistence`, `Services` y `Views` al grupo amarillo `CryptoPulse` del panel izquierdo.
   En la ventana que aparece marca **Copy items if needed**, **Create groups** y el target **CryptoPulse**.
6. Arriba elige un simulador (por ejemplo **iPhone 14**) y presiona **▶ (Cmd + R)**.

## Estructura

| Carpeta | Contenido |
|---|---|
| App | Punto de entrada de la app |
| Models | Catálogo de activos, ticker, velas, formatos de precio |
| Persistence | Modelo de Core Data, entidades y repositorio de datos |
| Services | WebSocket de Binance, API REST de velas, alertas, medidor de FPS |
| Views | Las 8 pantallas: Splash, Dashboard, Detalle, Watchlist, Alertas (+ Nueva alerta), Historial, Análisis Comparativo y Ajustes |

## Base de datos (Core Data)

| Entidad | Atributos principales | Relaciones |
|---|---|---|
| Usuario | id, nombre, fechaRegistro | 1–N Watchlist, 1–N Alerta, 1–1 ConfiguracionUsuario |
| Watchlist | id, simbolo, fechaAgregado, orden | N–1 Usuario |
| Alerta | id, simbolo, precioObjetivo, condicion, activa, disparada, fechaCreacion, fechaDisparo, precioDisparo | N–1 Usuario |
| HistorialPrecio | id, simbolo, precio, variacion24h, fecha, fuente | — |
| ConfiguracionUsuario | id, monedaReferencia, tema, notificacionesActivas, intervaloGuardado, modoSimulacion | 1–1 Usuario |
| MedicionRendimiento (nueva) | id, fecha, tecnologia, fpsPromedio, fpsMinimo, jankPorcentaje, eventosPorSegundo, duracionSegundos, entorno, notas | — |

El modelo se define en código (`Persistence/CoreDataModel.swift`), por eso no hay archivo `.xcdatamodeld`.

## Datos de mercado

- Tiempo real: WebSocket público de Binance (`stream.binance.com`, con respaldo en `data-stream.binance.vision`).
- Gráficos: API REST pública de Binance (`/api/v3/klines`).
- Si no hay internet, la app pasa sola a **datos simulados** (se indica en pantalla) y reintenta conectarse cada 30 s.
  El historial guardado con Core Data se puede consultar sin conexión.

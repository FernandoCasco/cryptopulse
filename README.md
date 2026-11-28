# CryptoPulse: SwiftUI frente a Flutter en iOS

Proyecto de la materia ETPS4 (UTEC, ciclo 02-2026): **Análisis comparativo del desarrollo nativo con SwiftUI vs. multiplataforma (Flutter / React Native) para aplicaciones iOS.**

CryptoPulse es una app de monitoreo de criptomonedas en tiempo real. Se implementó completa en SwiftUI y, como versión mínima equivalente, en Flutter, para medir bajo las mismas condiciones el rendimiento (FPS y jank) cuando llegan muchos eventos de mercado por segundo.

## Estructura

| Carpeta | Contenido |
|---|---|
| `swiftui/` | App nativa completa (SwiftUI, Core Data, WebSocket de Binance, Swift Charts) |
| `flutter/` | Versión mínima en Flutter con la misma prueba de rendimiento |
| `mediciones/` | Resultados de las pruebas (capturas y tabla) |
| `docs/` | [Página del proyecto (GitHub Pages)](https://fernandocasco.github.io/cryptopulse/) |

## Equipo

Miguel Garay José Ricardo, Orellana Zelaya Aristides Antonio, Pérez Casco Fernando Miguel, Vicente Beltan Mario Ernesto.
Catedrático: Ing. José Orlando Girón Barrera.

## Entorno de pruebas

macOS 12.6.5 en VMware Workstation Pro (8 GB RAM, 4 núcleos, sin aceleración gráfica), Xcode 14.2, simulador iPhone 14 Pro (iOS 16.2). Los FPS absolutos no son representativos de un iPhone real; lo que se compara es el comportamiento relativo de ambas tecnologías en el mismo entorno.

## Cómo ejecutar

**SwiftUI:** crear un proyecto iOS App en Xcode 14.2 (SwiftUI, sin Core Data) y arrastrar las carpetas `App`, `Models`, `Persistence`, `Services` y `Views`. Ver `swiftui/LEEME.md`.

**Flutter:** con Flutter 3.7.x instalado, dentro de `flutter/` ejecutar `flutter create --platforms=ios .` y luego `flutter run`.

## Prueba de rendimiento

10 activos, frecuencia por activo de En vivo, 10, 30 y 60 Hz (hasta 600 eventos/s), duraciones de 15, 30 y 60 s. Se registra FPS promedio, FPS mínimo, porcentaje de jank (cuadros que tardan más de 25 ms) y eventos por segundo.

## Publicación

Página del proyecto (GitHub Pages): https://fernandocasco.github.io/cryptopulse/

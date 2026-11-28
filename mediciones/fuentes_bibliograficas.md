# Fuentes para el análisis comparativo (APA 7)

Lin, F. (2025). *A comparative analysis of Flutter and native mobile application development* [Tesis de maestría, Universidad de Ámsterdam y Vrije Universiteit Amsterdam]. https://staff.fnwi.uva.nl/a.s.z.belloum/MSctheses/MScthesis_Fangqi_lin.pdf

Ramachandrappa, N. C. (2024). A comparative analysis of native vs React Native mobile app development. *International Journal of Computer Trends and Technology, 72*(9), 57-62. https://ijcttjournal.org/Volume-72%20Issue-9/IJCTT-V72I9P110.pdf

Shorebird. (2026, 16 de febrero). *Flutter vs React Native in 2026: A technical architecture comparison*. https://shorebird.dev/blog/flutter-vs-react-native
(Nota: blog de un proveedor de actualizaciones OTA para Flutter; usar solo para arquitectura, no para cifras de rendimiento.)

## Datos de Lin (2025) usables en el documento (iPhone 12, iOS 18.1.1, builds release)
- Tamaño de app iOS: Flutter 28.5 MB vs nativo 1.3 MB (app de muestra).
- CPU iOS, lista de 100 elementos: Flutter 4.35 % vs nativo 6.83 %; con 50 elementos 3.22 % vs 2.86 %.
- RAM pico iOS con cámara: 103 MB vs 14 MB; con geolocalización 101 MB vs 13 MB.
- Acelerómetro iOS, tiempo medio: 797 ms vs 49 ms.
- Arranque iOS: prácticamente igual al nativo.
- No midió FPS ni React Native.

## Datos de Ramachandrappa (2024)
- React Native tomó aprox. 70 % del tiempo de desarrollo nativo y redujo el costo ~30 %.
- Nativo: arranque más rápido, menor CPU y memoria, mejor batería y fluidez en animaciones intensivas y sincronización en tiempo real.
- Sin cifras exactas de CPU/memoria/FPS en el texto.

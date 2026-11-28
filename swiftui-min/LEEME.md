# SwiftUI mínima (misma prueba que la versión Flutter)

1. Xcode → File → New → Project → iOS → App. Nombre `CryptoPulseBench`, Interface SwiftUI, Language Swift, sin Core Data.
2. Borra `ContentView.swift` y el archivo `CryptoPulseBenchApp.swift` que crea Xcode (Move to Trash).
3. Arrastra `BenchmarkApp.swift` al proyecto (Copy items if needed, target marcado).
4. Elige el simulador iPhone 14 Pro y ejecuta con ▶.
5. Misma prueba: lista oculta, 30 s, En vivo / 10 / 30 / 60 Hz, 2 corridas cada una, más 1 a 60 Hz con lista visible.
Las líneas `SWIFTUI-MIN | ...` salen en la consola de Xcode.

# CryptoPulse en Flutter (versión mínima para la comparativa)

Requiere Flutter 3.7.12 (compatible con Xcode 14.2). Sin dependencias externas.

## Pasos en la VM de macOS

1. Instalar Flutter (Terminal):
   git clone https://github.com/flutter/flutter.git -b 3.7.12 --depth 1 ~/flutter
   echo 'export PATH="$PATH:$HOME/flutter/bin"' >> ~/.zshrc && source ~/.zshrc
   flutter --version
2. Descomprimir `cryptopulse_flutter.zip` en el Escritorio y entrar a la carpeta.
3. Abrir el simulador (el mismo iPhone 14 Pro de SwiftUI): open -a Simulator
4. Ejecutar: flutter pub get && flutter devices && flutter run -d <id del iPhone 14 Pro>
   La primera compilación tarda varios minutos.
5. En la app: elegir frecuencia y duración, tocar Iniciar. Al terminar aparece la tarjeta con los resultados
   y la línea "FLUTTER | ..." también sale en la Terminal.

## Pruebas a realizar (30 s cada una, mismas que en SwiftUI)

En vivo, 10 Hz, 30 Hz y 60 Hz. Cerrar otras apps y no tocar la VM mientras mide.

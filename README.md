# Watsolution Mobil

Aplicación Flutter. Ejecuta los comandos desde esta carpeta (`watsolution_mobil`).

## Desarrollo en iPhone físico

Entorno comprobado: Flutter 3.47.6, Dart 3.13.5, Xcode 27.2 y CocoaPods 1.17.0.
El proyecto requiere iOS 15 o posterior. No se necesita un simulador.

En este Mac, `~/.zprofile` y `~/.zshrc` seleccionan Xcode mediante `DEVELOPER_DIR`.
Para una terminal que ya estaba abierta:

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
flutter pub get
```

Para comprobar la compilación sin firma:

```sh
./tool/flutter_env.sh build ios --release --no-codesign
```

Este resultado todavía no se puede instalar en un iPhone: necesita firma.

Para instalar y ejecutar:

1. Conecta el iPhone por cable, desbloquéalo y acepta «Confiar».
2. Activa Ajustes → Privacidad y seguridad → Modo desarrollador en el iPhone;
   completa el reinicio si lo solicita.
3. Abre `ios/Runner.xcworkspace` (no el archivo `.xcodeproj`).
4. En Xcode → Settings → Accounts, agrega tu cuenta Apple.
5. En Runner → TARGETS: Runner → Signing & Capabilities, activa
   Automatically manage signing y selecciona tu Team. El identificador actual
   es `com.example.watsolutionMobil`; si Apple indica que no está disponible,
   usa uno único asociado a tu cuenta antes de generar el perfil.
6. Selecciona el iPhone como destino y pulsa Run, o ejecuta:

```sh
flutter devices
./tool/flutter_env.sh run -d <identificador-del-iphone>
```

Si el iPhone pide confiar en el desarrollador, hazlo en Ajustes → General →
VPN y gestión de dispositivos. Para una ejecución release usa
`./tool/flutter_env.sh run --release -d <identificador-del-iphone>`.

Las advertencias de `flutter doctor` sobre Android, Chrome o runtimes de
simulador no impiden compilar para un iPhone físico.

## Verificación

```sh
flutter analyze --no-pub
flutter test
```

## Backend desde .env

El archivo `.env` local contiene `API_BASE_URL`, un origen HTTPS sin `/api`.
Si no existe, copia `.env.example` a `.env`. No agregues secretos del servidor:
los valores de configuración móvil son públicos y se incorporan al binario.

Usa `./tool/flutter_env.sh run` o `./tool/flutter_env.sh build ios --release`
para incorporar el archivo en cada compilación. En VS Code, abre esta carpeta
como proyecto y selecciona una configuración «WatSolution (.env)».

Antes de compilar directamente en Xcode, actualiza la configuración generada:

```sh
./tool/flutter_env.sh build ios --release --config-only
open ios/Runner.xcworkspace
```

Después de cambiar `.env`, vuelve a compilar e instalar la app. La app instalada
no lee el archivo del Mac en tiempo de ejecución. `ApiConfig` usa el valor de
`API_BASE_URL` compilado; un comando Flutter sin estas opciones usa el dominio
predeterminado de producción.

El perfil `field-v2` también requiere `OFFLINE_VERIFY_KEY_BASE64`: la clave
pública Ed25519 de 32 bytes, codificada en Base64, correspondiente a la firma
del backend de ese entorno. No copies `OFFLINE_SIGNING_KEY_BASE64` a la app.
Sin la clave pública correcta, la app rechaza los permisos sin conexión.

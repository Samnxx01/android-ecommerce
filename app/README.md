# MABS by Gabs

Aplicación Flutter para Android e iOS. La tienda se abre en Inicio sin exigir una sesión. El catálogo y el carrito se renderizan en Flutter. **El checkout se carga en una WebView** dentro de la aplicación.

## Ejecutar la app

Ejecuta los comandos desde `app/`, el directorio que contiene [pubspec.yaml](pubspec.yaml). El proyecto declara Dart `^3.14.3`. Para Android se ha probado con Flutter 3.50.3, JDK 17 y Android SDK. Para iOS se necesita macOS con Xcode y un simulador o iPhone.

1. Crea `.env` en este directorio. Si ya existe, conserva tus claves y revisa el entorno.
2. Instala las dependencias con `flutter pub get` y revisa los dispositivos con `flutter devices`.
3. Ejecuta `flutter run --dart-define-from-file=.env`. Para elegir un dispositivo, añade `-d <id>` con el identificador que devuelve Flutter.

En Android Studio, la configuración compartida [app-mabs (.env)](../.run/MABS-env.run.xml) pasa el archivo a Flutter. Si creas otra configuración, añade `--dart-define-from-file=.env` en los argumentos de Flutter y usa `app/` como directorio de trabajo.

### Variables de compilación

Ejemplo para el backend de MABS. Los tres campos de claves se dejan vacíos a propósito.

```dotenv
API_BASE_URL=https://api-azure.mabsbygabs.com
TURNSTILE_BASE_URL=https://mabsbygabs.com/
TURNSTILE_SITE_KEY=
NEW_RELIC_ANDROID_TOKEN=
NEW_RELIC_IOS_TOKEN=
```

| Variable | Uso |
| --- | --- |
| `API_BASE_URL` | Obligatoria. Origen HTTPS con puerto opcional, sin `/api`, credenciales, consulta ni fragmento. |
| `TURNSTILE_BASE_URL` | Origen web autorizado por Cloudflare para el desafío de inicio de sesión. |
| `TURNSTILE_SITE_KEY` | Clave pública de respaldo si la configuración pública del servidor devuelve la clave vacía. |
| `NEW_RELIC_ANDROID_TOKEN` | Token de la aplicación móvil Android en New Relic. |
| `NEW_RELIC_IOS_TOKEN` | Token de la aplicación móvil iOS en New Relic. |

[env.dart](lib/env.dart) lee los valores con `String.fromEnvironment`. Si cambias el archivo, detén la ejecución y vuelve a compilar. En CI, proporciona los valores durante la compilación. Git ignora `.env`, pero los valores usados por Flutter quedan en la aplicación. Guarda las claves privadas de Wompi y el secreto de Turnstile exclusivamente en el servidor.

[backend.dart](lib/core/network/backend.dart) valida el origen. [main.dart](lib/main.dart) lo asigna al cliente Dio y lo reutiliza en la sesión web y Socket.IO. Si falta o es inválido, la app muestra un aviso de configuración y evita conectarse a un servidor predeterminado.

> **Cambio de entorno.** `API_BASE_URL` afecta al cliente Flutter y a las rutas de medios que resuelve contra la API. La tienda web sigue apuntando a `mabsbygabs.com`. Cambiar la API por sí solo no pone el checkout web en modo de pruebas.

## Checkout y Wompi

La app abre el [checkout web de MABS](https://mabsbygabs.com/public/render/finalizar-compra) dentro de Flutter. El primer paso no lanza el navegador externo. La disponibilidad de Wompi y los pasos posteriores dependen del sitio y de la configuración del comercio.

1. [Mi carrito](lib/features/cart/presentation/cart_page.dart) muestra **Continuar en la web** cuando hay artículos. El botón se habilita al terminar las operaciones pendientes si no hay errores y todos los artículos están disponibles dentro de sus límites.
2. [PublicHome](lib/features/menu/presentation/public_home.dart) selecciona `/public/render/finalizar-compra`. La ruta se carga en `InAppWebView` porque queda fuera de las [pantallas de tienda nativas](lib/features/store/presentation/store_page.dart).
3. [WebSession](lib/core/network/web_session.dart) entrega al sitio de MABS el identificador que Flutter usa como `x-session-id`. Si hay una sesión autenticada, prepara las cookies y el token CSRF. Si falla esta preparación, la pantalla ofrece reintentar.
4. **Con PSE**, si el servidor devuelve `wompiCheckoutUrl`, el frontend de MABS asigna esa URL a `window.location.href`. La página navega a Wompi dentro de la WebView. Los pasos adicionales del banco pueden requerir salir de la app. La integración depende del método habilitado y de la respuesta del servidor.
5. Flutter no procesa datos de tarjeta ni recibe un resultado nativo de Wompi. Al volver a abrir el carrito, el [ViewModel](lib/features/cart/presentation/cart_view_model.dart) consulta su estado al backend en lugar de reutilizar un identificador que pudo quedar cerrado.

### Cómo verificar el pago

[Las pruebas del carrito](test/cart_test.dart) verifican el botón y el manejo del identificador. Para comprobar el cobro de extremo a extremo, valida primero que **sitio, backend y pasarela** estén en el entorno de pruebas. Comprueba que los artículos y el total coincidan, prueba la aprobación y la cancelación, y revisa en el backend el estado final del pedido. Abrir el checkout o volver al carrito no confirma que el pago se haya aprobado. Consulta la [guía de Wompi para Widget y Web Checkout](https://docs.wompi.co/docs/colombia/widget-checkout-web/).

## Implementación

[main.dart](lib/main.dart) inicia la telemetría, registra las dependencias con Provider y elige la vista según la sesión. Cada módulo de [features](lib/features) agrupa la presentación, el dominio y los datos. Las vistas observan sus ViewModels, que usan contratos de repositorio. La capa de datos adapta las respuestas de la API al dominio.

| Módulo | Qué resuelve |
| --- | --- |
| [Tienda](lib/features/store/presentation/store_page.dart) | Inicio, catálogo, detalles, Quiénes somos, Modelo de negocio y Contáctanos. El mapa usa contenido web integrado. |
| [Autenticación](lib/features/auth/data/auth_remote.dart) | Login, comprobación de sesión, cierre de sesión y [verificación con Turnstile](docs/turnstile.md). |
| [Menú](lib/features/menu/data/menu_repository_impl.dart) | Combina el árbol administrativo con el catálogo autorizado. El menú público se obtiene por separado. |
| [Administración](lib/features/admin/domain/admin.dart) | Resuelve perfil, productos, rutas y panel. Los destinos sin vista Flutter se abren en la WebView cuando corresponda. |
| [Carrito](lib/features/cart/data/cart_remote.dart) | Consulta y modifica artículos en `/api/carrito`, conserva el identificador de sesión y entrega el flujo al checkout web. |

### Marca y eventos

- El arranque de Android usa un recurso local. Flutter consulta la [paleta](lib/theme/data/remote_palette.dart), el [logo y los fondos](lib/features/auth/data/remote_login_logo.dart) publicados por el servidor. El [indicador de carga](lib/widgets/brand_loader.dart) respeta la preferencia de movimiento reducido.
- [Inicio](lib/features/store/data/home_repository_impl.dart) puede mostrar las campañas y las categorías antes de que termine la descarga de productos.
- [Socket.IO](lib/core/network/socket_events.dart) utiliza `/socket.io` en la sesión administrativa. Los eventos `gobernanza:invalidada`, `parametrizacion:invalidada` y `corporativo:invalidado` solicitan una actualización del menú. El cliente agrupa los avisos cercanos.

### New Relic

[AppMetrics](lib/core/network/app_metrics.dart) selecciona el token de la plataforma activa. Si está vacío o falla la inicialización del agente, la app puede abrirse sin telemetría remota. El observador registra las transiciones del navegador de Flutter, incluida la ruta `/login`. Los cambios de contenido dentro de la WebView no crean rutas de Flutter.

| Evento | Qué mide |
| --- | --- |
| `MabsScreen` | Tiempo hasta el primer fotograma de Flutter y hasta que las pantallas instrumentadas presentan datos o un error. `home` y `homeProducts` distinguen las primeras secciones del catálogo completo. |
| `MabsRequest` | Duración y estado HTTP de las solicitudes del cliente Dio. El estado 0 indica que no hubo respuesta HTTP. |

La configuración habilita los mensajes de consola y la captura de cuerpos de respuestas con error. Evita registrar credenciales, datos de tarjeta y datos personales. Revisa las respuestas de error del servicio antes de habilitar la captura en producción.

## Pruebas y compilación

```sh
flutter analyze lib test
flutter test
flutter test --dart-define-from-file=.env --dart-define=CHECK_BACKEND_ENV=true test/backend_config_test.dart
flutter test --dart-define-from-file=.env --dart-define=CHECK_NEW_RELIC_ENV=true test/new_relic_env_test.dart
flutter build apk --debug --dart-define-from-file=.env
```

La última prueba de configuración requiere los dos tokens móviles. Comprueba su lectura y selección local. Para verificar la recepción de eventos, abre Inicio y el login en cada plataforma y consulta la aplicación correspondiente en New Relic. El emulador Android solo genera actividad de Android. En macOS, usa `flutter run -d <id-ios> --dart-define-from-file=.env` con un simulador o iPhone.

### Diagnóstico rápido

| Síntoma | Qué revisar |
| --- | --- |
| La app avisa que falta el servidor | Comprueba el directorio de trabajo, el argumento `--dart-define-from-file` y el formato de `API_BASE_URL`. |
| Windows pide soporte para enlaces simbólicos | Activa el Modo de desarrollador de Windows si Flutter lo solicita al instalar plugins. |
| El emulador aparece desconectado | Comprueba `flutter devices` y selecciona un dispositivo disponible. |
| Flutter advierte sobre KGP en `newrelic_mobile` | Revisa el resultado final de Gradle. El aviso puede aparecer incluso con Kotlin integrado activo. El [plugin de Android](android/build.gradle.kts) se declara una sola vez y se aplica en [el módulo de la app](android/app/build.gradle.kts). |

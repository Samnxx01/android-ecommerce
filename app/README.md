# MABS by Gabs

Aplicación Flutter para Android e iOS. La tienda pública, el carrito y la facturación se muestran en Flutter. La vista web de pago se reserva para Wompi.

## Simulador de iPhone

En macOS con Flutter, Xcode y un simulador de iPhone disponible, guarda la configuración pública en `app/.env`. Desde `app/` ejecuta

```bash
bash tool/ios_simulator.sh
```

El script utiliza el primer iPhone encendido o inicia uno disponible. Para elegir otro, pasa su UDID como primer argumento. Para usar un archivo distinto, define `MABS_ENV_FILE`. El destino de depuración es el simulador y no requiere configurar un equipo de firma. El nombre es MABS by Gabs y el identificador local es `com.mabsbygabs.app`.

Si no hay dispositivos, instala el runtime de iOS en Xcode y crea un iPhone en Devices and Simulators. Ejecuta `flutter doctor -v` para revisar la configuración. El proyecto usa Swift Package Manager. Si Flutter solicita CocoaPods para algún plugin, instálalo en la Mac según la [guía de iOS](https://docs.flutter.dev/platform-integration/ios/setup).

## Ejecutar la app

Ejecuta los comandos desde `app/`, el directorio que contiene [pubspec.yaml](pubspec.yaml). El proyecto declara Dart `^3.14.3`. Para Android se ha probado con Flutter 3.50.3, JDK 17 y Android SDK. Para iOS se necesita macOS con Xcode y un simulador o iPhone.

1. Crea `.env` en este directorio. Si ya existe, conserva tus claves y revisa el entorno.
2. Instala las dependencias con `flutter pub get` y revisa los dispositivos con `flutter devices`.
3. Ejecuta `flutter run --dart-define-from-file=.env`. Para elegir un dispositivo, añade `-d <id>` con el identificador que devuelve Flutter.

En Android Studio, la configuración compartida [app-mabs (.env)](../.run/MABS-env.run.xml) pasa el archivo a Flutter. Si creas otra configuración, añade `--dart-define-from-file=.env` en los argumentos de Flutter y usa `app/` como directorio de trabajo.

En Android, [Gradle](android/build.gradle.kts) lee únicamente la URL de `app/.env` si la compilación no recibe `API_BASE_URL_FLUTTER` ni `API_BASE_URL`. Mantén `--dart-define-from-file=.env` para incluir las demás variables y para compilar en otras plataformas.

### Variables de compilación

Ejemplo para el backend de MABS. Los tres campos de claves se dejan vacíos a propósito.

```dotenv
API_BASE_URL_FLUTTER=https://api-azure.mabsbygabs.com
TURNSTILE_BASE_URL=https://mabsbygabs.com/
TURNSTILE_SITE_KEY=
NEW_RELIC_ANDROID_TOKEN=
NEW_RELIC_IOS_TOKEN=
```

| Variable | Uso |
| --- | --- |
| `API_BASE_URL_FLUTTER` | Origen HTTPS con puerto opcional, sin `/api`, credenciales, consulta ni fragmento. Si se omite, se usa `API_BASE_URL` por compatibilidad. |
| `TURNSTILE_BASE_URL` | Origen web autorizado por Cloudflare para el desafío de inicio de sesión. |
| `TURNSTILE_SITE_KEY` | Clave pública de respaldo si la configuración pública del servidor devuelve la clave vacía. |
| `NEW_RELIC_ANDROID_TOKEN` | Token de la aplicación móvil Android en New Relic. |
| `NEW_RELIC_IOS_TOKEN` | Token de la aplicación móvil iOS en New Relic. |

[env.dart](lib/env.dart) lee los valores con `String.fromEnvironment`. Si cambias el archivo, detén la ejecución y vuelve a compilar. En CI, proporciona los valores durante la compilación. Git ignora `.env`, pero los valores usados por Flutter quedan en la aplicación. Guarda las claves privadas de Wompi y el secreto de Turnstile exclusivamente en el servidor.

[backend.dart](lib/core/network/backend.dart) valida el origen. [main.dart](lib/main.dart) lo asigna al cliente Dio y lo reutiliza en la sesión web y Socket.IO. Si falta o es inválido, la app muestra un aviso de configuración y evita conectarse a un servidor predeterminado.

## Checkout y Wompi

1. [Explorar](lib/features/menu/presentation/public_home.dart) muestra los destinos públicos compatibles con Flutter. Una ruta desconocida nunca se abre en una vista web.
2. En [Mi carrito](lib/features/cart/presentation/cart_page.dart), **Finalizar compra** abre el [formulario de facturación](lib/features/cart/presentation/checkout_page.dart). El cliente conserva la sesión del carrito y realiza la verificación de Turnstile cuando está activa.
3. [CheckoutRemote](lib/features/cart/data/checkout_remote.dart) envía la facturación a la API configurada, comprueba el total e inicia el flujo PSE de Wompi. Solo se abre una URL HTTPS de `checkout.wompi.co` devuelta por el servidor. La autorización bancaria puede abrir una aplicación externa.
4. Al cerrar Wompi, Flutter consulta el estado en el servidor. La redirección por sí sola no confirma la compra. Al salir se actualiza el carrito por sesión.

### Cómo verificar el pago

[Las pruebas del carrito](test/cart_test.dart) verifican el botón y el manejo del identificador. Para comprobar el cobro de extremo a extremo, valida primero que **sitio, backend y pasarela** estén en el entorno de pruebas. Comprueba que los artículos y el total coincidan, prueba la aprobación y la cancelación, y revisa en el backend el estado final del pedido. Abrir el checkout o volver al carrito no confirma que el pago se haya aprobado. Consulta la [guía de Wompi para Widget y Web Checkout](https://docs.wompi.co/docs/colombia/widget-checkout-web/).

## Implementación

[main.dart](lib/main.dart) inicia la telemetría, registra las dependencias con Provider y elige la vista según la sesión. Cada módulo de [features](lib/features) agrupa la presentación, el dominio y los datos. Las vistas observan sus ViewModels, que usan contratos de repositorio. La capa de datos adapta las respuestas de la API al dominio.

| Módulo | Qué resuelve |
| --- | --- |
| [Tienda](lib/features/store/presentation/store_page.dart) | Inicio, catálogo, detalles, Quiénes somos, Modelo de negocio y Contáctanos. El botón de ubicación abre Google Maps fuera de la app. |
| [Autenticación](lib/features/auth/data/auth_remote.dart) | Login, comprobación de sesión, cierre de sesión y [verificación con Turnstile](docs/turnstile.md). |
| [Menú](lib/features/menu/data/menu_repository_impl.dart) | Combina el árbol administrativo con el catálogo autorizado. El menú público se obtiene por separado. |
| [Administración](lib/features/admin/domain/admin.dart) | Perfil, productos, accesos y panel de usuarios en Flutter. |
| [Gobernanza](lib/features/governance/domain/governance.dart) | El adaptador se elige entre las rutas autorizadas por el backend. Las rutas administrativas sin pantalla móvil muestran un aviso y permiten volver al menú. |
| [Carrito](lib/features/cart/data/cart_remote.dart) | Consulta y modifica artículos en `/api/carrito`, conserva el identificador de sesión y abre la facturación nativa. |

### Administración nativa

[SessionWorkspace](lib/main.dart) comprueba el acceso antes de abrir un módulo privado. El [repositorio de gobernanza](lib/features/governance/data/governance_repository.dart) usa la sesión Bearer de Flutter, el origen configurado y la ruta de la vista en las cabeceras. Los destinos del menú nunca se utilizan como endpoints de escritura. Los cambios requieren confirmación y un método permitido por `/api/seguridad/rutas/mis-acciones`. Si la consulta de métodos falla, la pantalla conserva el modo de lectura. El servidor vuelve a aplicar sus controles de acceso.

- Herencias SA y TG permiten consultar, reasignar vistas y acciones disponibles y desactivar registros. La herencia global permite configurar el marco de un tenant o un usuario.
- Reglas TG permite crear, editar, desactivar y eliminar reglas. Para SA se puede consultar, activar, desactivar y eliminar según el alcance que devuelve el servidor.
- Se pueden actualizar los campos disponibles del tenant global y del perfil corporativo, previsualizar y activar o desactivar logos, editar nombre y orden de rutas y elegir el precio predeterminado de membresía.
- Catálogo Tenant, botones por alcance, jerarquía de usuarios y tenants corporativos ofrecen consultas con búsqueda. Las demás operaciones del sitio requieren la web.

### Rutas de tienda y administración

[NativeRoute](lib/features/menu/domain/native_route.dart) reconoce componentes, títulos y rutas. Conserva los nodos del servidor y agrupa los enlaces sueltos de la misma categoría. Los permisos se verifican contra el menú original. Una actualización por socket reemplaza el menú cuando llega la respuesta y retira los accesos revocados.

- Terceros usa el catálogo de documentos y ubicaciones del formulario de facturación. Permite buscar, paginar, crear, editar y cambiar el estado según los permisos de la vista. El checkout conserva su verificación de identidad independiente.
- Parámetros del modelo de negocio permite editar versiones, párrafos, pasos y botones. La activación requiere permiso PATCH y solo se permite eliminar versiones inactivas.
- La consulta DIAN permite buscar por CUFE, ZipKey o XML y consultar el historial por CUFE. Esta pantalla no transmite facturas.
- Recuperar contraseña solicita un enlace por correo con la verificación configurada por el servidor. El usuario puede pegar el enlace en Flutter para cambiar la contraseña.

Para incorporar otra pantalla, registra su componente y sus rutas en `NativeRoute.resolve` o `Section.resolve`, define el contrato del repositorio y añade pruebas de permisos y revocación en [governance_test.dart](test/governance_test.dart). La sesión de la tienda y el checkout se gestionan aparte.

### Marca y eventos

- El arranque de Android usa un recurso local. Flutter consulta la [paleta](lib/theme/data/remote_palette.dart), el [logo y los fondos](lib/features/auth/data/remote_login_logo.dart) publicados por el servidor. El [indicador de carga](lib/widgets/brand_loader.dart) respeta la preferencia de movimiento reducido.
- [Inicio](lib/features/store/data/home_repository_impl.dart) puede mostrar las campañas y las categorías antes de que termine la descarga de productos.
- [Socket.IO](lib/core/network/socket_events.dart) utiliza `/socket.io` en la sesión administrativa. Los eventos `gobernanza:invalidada`, `herencia-global:invalidada`, `parametrizacion:invalidada` y `corporativo:invalidado` solicitan una actualización del menú. El cliente agrupa los avisos cercanos.

### New Relic

[AppMetrics](lib/core/network/app_metrics.dart) selecciona el token de la plataforma activa. Si está vacío o falla la inicialización del agente, la app puede abrirse sin telemetría remota. El observador registra las transiciones del navegador de Flutter, incluida la ruta `/login`. Los cambios de contenido dentro de la WebView no crean rutas de Flutter.

| Evento | Qué mide |
| --- | --- |
| `MabsScreen` | Tiempo hasta el primer fotograma de Flutter y hasta que las pantallas instrumentadas presentan datos o un error. `home` y `homeProducts` distinguen las primeras secciones del catálogo completo. |
| `MabsRequest` | Método, ruta normalizada, dominio, duración y estado HTTP de Dio. El estado 0 indica que no hubo respuesta HTTP. |

**HTTP requests** agrupa por dominio cuando está seleccionado **Request domain**. Para consultar las operaciones de la nueva compilación por método, ruta y estado, usa NRQL.

```sql
SELECT count(*) AS 'Solicitudes', average(durationMs) AS 'Promedio ms',
       percentile(durationMs, 95) AS 'P95 ms'
FROM MabsRequest WHERE endpoint IS NOT NULL
FACET endpoint, statusCode SINCE 30 minutes ago LIMIT MAX
```

El cliente Dio envía una transacción HTTP por respuesta al agente y conserva el evento personalizado para el desglose. Los fallos de transporte sin respuesta se reportan por separado. Las rutas agrupan identificadores variables, por ejemplo `POST /api/carrito/:cartId/items`. El interceptor excluye parámetros de consulta, credenciales y cuerpos. Los rechazos 403 incluyen una categoría en `reason` cuando es posible reconocerla.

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
| La app avisa que falta el servidor | Comprueba el directorio de trabajo, el argumento `--dart-define-from-file` y el formato de `API_BASE_URL_FLUTTER`. |
| Windows pide soporte para enlaces simbólicos | Activa el Modo de desarrollador de Windows si Flutter lo solicita al instalar plugins. |
| El emulador aparece desconectado | Comprueba `flutter devices` y selecciona un dispositivo disponible. |
| Flutter advierte sobre KGP en `newrelic_mobile` | Revisa el resultado final de Gradle. El aviso puede aparecer incluso con Kotlin integrado activo. El [plugin de Android](android/build.gradle.kts) se declara una sola vez y se aplica en [el módulo de la app](android/app/build.gradle.kts). |

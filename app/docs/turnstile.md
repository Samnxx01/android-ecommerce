# Cloudflare Turnstile en el login

La app consulta `GET /api/seguridad/captcha/publico` antes de cada intento.
Solo omite el desafío si el servidor devuelve `data.activo: false`.
Con captcha activo consulta `GET /api/seguridad/configuracion-publica`
y usa `data.siteKey`. Si está vacía, usa la misma clave pública de respaldo
que la web MABS. Una respuesta fallida o una clave mal formada no desactiva
la verificación.

El diálogo genera un token con la acción `login` y el origen
`https://mabsbygabs.com/`. Al completarse envía inmediatamente el token
en `turnstileToken` a `POST /api/login/cliente`. Cancelar no envía las
credenciales. Cada nuevo intento crea un desafío nuevo; no se guardan tokens.

Para otro entorno se pueden configurar:
- `--dart-define=API_BASE_URL=https://api.example.com`
- `--dart-define=TURNSTILE_BASE_URL=https://example.com/`
- `--dart-define=TURNSTILE_SITE_KEY=CLAVE_PUBLICA` (respaldo si la API devuelve vacío)

El dominio debe estar autorizado tanto en el widget de Cloudflare como en
los hosts permitidos por el backend. La clave secreta permanece en el servidor.

Se usa `flutter_inappwebview: ^6.2.0-beta.3` porque la rama 6.1.x falla con
AGP 9 al referenciar `proguard-android.txt`.
En Windows, `flutter pub get` puede exigir Modo de desarrollador para crear
los enlaces simbólicos de los plugins de escritorio.

Después de agregar el plugin hay que detener y volver a ejecutar la app;
hot reload no incorpora plugins nativos.
La prueba final requiere completar Turnstile e iniciar sesión en un dispositivo.

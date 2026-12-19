// Solo valores públicos. Ejecutar con --dart-define-from-file=.env
const apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://api-azure.mabsbygabs.com',
);

const turnstileBaseUrl = String.fromEnvironment(
  'TURNSTILE_BASE_URL',
  defaultValue: 'https://mabsbygabs.com/',
);

const turnstileSiteKey = String.fromEnvironment(
  'TURNSTILE_SITE_KEY',
  defaultValue: '0x4AAAAAAF_ggjYR44JJOj2D',
);

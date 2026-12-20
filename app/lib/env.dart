// Solo valores públicos. Ejecutar con --dart-define-from-file=.env
const newRelicAndroidToken = String.fromEnvironment('NEW_RELIC_ANDROID_TOKEN');
const newRelicIosToken = String.fromEnvironment('NEW_RELIC_IOS_TOKEN');

const apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL_FLUTTER',
  defaultValue: String.fromEnvironment('API_BASE_URL'),
);

const turnstileBaseUrl = String.fromEnvironment(
  'TURNSTILE_BASE_URL',
  defaultValue: 'https://mabsbygabs.com/',
);

const turnstileSiteKey = String.fromEnvironment(
  'TURNSTILE_SITE_KEY',
  defaultValue: '0x4AAAAAAF_ggjYR44JJOj2D',
);

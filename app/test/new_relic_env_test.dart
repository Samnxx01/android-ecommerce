import 'package:app/core/network/app_metrics.dart';
import 'package:app/env.dart' as env;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newrelic_mobile/newrelic_mobile.dart';

void main() {
  test('selects only the active mobile platform token', () {
    for (final platform in TargetPlatform.values) {
      final token = AppMetrics.tokenFor(
        platform,
        android: ' android-test ',
        ios: ' ios-test ',
      );
      expect(token, switch (platform) {
        TargetPlatform.android => 'android-test',
        TargetPlatform.iOS => 'ios-test',
        _ => '',
      });
    }
  });

  test('a missing token never falls back to the other platform', () {
    expect(
      AppMetrics.tokenFor(TargetPlatform.android, android: '', ios: 'ios'),
      isEmpty,
    );
    expect(
      AppMetrics.tokenFor(TargetPlatform.iOS, android: 'android', ios: ' '),
      isEmpty,
    );
  });

  test('configures automatic instrumentation for both mobile apps', () {
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      final config = AppMetrics.configFor(
        platform,
        android: 'android-test',
        ios: 'ios-test',
      )!;
      expect(
        config.accessToken,
        platform == TargetPlatform.android ? 'android-test' : 'ios-test',
      );
      expect([
        config.analyticsEventEnabled,
        config.networkErrorRequestEnabled,
        config.networkRequestEnabled,
        config.crashReportingEnabled,
        config.interactionTracingEnabled,
        config.httpResponseBodyCaptureEnabled,
        config.loggingEnabled,
        config.webViewInstrumentation,
        config.printStatementAsEventsEnabled,
        config.httpInstrumentationEnabled,
      ], everyElement(isTrue));
    }
    expect(AppMetrics.configFor(TargetPlatform.windows), isNull);
  });

  test(
    'empty platform key skips the agent and keeps Flutter errors local',
    () async {
      final original = FlutterError.onError;
      final metrics = AppMetrics(
        startAgent: (_) async => fail('unexpected start'),
      );
      final config = AppMetrics.configFor(
        TargetPlatform.android,
        android: ' ',
        ios: 'ios-test',
      );
      expect(config, isNull);
      await metrics.start(config);
      expect(FlutterError.onError, same(original));
    },
  );

  test('installs error handling only after a successful agent start', () async {
    final original = FlutterError.onError;
    addTearDown(() => FlutterError.onError = original);
    var calls = 0;
    final metrics = AppMetrics(
      startAgent: (_) async {
        calls++;
        if (calls == 1) throw StateError('offline');
      },
    );
    final config = AppMetrics.configFor(TargetPlatform.iOS, ios: 'ios-test');
    await metrics.start(config);
    expect(FlutterError.onError, same(original));
    await metrics.start(config);
    expect(FlutterError.onError, NewrelicMobile.onError);
    await metrics.start(config);
    expect(calls, 2);
  });

  test('reads the two independent New Relic build variables', () {
    const android = String.fromEnvironment('NEW_RELIC_ANDROID_TOKEN');
    const ios = String.fromEnvironment('NEW_RELIC_IOS_TOKEN');
    // Compare booleans so test failures cannot print actual tokens.
    expect(env.newRelicAndroidToken == android, isTrue);
    expect(env.newRelicIosToken == ios, isTrue);
    if (const bool.fromEnvironment('CHECK_NEW_RELIC_ENV')) {
      expect(
        android.trim().isNotEmpty,
        isTrue,
        reason: 'Missing Android token',
      );
      expect(ios.trim().isNotEmpty, isTrue, reason: 'Missing iOS token');
      expect(android.trim() != ios.trim(), isTrue, reason: 'Duplicate tokens');
      final androidConfig = AppMetrics.configFor(TargetPlatform.android);
      final iosConfig = AppMetrics.configFor(TargetPlatform.iOS);
      expect(androidConfig?.accessToken == android.trim(), isTrue);
      expect(iosConfig?.accessToken == ios.trim(), isTrue);
    }
  });
}

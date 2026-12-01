import 'package:flutter_test/flutter_test.dart';
import 'package:network_module/network_module.dart';

void main() {
  group('NetworkModuleConfig', () {
    test('default config has expected values', () {
      const config = NetworkModuleConfig();
      expect(config.baseUrl, '');
      expect(config.enableConnectivity, true);
      expect(config.enableLogging, true);
      expect(config.maxRetries, 3);
      expect(config.cacheTtl.inMinutes, 5);
    });

    test('create client from config does not throw', () {
      const config = NetworkModuleConfig(baseUrl: 'https://example.com');
      final client = NetworkModule.create(config);
      expect(client, isNotNull);
      expect(client.dio, isNotNull);
      expect(client.dio.options.baseUrl, 'https://example.com');
    });
  });

  group('NetworkModule.create', () {
    test('returns DioClient with config applied', () {
      const config = NetworkModuleConfig(
        baseUrl: 'https://api.test',
        enableRetry: false,
        enableConnectivity: false,
      );
      final client = NetworkModule.create(config);
      expect(client.dio.options.baseUrl, 'https://api.test');
    });
  });
}

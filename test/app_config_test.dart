import 'package:flutter_test/flutter_test.dart';
import 'package:cafe_order/config/app_config.dart';

void main() {
  group('AppConfig Tests', () {
    test('default configuration loads with expected fallback values', () {
      final config = AppConfig.fromEnvironment();

      expect(config.appName, 'CafeOrder');
      expect(config.applicationId, 'com.cafeorder.cafe_order');
      expect(config.cafeName, 'Cafe Contoh');
      expect(config.supabaseUrl, isNotEmpty);
      expect(config.supabaseAnonKey, isNotEmpty);
    });
  });
}

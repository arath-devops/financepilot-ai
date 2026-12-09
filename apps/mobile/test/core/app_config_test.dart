import 'package:financepilot/core/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses known flavors and falls back to dev', () {
    expect(Flavor.parse('prod'), Flavor.prod);
    expect(Flavor.parse('stg'), Flavor.stg);
    expect(Flavor.parse('unknown'), Flavor.dev);
  });

  test('hasBackend requires url and key', () {
    const empty = AppConfig(
      flavor: Flavor.dev,
      supabaseUrl: '',
      supabasePublishableKey: '',
    );
    const full = AppConfig(
      flavor: Flavor.prod,
      supabaseUrl: 'https://x.supabase.co',
      supabasePublishableKey: 'k',
    );
    expect(empty.hasBackend, isFalse);
    expect(full.hasBackend, isTrue);
    expect(full.isProd, isTrue);
  });

  test('invite link uses the web app url and encodes the token', () {
    const config = AppConfig(
      flavor: Flavor.prod,
      supabaseUrl: 'https://x.supabase.co',
      supabasePublishableKey: 'k',
      webAppUrl: 'https://app.financepilot.mx/',
    );
    expect(
      config.inviteLink('ab+c'),
      'https://app.financepilot.mx/invite?token=ab%2Bc',
    );
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:fitrah_launcher/core/app_identity.dart';

void main() {
  test('focus mode uses the Focus Clock app identity', () {
    expect(appDisplayNameForMode('focus'), 'Focus Clock');
  });
}

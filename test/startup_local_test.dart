import 'package:flutter_test/flutter_test.dart';

import 'firebase_startup.dart';

void main() {
  testWidgets('Android sans google-services.json ouvre la connexion', (tester) {
    return checkStartup(tester, cloud: false);
  });
}

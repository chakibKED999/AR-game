import 'package:flutter_test/flutter_test.dart';

import 'firebase_startup.dart';

void main() {
  testWidgets('Android avec configuration cloud isole la démo', (tester) {
    return checkStartup(tester, cloud: true);
  });
}

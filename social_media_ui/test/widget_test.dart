import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:social_media_ui/main.dart';

void main() {
  testWidgets('shows the login screen when there is no active session',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('SocialTok'), findsOneWidget);
    expect(find.text('LOGIN'), findsOneWidget);
    expect(find.text("Don't have an account? "), findsOneWidget);
  });
}

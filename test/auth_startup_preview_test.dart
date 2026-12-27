import 'package:flutter_test/flutter_test.dart';
import 'package:newitt_media_control_room/app/app.dart';
import 'package:newitt_media_control_room/backend/supabase/supabase_config.dart';
import 'package:newitt_media_control_room/main.dart';

void main() {
  testWidgets('unconfigured startup opens the development preview login', (
    tester,
  ) async {
    await tester.pumpWidget(
      NewittApp(
        home: AuthStartupGate(
          initializeSupabase: () async => SupabaseConnectionStatus.notConfigured,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsWidgets);
    expect(find.text('Development preview'), findsOneWidget);
    expect(find.text('Open development preview'), findsOneWidget);

    await tester.ensureVisible(find.text('Open development preview'));
    await tester.tap(find.text('Open development preview'));
    await tester.pumpAndSettle();

    expect(find.text('Control Room'), findsOneWidget);
    expect(find.text('Dashboard'), findsOneWidget);
  });

  testWidgets('a failed Supabase connection still shows the retry screen', (
    tester,
  ) async {
    await tester.pumpWidget(
      NewittApp(
        home: AuthStartupGate(
          initializeSupabase: () async => SupabaseConnectionStatus.unavailable,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Authentication unavailable'), findsOneWidget);
    expect(find.text('Retry connection'), findsOneWidget);
    expect(find.text('Open development preview'), findsNothing);
  });
}

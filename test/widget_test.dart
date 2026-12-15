import 'package:fintrack/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('FinTrack app loads', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: FinTrackApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Beranda'), findsOneWidget);
  });
}

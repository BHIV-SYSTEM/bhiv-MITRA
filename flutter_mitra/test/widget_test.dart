import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_mitra/main.dart';

void main() {
  testWidgets('Mitra app smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const MitraApp());
    expect(find.byType(MitraApp), findsOneWidget);
  });
}

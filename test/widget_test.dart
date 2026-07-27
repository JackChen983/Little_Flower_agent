import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_application_1/app/app.dart';

void main() {
  testWidgets('shows companion shell and chat entry', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: CompanionApp()));
    await tester.pumpAndSettle();

    expect(find.text('聊天'), findsOneWidget);
    expect(find.text('日记'), findsOneWidget);
    expect(find.text('计划'), findsOneWidget);
    expect(find.text('我的'), findsOneWidget);
    expect(find.text('新的聊天'), findsWidgets);
  });
}

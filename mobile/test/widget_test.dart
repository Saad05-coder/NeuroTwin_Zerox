import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neurotwin/main.dart';

void main() {
  testWidgets('Consent is explicit and demo does not manufacture metrics', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1360, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const NeuroTwinApp());
    await tester.pump();

    final consent = find.byType(CheckboxListTile);
    expect(tester.widget<CheckboxListTile>(consent).value, isFalse);
    expect(find.text('شاهد تمرينًا توضيحيًا'), findsOneWidget);
    await tester.tap(find.text('شاهد تمرينًا توضيحيًا'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('نتائج التحليل:'), findsNothing);
    expect(find.text('معاينة التمرين'), findsOneWidget);
    expect(tester.widget<CheckboxListTile>(consent).value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Compact dashboard renders without an overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const NeuroTwinApp());
    await tester.pump();
    expect(find.text('الملف التجريبي والموافقة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

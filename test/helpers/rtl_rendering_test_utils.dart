import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Verifies that Flutter's RTL transform turns a logical LTR icon into its
/// intended physical direction in a rendered control.
void expectRtlDirectionalIconRendered(
  WidgetTester tester,
  Finder control, {
  required IconData logicalIcon,
}) {
  final icon = find.descendant(
    of: control,
    matching: find.byIcon(logicalIcon),
  );
  expect(icon, findsOneWidget);

  final transform = find.descendant(
    of: icon,
    matching: find.byType(Transform),
  );
  expect(transform, findsOneWidget);
  expect(
    tester.widget<Transform>(transform).transform.entry(0, 0),
    -1,
    reason: 'The icon must render mirrored once in RTL.',
  );
}

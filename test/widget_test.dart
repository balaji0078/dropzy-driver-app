import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dropzy_driver/widgets/common.dart';
import 'package:dropzy_driver/core/theme.dart';

void main() {
  testWidgets('Driver logo renders', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildDropzyTheme(),
        home: const Scaffold(body: Center(child: DropzyIconTile())),
      ),
    );
    expect(find.byIcon(Icons.local_shipping_rounded), findsOneWidget);
  });
}

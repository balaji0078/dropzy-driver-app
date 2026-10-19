import 'package:dropzy_driver/core/theme.dart';
import 'package:dropzy_driver/core_api/copy.dart';
import 'package:dropzy_driver/core_api/models.dart';
import 'package:dropzy_driver/screens/v2/verify_weight_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('D6: actual weight field starts empty, filters input, no amount field', (tester) async {
    final shipment = ShipmentView.fromJson({
      'id': 's1',
      'dcn': 'DCN-MAA-BLR-2610-000001',
      'state': 'WEIGHT_CHECK_REQUIRED',
      'parcel': {'declaredWeightGrams': 500, 'declaredWeightDisplay': '0.50 kg'},
      'allowedActions': ['RECORD_WEIGHT'],
      'blockedActions': [],
    });
    await tester.pumpWidget(MaterialApp(theme: buildDropzyTheme(), home: VerifyWeightScreen(shipment: shipment)));
    await tester.pump();

    expect(find.text('0.50 kg'), findsOneWidget);
    expect(find.text('Declared by customer'), findsOneWidget);
    expect(find.text(DriverCopy.scaleInstructions), findsOneWidget);
    final field = find.byKey(const Key('actualWeightField'));
    expect(tester.widget<TextField>(field).controller!.text, isEmpty); // never prefilled
    expect(find.byType(TextField), findsOneWidget); // the only input: no amount field

    await tester.enterText(field, '0.8');
    expect(tester.widget<TextField>(field).controller!.text, '0.8');
    await tester.enterText(field, '0.8.1');
    expect(tester.widget<TextField>(field).controller!.text, '0.8');

    // Switching unit clears the field rather than converting it.
    await tester.tap(find.text('g'));
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    await tester.enterText(field, '80.5');
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
  });
}

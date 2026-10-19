import 'package:dropzy_driver/core_api/action_gate.dart';
import 'package:dropzy_driver/core_api/copy.dart';
import 'package:dropzy_driver/core_api/driver_api.dart';
import 'package:dropzy_driver/core_api/labels.dart';
import 'package:dropzy_driver/core_api/local/outbox_store.dart';
import 'package:dropzy_driver/core_api/models.dart';
import 'package:flutter_test/flutter_test.dart';

ShipmentView view({
  List<String> allowed = const [],
  List<Map<String, dynamic>> blocked = const [],
  String label = 'NOT_REQUESTED',
  bool warehouseRequired = false,
}) =>
    ShipmentView.fromJson({
      'id': 's1',
      'dcn': 'DCN-MAA-BLR-2610-000001',
      'state': 'READY_FOR_ORIGIN_HANDOFF',
      'version': 3,
      'route': {'tripId': 't1'},
      'surcharge': {'driverLabel': label},
      'warehouseRequired': warehouseRequired,
      'allowedActions': allowed,
      'blockedActions': blocked,
    });

OutboxItem queued(String kind) => OutboxItem(
    id: 'q-$kind',
    seq: 1,
    idempotencyKey: 'k',
    method: 'POST',
    path: '/x',
    kind: kind,
    shipmentId: 's1',
    createdAtDevice: DateTime.utc(2026));

ActionState gate(String action, ShipmentView v,
    {bool live = true, Duration age = Duration.zero, List<OutboxItem> open = const []}) {
  final label = PaymentLabels.render(code: v.driverLabel, age: age, cached: !live);
  return ActionGate.evaluate(action: action, shipment: v, live: live, age: age, label: label, openItems: open);
}

void main() {
  test('buttons come only from allowedActions / blockedActions', () {
    final v = view(allowed: ['ACCEPT'], blocked: [
      {'action': 'LOAD', 'code': 'SURCHARGE_PAYMENT_REQUIRED', 'message': 'Cannot proceed: unpaid.'}
    ]);
    expect(gate('ACCEPT', v).enabled, isTrue);
    expect(gate('REJECT', v).visible, isFalse);
    final load = gate('LOAD', v);
    expect(load.visible, isTrue);
    expect(load.enabled, isFalse);
    expect(load.message, 'Cannot proceed: unpaid.');
  });

  test('warehouseRequired hides DELIVER', () {
    expect(gate('DELIVER', view(allowed: ['DELIVER'], warehouseRequired: true)).visible, isFalse);
    expect(gate('DELIVER', view(allowed: ['DELIVER'])).enabled, isTrue);
  });

  test('offline: ACCEPT/LOAD queueable only from a ≤30 min cache with NOT_REQUESTED or PAID', () {
    final ok = gate('LOAD', view(allowed: ['LOAD'], label: 'PAID'), live: false, age: const Duration(minutes: 20));
    expect(ok.enabled, isTrue);
    expect(ok.willQueue, isTrue);

    final old = gate('LOAD', view(allowed: ['LOAD']), live: false, age: const Duration(minutes: 31));
    expect(old.enabled, isFalse);
    expect(old.message, DriverCopy.confirmPaymentOnline);

    final awaiting = gate('ACCEPT', view(allowed: ['ACCEPT'], label: 'AWAITING_PAYMENT'),
        live: false, age: const Duration(minutes: 5));
    expect(awaiting.message, DriverCopy.confirmPaymentOnline);

    // Other queueable actions only need the action in the cached allowedActions.
    final arrive = gate('ARRIVE', view(allowed: ['ARRIVE'], label: 'AWAITING_PAYMENT'),
        live: false, age: const Duration(hours: 3));
    expect(arrive.enabled && arrive.willQueue, isTrue);
  });

  test('online-only actions are disabled offline', () {
    final d = gate('DELIVER', view(allowed: ['DELIVER']), live: false);
    expect(d.message, DriverCopy.deliveryNeedsInternet);
    expect(gate('REJECT', view(allowed: ['REJECT']), live: false).message, DriverCopy.needsInternet);
    expect(gate('PLACE_HOLD', view(allowed: ['PLACE_HOLD']), live: false).enabled, isFalse);
  });

  test('queued measurement blocks LOAD with "Weight not synced — do not load"', () {
    final s = gate('LOAD', view(allowed: ['LOAD']), open: [queued(OutboxKind.measurement)]);
    expect(s.enabled, isFalse);
    expect(s.message, DriverCopy.weightNotSynced);
  });

  test('a queued action cannot be queued twice; online-only waits for queued records', () {
    expect(gate('LOAD', view(allowed: ['LOAD']), open: [queued(OutboxKind.custody('LOADED'))]).message,
        DriverCopy.alreadyQueued);
    expect(gate('DELIVER', view(allowed: ['DELIVER']), open: [queued(OutboxKind.custody('ARRIVED_AT_DESTINATION'))]).message,
        DriverCopy.syncParcelFirst);
  });

  test('Depart count excludes parcels whose LOADED is already queued', () {
    final items = [
      for (final st in ['READY_FOR_ORIGIN_HANDOFF', 'ACCEPTED_AT_ORIGIN', 'LOADED', 'BOOKED'])
        ManifestItem.fromJson({'shipmentId': 'id-$st', 'dcn': st, 'state': st}),
    ];
    final draft = DriverCommands.custody(
        shipmentId: 'id-ACCEPTED_AT_ORIGIN', tripId: 't', type: 'LOADED', deviceTime: DateTime.utc(2026));
    final q = OutboxItem(
        id: 'q',
        seq: 1,
        idempotencyKey: 'k',
        method: draft.method,
        path: draft.path,
        kind: draft.kind,
        shipmentId: draft.shipmentId,
        createdAtDevice: DateTime.utc(2026));
    expect(ManifestLogic.notLoadedCount(items, const []), 3);
    expect(ManifestLogic.notLoadedCount(items, [q]), 2);
    expect(DriverCopy.departConfirm(2), 'Depart now? 2 parcels are not loaded and will be flagged to operations.');
  });
}

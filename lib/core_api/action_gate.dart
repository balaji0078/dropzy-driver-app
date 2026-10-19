import 'copy.dart';
import 'labels.dart';
import 'local/outbox_store.dart';
import 'models.dart';

/// How a D5 action button is rendered.
class ActionState {
  const ActionState.hidden()
      : visible = false,
        enabled = false,
        message = null,
        willQueue = false;
  const ActionState.enabled({this.willQueue = false})
      : visible = true,
        enabled = true,
        message = null;
  const ActionState.disabled(this.message)
      : visible = true,
        enabled = false,
        willQueue = false;

  final bool visible;
  final bool enabled;

  /// Shown under a disabled button.
  final String? message;

  /// The action will be saved in the outbox (offline).
  final bool willQueue;
}

/// Button enablement for D5. Server gates come from `allowedActions` /
/// `blockedActions` only (CLIENT_CONTRACTS.md §1.7); this adds the device-side
/// offline guards of §3.6 and never re-implements a server gate.
class ActionGate {
  ActionGate._();

  /// Actions whose command may be queued offline (§3.6).
  static const queueable = {
    'ORIGIN_CHECK',
    'RECORD_WEIGHT',
    'ACCEPT',
    'LOAD',
    'TRANSIT_HANDOFF',
    'ARRIVE',
    'WAREHOUSE_HANDOFF',
  };

  /// Custody event type sent for each queueable custody action.
  static const custodyType = {
    'ORIGIN_CHECK': 'ORIGIN_CHECK_STARTED',
    'ACCEPT': 'ACCEPTED_AT_ORIGIN',
    'LOAD': 'LOADED',
    'TRANSIT_HANDOFF': 'TRANSIT_HANDOFF',
    'ARRIVE': 'ARRIVED_AT_DESTINATION',
    'WAREHOUSE_HANDOFF': 'WAREHOUSE_HANDOFF',
  };

  /// [live]: the snapshot is a fresh server response (online). When false
  /// the cached-data rules apply even if the radio is up.
  static ActionState evaluate({
    required String action,
    required ShipmentView shipment,
    required bool live,
    required Duration age,
    required PaymentLabelView label,
    required List<OutboxItem> openItems,
  }) {
    final blocked = shipment.blocked(action);
    final allowed = shipment.allows(action);
    if (!allowed && blocked == null) return const ActionState.hidden();
    // §6.4: when the parcel must go to the warehouse, DELIVER is not offered.
    if (action == 'DELIVER' && shipment.warehouseRequired) return const ActionState.hidden();
    if (blocked != null) return ActionState.disabled(blocked.message);

    final measurementQueued = openItems.any((i) => i.kind == OutboxKind.measurement);
    final type = custodyType[action];
    final duplicate = action == 'RECORD_WEIGHT'
        ? measurementQueued
        : (type != null && openItems.any((i) => i.kind == OutboxKind.custody(type)));
    if (duplicate) return const ActionState.disabled(DriverCopy.alreadyQueued);

    if ((action == 'LOAD' || action == 'ACCEPT') && measurementQueued) {
      return const ActionState.disabled(DriverCopy.weightNotSynced);
    }

    if (!queueable.contains(action)) {
      if (!live) {
        return ActionState.disabled(
            action == 'DELIVER' ? DriverCopy.deliveryNeedsInternet : DriverCopy.needsInternet);
      }
      // Online-only commands must not overtake records still queued for it.
      if (openItems.isNotEmpty) return const ActionState.disabled(DriverCopy.syncParcelFirst);
      return const ActionState.enabled();
    }

    if (live) return const ActionState.enabled();

    // Offline guard (§3.6): ACCEPT / LOAD only from a cached snapshot no older
    // than 30 min that allowed it and whose label is NOT_REQUESTED or PAID.
    if (action == 'ACCEPT' || action == 'LOAD') {
      final fresh = age <= PaymentLabels.paidMaxAge;
      final clear = !label.unknown && (label.code == 'NOT_REQUESTED' || label.code == 'PAID');
      if (!fresh || !clear) return const ActionState.disabled(DriverCopy.confirmPaymentOnline);
    }
    return const ActionState.enabled(willQueue: true);
  }
}

/// Manifest helpers (D3).
class ManifestLogic {
  ManifestLogic._();

  static const preLoadStates = {
    'BOOKED',
    'WEIGHT_CHECK_REQUIRED',
    'WEIGHT_REVIEW',
    'SURCHARGE_PAYMENT_PENDING',
    'READY_FOR_ORIGIN_HANDOFF',
    'ACCEPTED_AT_ORIGIN',
  };

  /// n in "Depart now? {n} parcels are not loaded…": items in pre-load
  /// states, minus those whose LOADED record is already queued (the global
  /// FIFO sends it before DEPARTED).
  static int notLoadedCount(List<ManifestItem> items, List<OutboxItem> open) {
    final queuedLoad = open
        .where((o) => o.kind == OutboxKind.custody('LOADED'))
        .map((o) => o.shipmentId)
        .toSet();
    return items
        .where((i) => preLoadStates.contains(i.state) && !queuedLoad.contains(i.shipmentId))
        .length;
  }

  static const filters = ['All', 'To check', 'Awaiting payment', 'Ready', 'Loaded', 'Destination'];

  static bool matches(String filter, ManifestItem i) {
    switch (filter) {
      case 'To check':
        return const {'BOOKED', 'WEIGHT_CHECK_REQUIRED', 'WEIGHT_REVIEW'}.contains(i.state);
      case 'Awaiting payment':
        return i.driverLabel == 'AWAITING_PAYMENT' ||
            i.driverLabel == 'PAYMENT_PENDING_VERIFICATION' ||
            i.state == 'SURCHARGE_PAYMENT_PENDING';
      case 'Ready':
        return const {'READY_FOR_ORIGIN_HANDOFF', 'ACCEPTED_AT_ORIGIN'}.contains(i.state);
      case 'Loaded':
        return const {'LOADED', 'IN_TRANSIT'}.contains(i.state);
      case 'Destination':
        return const {
          'ARRIVED_AT_DESTINATION',
          'WAREHOUSE_HOLD_UNPAID',
          'WAREHOUSE_HELD_OTHER',
          'READY_FOR_PICKUP',
          'DELIVERED',
          'PICKED_UP',
        }.contains(i.state);
    }
    return true;
  }

  /// Trip events offered for a trip status (server decides; this only picks
  /// which buttons to show).
  static List<String> tripEvents(String tripStatus) {
    switch (tripStatus) {
      case 'SCHEDULED':
        return const ['BOARDING_STARTED', 'DEPARTED'];
      case 'BOARDING':
        return const ['DEPARTED'];
      case 'DEPARTED':
        return const ['ARRIVED_FINAL'];
    }
    return const [];
  }
}

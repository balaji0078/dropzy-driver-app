import 'api_error.dart';
import 'formatting.dart';
import 'weight_input.dart';

/// Exact driver UX copy (CLIENT_CONTRACTS.md §3, §6). Keep strings verbatim.
class DriverCopy {
  DriverCopy._();

  // ── D1 ──
  static const notADriver =
      'This number is not registered as a Dropzy driver. Contact operations.';
  static const mfaNotSupported =
      'This account needs additional verification that the driver app does not support. '
      'Contact operations.';

  // ── D3 / §3.6 ──
  static String lastSynced(DateTime t) => 'Last synced ${Fmt.time(t)}';
  static String offlineManifest(DateTime t) =>
      'Offline — showing data from ${Fmt.time(t)}. Payment status may have changed.';
  static const manifestTooOld = 'Manifest too old. Connect to refresh.';
  static String departConfirm(int n) =>
      'Depart now? $n parcels are not loaded and will be flagged to operations.';
  static String unsyncedCount(int n) => '$n unsynced';
  static const unsynced = 'Unsynced';
  static String syncedAt(DateTime t) => 'Synced ${Fmt.time(t)}';
  static const rejectedByServer = 'Rejected by server';

  // ── offline guards ──
  static const confirmPaymentOnline = 'Payment status must be confirmed online before loading.';
  static const weightNotSynced = 'Weight not synced — do not load';
  static const needsInternet = 'This action needs an internet connection.';
  static const deliveryNeedsInternet =
      'Delivery needs an internet connection to verify payment and OTP.';
  static const alreadyQueued = 'Already saved on this device — waiting to sync.';
  static const syncParcelFirst = 'Sync the saved records for this parcel first.';
  static const statusUnknown = 'Status unknown — sync to confirm';

  // ── D4 ──
  static const notOnTrip = 'This parcel is not on your trip.';
  static const parcelNotFound = 'Parcel not found. Check the code.';
  static const offlineScanQr =
      'You are offline. Type the DCN printed under the QR code to find the parcel.';

  // ── D6 / D7 ──
  static const scaleInstructions =
      'Place the parcel alone on the scale. Wait for the reading to settle. '
      'Enter exactly what the scale shows.';
  static const offlineWeight =
      'You are offline. The weight will be saved and the charge calculated when you are back '
      'online. Do not load this parcel until it shows Paid or Not requested.';
  static const confirmAndRequestPayment = 'Confirm & request payment';
  static const confirmWeight = 'Confirm weight';

  static String outcomeText(String outcome, {String? total}) {
    switch (outcome) {
      case 'WITHIN_TOLERANCE':
        return 'Within allowed variance — no extra charge.';
      case 'UNDER_DECLARED':
        return 'Lighter than declared — no extra charge.';
      case 'OVER_WITHIN_BILLABLE':
        return 'Heavier, but within the weight already paid for — no extra charge.';
      case 'CHARGEABLE':
        return 'Extra charge applies. The customer will be asked to pay ${total ?? 'the extra charge'}.';
    }
    return '';
  }

  // ── D8 ──
  static String payBy(DateTime deadline, Duration left) =>
      'Customer must pay by ${Fmt.timeDate(deadline)} (${Fmt.countdown(left)})';
  static const paidPanel = 'Surcharge paid — eligible to proceed';
  static const waivedPanel = 'Waived by Dropzy — eligible to proceed';

  static String intentStatusText(String status) {
    switch (status) {
      case 'CREATED':
        return 'Payment started by the customer';
      case 'REQUIRES_ACTION':
        return 'Customer is completing the payment';
      case 'PENDING_PROVIDER':
        return 'Waiting for the payment provider';
      case 'SUCCEEDED':
        return 'Payment verified';
      case 'FAILED':
        return 'Payment failed';
      case 'CANCELLED':
        return 'Payment cancelled';
      case 'EXPIRED':
        return 'Payment attempt expired';
      case 'REFUND_PENDING':
      case 'REFUNDED':
      case 'PARTIALLY_REFUNDED':
        return 'Payment verified (refund recorded)';
    }
    return status;
  }

  // ── D9 ──
  static const weightExceptionReasons = <String, String>{
    'SCALE_UNAVAILABLE': 'Scale not available',
    'MEASUREMENT_DISPUTED_AT_COUNTER': 'Customer disputes the reading',
    'PACKAGE_DAMAGED': 'Package damaged',
    'OTHER': 'Other',
  };
  static const weightExceptionSent = 'Sent to operations for review. Do not load this parcel.';

  // ── D10 ──
  static const rejectReasons = <String, String>{
    'PROHIBITED_ITEM': 'Prohibited item',
    'UNSAFE_PACKAGING': 'Unsafe packaging',
    'IDENTITY_MISMATCH': 'Sender ID mismatch',
    'CUSTOMER_NO_SHOW': 'Customer did not show',
    'OTHER': 'Other',
  };
  static const rejectPhotoRequired = {'PROHIBITED_ITEM', 'UNSAFE_PACKAGING'};

  // ── "Report safety issue" (PLACE_HOLD, D5 rev 2) ──
  static const holdReasons = <String, Map<String, String>>{
    'SAFETY': {
      'SUSPECTED_PROHIBITED': 'Suspected prohibited item',
      'DAMAGED_LEAKING': 'Damaged or leaking',
    },
    'IDENTITY': {
      'RECEIVER_ID_MISMATCH': 'Receiver ID does not match',
      'SENDER_ID_MISMATCH': 'Sender ID does not match',
    },
  };
  static const holdPlaced =
      'Hold placed. Operations has been notified. Do not hand over or load this parcel.';

  // ── D11 ──
  static String handOverConfirm(String dcn, String collector) =>
      'Hand parcel $dcn to $collector? This cannot be undone.';
  static const podConsent = "Only with the receiver's consent";

  // ── D12 ──
  static const waitingToSync = 'Waiting to sync';
  static const syncing = 'Syncing';
  static String rejectedNeedsReview(String message) => 'Rejected — needs review: $message';
  static String sendOldRecord(DateTime created) => 'Send this record from ${Fmt.dateTime(created)}?';

  // ── D5 actions ──
  static const actionLabels = <String, String>{
    'ORIGIN_CHECK': 'Start weight check',
    'RECORD_WEIGHT': 'Verify weight',
    'REPORT_WEIGHT_EXCEPTION': 'Report weighing problem',
    'ACCEPT': 'Accept parcel',
    'REJECT': 'Reject parcel',
    'LOAD': 'Load on bus',
    'TRANSIT_HANDOFF': 'Hand over to colleague',
    'ARRIVE': 'Arrived',
    'DELIVER': 'Deliver to receiver',
    'WAREHOUSE_HANDOFF': 'Hand over to warehouse',
    'PLACE_HOLD': 'Report safety issue',
  };

  /// Display order of the D5 action buttons.
  static const actionOrder = [
    'ORIGIN_CHECK',
    'RECORD_WEIGHT',
    'REPORT_WEIGHT_EXCEPTION',
    'ACCEPT',
    'REJECT',
    'LOAD',
    'TRANSIT_HANDOFF',
    'ARRIVE',
    'DELIVER',
    'WAREHOUSE_HANDOFF',
    'PLACE_HOLD',
  ];

  // ── §6.4 directives ──
  static String doNotHandOver(String? warehouseName) =>
      'Do not hand over. Take this parcel to ${warehouseName ?? 'the warehouse'}.';

  static String? warehouseReason(String? reason) {
    switch (reason) {
      case 'CUTOFF_EXPIRED':
        return 'Extra charge not paid by the deadline.';
      case 'SERVICE_OPTION':
        return 'Customer chose warehouse pickup.';
      case 'HOLD_ACTIVE':
        return 'Parcel is on hold.';
      case 'RECEIVER_NO_SHOW':
        return 'Receiver did not collect.';
      case 'SUPERVISOR_DIRECTED':
        return 'Operations instruction.';
    }
    return null;
  }

  static const holdTypeLabels = <String, String>{
    'SURCHARGE_UNPAID': 'Unpaid charge',
    'DISPUTE': 'Dispute',
    'IDENTITY': 'Identity',
    'SAFETY': 'Safety',
    'OPERATIONAL': 'Operational',
    'CUTOFF_EXPIRED': 'Cutoff passed',
  };

  static String holdLabel(String type) => holdTypeLabels[type] ?? type;

  /// §6 copy keyed by `error.code` (fallback `error.message`).
  /// [receiverOtp]: the error came from `POST /shipments/{id}/receiver-otp`
  /// (OTP_THROTTLED has receiver-specific copy).
  static String forError(
    CoreApiException e, {
    String? warehouseName,
    String? amountDisplay,
    bool receiverOtp = false,
  }) {
    final d = e.details;
    String? amount() {
      final p = d['amountDuePaise'];
      if (p is num) return Fmt.inr(p.toInt());
      return amountDisplay;
    }

    switch (e.code) {
      case 'SURCHARGE_PAYMENT_REQUIRED':
        final a = amount();
        return a == null
            ? e.message
            : 'Cannot proceed: extra weight charge of $a is unpaid. Ask the customer to pay in '
                'the Dropzy app. Do not accept cash or screenshots.';
      case 'PAYMENT_PENDING':
        if (e.reason == 'PROVIDER_PENDING' || e.reason == 'CAPTURED_DURING_CANCEL') {
          return 'Payment in progress — wait for verification before re-weighing.';
        }
        return "Cannot proceed yet: the payment is being verified. Wait for 'Paid'.";
      case 'WEIGHT_MEASUREMENT_REQUIRED':
        return 'Weigh the parcel before accepting it.';
      case 'PAYMENT_DEADLINE_EXPIRED':
        return 'Payment deadline passed. Do not load. Contact operations.';
      case 'WAREHOUSE_TRANSFER_REQUIRED':
        return doNotHandOver(d['warehouseName']?.toString() ?? warehouseName);
      case 'WAREHOUSE_HOLD_ACTIVE':
        final holds = d['holds'];
        final types = holds is List
            ? holds
                .map((h) => h is Map ? holdLabel('${h['type']}') : holdLabel('$h'))
                .toSet()
                .join(', ')
            : '';
        return 'This parcel is on hold${types.isEmpty ? '' : ' ($types)'}. '
            'Do not load or hand over. Contact operations.';
      case 'TRIP_ASSIGNMENT_MISMATCH':
        return notOnTrip;
      case 'SHIPMENT_STATE_CONFLICT':
        return 'This parcel was updated by someone else. Showing the latest status.';
      case 'SURCHARGE_ALREADY_SETTLED':
        return 'The charge is already settled. Weight cannot be changed now; ask operations if '
            'it is wrong.';
      case 'ACTUAL_WEIGHT_INVALID':
        return WeightRules.invalidCopy;
      case 'EVIDENCE_REQUIRED':
        return 'Take a photo of the scale reading to continue.';
      case 'RECEIVER_VERIFICATION_FAILED':
        switch (e.reason) {
          case 'WRONG_CODE':
            return 'Incorrect OTP. ${d['attemptsRemaining'] ?? 0} attempts left.';
          case 'EXPIRED':
            return 'OTP expired. Send a new OTP.';
          case 'LOCKED':
            return 'Too many wrong attempts. Send a new OTP.';
          case 'NOT_ISSUED':
            return 'Send an OTP to the receiver first.';
        }
        return e.message;
      case 'OTP_THROTTLED':
        final secs = d['retryAfterSeconds'];
        if (receiverOtp) {
          if (e.reason == 'ISSUE_CAP') {
            final wait = secs is num ? Fmt.countdown(Duration(seconds: secs.toInt())) : 'a while';
            return 'OTP limit reached for this parcel. Try again in $wait.';
          }
          if (e.reason == 'SHIPMENT_LOCKED') {
            return 'Too many wrong OTPs for this parcel. Operations must verify the receiver before '
                'it can be released.';
          }
          return 'Please wait ${secs ?? 30} s before sending another OTP.';
        }
        return 'Too many attempts. Try again in ${secs ?? 30} s.';
      case 'OTP_INVALID':
        return 'Incorrect code. ${d['attemptsRemaining'] ?? 0} attempts left.';
      case 'OTP_EXPIRED':
        return 'Code expired. Tap Resend.';
      case 'SESSION_REVOKED':
        return SessionEndedException.sessionEndedMessage;
    }
    return e.message;
  }
}

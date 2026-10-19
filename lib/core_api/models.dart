// Core API models (openapi.yaml components/schemas). Plain immutable classes
// with tolerant fromJson; every server snapshot keeps its raw JSON so it can be
// cached verbatim in SQLite. No money or payment state is derived here.

Map<String, dynamic> _m(dynamic v) =>
    v is Map ? v.cast<String, dynamic>() : const <String, dynamic>{};
List<dynamic> _l(dynamic v) => v is List ? v : const [];
String? _s(dynamic v) => v?.toString();
String _sd(dynamic v, [String d = '']) => v?.toString() ?? d;
int? _i(dynamic v) => v is int ? v : (v is num ? v.toInt() : int.tryParse('${v ?? ''}'));
int _id(dynamic v, [int d = 0]) => _i(v) ?? d;
bool _b(dynamic v) => v == true || v == 'true';
DateTime? _dt(dynamic v) => v == null ? null : DateTime.tryParse(v.toString());
List<String> _strings(dynamic v) => _l(v).map((e) => e.toString()).toList();

// ─── auth ───

class OtpChallenge {
  OtpChallenge({
    required this.challengeId,
    this.phoneMasked,
    this.expiresAt,
    required this.resendAfterSeconds,
    required this.codeLength,
  });

  factory OtpChallenge.fromJson(Map<String, dynamic> j) => OtpChallenge(
        challengeId: _sd(j['challengeId']),
        phoneMasked: _s(j['phoneMasked']),
        expiresAt: _dt(j['expiresAt']),
        resendAfterSeconds: _id(j['resendAfterSeconds'], 30),
        // Box count comes from the API; 6 when absent (local dev returns 4).
        codeLength: _i(j['codeLength']) ?? 6,
      );

  final String challengeId;
  final String? phoneMasked;
  final DateTime? expiresAt;
  final int resendAfterSeconds;
  final int codeLength;
}

class RoleGrant {
  RoleGrant({required this.role, this.operatorId});
  factory RoleGrant.fromJson(dynamic j) {
    if (j is String) return RoleGrant(role: j);
    final m = _m(j);
    return RoleGrant(role: _sd(m['role']), operatorId: _s(m['operatorId']));
  }
  final String role;
  final String? operatorId;
}

class Me {
  Me({required this.id, required this.phone, this.name, required this.roles, this.primaryRole});

  factory Me.fromJson(Map<String, dynamic> j) => Me(
        id: _sd(j['id']),
        phone: _sd(j['phone']),
        name: _s(j['name']),
        roles: _l(j['roles']).map(RoleGrant.fromJson).toList(),
        primaryRole: _s(j['primaryRole']),
      );

  final String id;
  final String phone;
  final String? name;
  final List<RoleGrant> roles;
  final String? primaryRole;

  bool get isDriver => roles.any((r) => r.role == 'driver');

  Map<String, dynamic> toJson() => {
        'id': id,
        'phone': phone,
        'name': name,
        'roles': [
          for (final r in roles) {'role': r.role, 'operatorId': r.operatorId},
        ],
        'primaryRole': primaryRole,
      };

  String get firstName {
    final n = (name ?? '').trim();
    if (n.isEmpty) return 'Driver';
    return n.split(RegExp(r'\s+')).first;
  }
}

class AuthResult {
  AuthResult({
    required this.mfaRequired,
    this.accessToken,
    this.refreshToken,
    this.user,
    this.isNewUser = false,
  });

  factory AuthResult.fromJson(Map<String, dynamic> j) => AuthResult(
        mfaRequired: _b(j['mfaRequired']),
        accessToken: _s(j['accessToken']),
        refreshToken: _s(j['refreshToken']),
        user: j['user'] is Map ? Me.fromJson(_m(j['user'])) : null,
        isNewUser: _b(j['isNewUser']),
      );

  final bool mfaRequired;
  final String? accessToken;
  final String? refreshToken;
  final Me? user;
  final bool isNewUser;
}

// ─── catalog-ish refs ───

class StopRef {
  StopRef({this.id, this.code, this.name, this.cityName});
  factory StopRef.fromJson(dynamic j) {
    final m = _m(j);
    return StopRef(
        id: _s(m['id']), code: _s(m['code']), name: _s(m['name']), cityName: _s(m['cityName']));
  }
  final String? id;
  final String? code;
  final String? name;
  final String? cityName;

  String get display => name ?? cityName ?? code ?? '—';
}

class PartyView {
  PartyView({this.name, this.phone, this.phoneMasked = true});
  factory PartyView.fromJson(dynamic j) {
    final m = _m(j);
    return PartyView(
      name: _s(m['name']),
      phone: _s(m['phone']),
      phoneMasked: m['phoneMasked'] == null ? true : _b(m['phoneMasked']),
    );
  }
  final String? name;
  final String? phone;
  final bool phoneMasked;
}

// ─── trips & manifest ───

class DriverTrip {
  DriverTrip({
    required this.tripId,
    this.routeName,
    this.operatorName,
    this.vehicleReg,
    required this.status,
    this.assignmentRole,
    this.departureAt,
    this.arrivalAt,
    this.delayMinutes = 0,
    this.stops = const [],
    this.shipmentCount = 0,
    this.unpaidSurchargeCount = 0,
    required this.raw,
  });

  factory DriverTrip.fromJson(Map<String, dynamic> j) => DriverTrip(
        tripId: _sd(j['tripId'] ?? j['id']),
        routeName: _s(j['routeName']),
        operatorName: _s(j['operatorName']),
        vehicleReg: _s(j['vehicleReg']),
        status: _sd(j['status'], 'SCHEDULED'),
        assignmentRole: _s(j['assignmentRole']),
        departureAt: _dt(j['departureAt']),
        arrivalAt: _dt(j['arrivalAt']),
        delayMinutes: _id(j['delayMinutes']),
        stops: _l(j['stops']).map((s) => StopRef.fromJson(_m(s)['stop'])).toList(),
        shipmentCount: _id(j['shipmentCount']),
        unpaidSurchargeCount: _id(j['unpaidSurchargeCount']),
        raw: j,
      );

  final String tripId;
  final String? routeName;
  final String? operatorName;
  final String? vehicleReg;
  final String status;
  final String? assignmentRole;
  final DateTime? departureAt;
  final DateTime? arrivalAt;
  final int delayMinutes;
  final List<StopRef> stops;
  final int shipmentCount;
  final int unpaidSurchargeCount;
  final Map<String, dynamic> raw;
}

class ManifestItem {
  ManifestItem({
    required this.shipmentId,
    required this.dcn,
    required this.state,
    this.stateLabel,
    this.version = 0,
    this.origin,
    this.destination,
    this.category,
    this.declaredWeightGrams,
    this.declaredWeightDisplay,
    this.latestActualWeightGrams,
    this.driverLabel,
    this.driverLabelText,
    this.amountDuePaise = 0,
    this.cutoffAt,
    this.warehouseRequired = false,
    this.holdTypes = const [],
    this.sender,
    this.receiver,
    this.allowedActions = const [],
  });

  factory ManifestItem.fromJson(Map<String, dynamic> j) => ManifestItem(
        shipmentId: _sd(j['shipmentId'] ?? j['id']),
        dcn: _sd(j['dcn']),
        state: _sd(j['state']),
        stateLabel: _s(j['stateLabel']),
        version: _id(j['version']),
        origin: j['origin'] == null ? null : StopRef.fromJson(j['origin']),
        destination: j['destination'] == null ? null : StopRef.fromJson(j['destination']),
        category: _s(j['category']),
        declaredWeightGrams: _i(j['declaredWeightGrams']),
        declaredWeightDisplay: _s(j['declaredWeightDisplay']),
        latestActualWeightGrams: _i(j['latestActualWeightGrams']),
        driverLabel: _s(j['driverLabel']),
        driverLabelText: _s(j['driverLabelText']),
        amountDuePaise: _id(j['amountDuePaise']),
        cutoffAt: _dt(j['cutoffAt']),
        warehouseRequired: _b(j['warehouseRequired']),
        holdTypes: _strings(j['holdTypes']),
        sender: j['sender'] == null ? null : PartyView.fromJson(j['sender']),
        receiver: j['receiver'] == null ? null : PartyView.fromJson(j['receiver']),
        allowedActions: _strings(j['allowedActions']),
      );

  final String shipmentId;
  final String dcn;
  final String state;
  final String? stateLabel;
  final int version;
  final StopRef? origin;
  final StopRef? destination;
  final String? category;
  final int? declaredWeightGrams;
  final String? declaredWeightDisplay;
  final int? latestActualWeightGrams;
  final String? driverLabel;
  final String? driverLabelText;
  final int amountDuePaise;
  final DateTime? cutoffAt;
  final bool warehouseRequired;
  final List<String> holdTypes;
  final PartyView? sender;
  final PartyView? receiver;
  final List<String> allowedActions;
}

class Manifest {
  Manifest({required this.trip, required this.items, this.serverTime, required this.raw});

  factory Manifest.fromJson(Map<String, dynamic> j) => Manifest(
        trip: DriverTrip.fromJson(_m(j['trip'])),
        items: _l(j['items']).map((e) => ManifestItem.fromJson(_m(e))).toList(),
        serverTime: _dt(j['serverTime']),
        raw: j,
      );

  final DriverTrip trip;
  final List<ManifestItem> items;
  final DateTime? serverTime;
  final Map<String, dynamic> raw;
}

// ─── shipment view ───

class BlockedAction {
  BlockedAction({required this.action, required this.code, required this.message, this.details});
  factory BlockedAction.fromJson(dynamic j) {
    final m = _m(j);
    return BlockedAction(
      action: _sd(m['action']),
      code: _sd(m['code']),
      message: _sd(m['message']),
      details: m['details'] is Map ? _m(m['details']) : null,
    );
  }
  final String action;
  final String code;
  final String message;
  final Map<String, dynamic>? details;
}

class Hold {
  Hold({
    required this.id,
    required this.type,
    required this.status,
    this.reasonCode,
    this.reasonText,
    this.customerMessage,
    this.placedAt,
  });
  factory Hold.fromJson(dynamic j) {
    final m = _m(j);
    return Hold(
      id: _sd(m['id']),
      type: _sd(m['type']),
      status: _sd(m['status'], 'ACTIVE'),
      reasonCode: _s(m['reasonCode']),
      reasonText: _s(m['reasonText']),
      customerMessage: _s(m['customerMessage']),
      placedAt: _dt(m['placedAt']),
    );
  }
  final String id;
  final String type;
  final String status;
  final String? reasonCode;
  final String? reasonText;
  final String? customerMessage;
  final DateTime? placedAt;

  bool get isActive => status == 'ACTIVE';
}

class BreakdownLine {
  BreakdownLine({required this.code, required this.label, required this.amountPaise});
  factory BreakdownLine.fromJson(dynamic j) {
    final m = _m(j);
    return BreakdownLine(
        code: _sd(m['code']), label: _sd(m['label']), amountPaise: _id(m['amountPaise']));
  }
  final String code;
  final String label;
  final int amountPaise;
}

/// SurchargeBreakdown (PRICING.md §4.4) — rendered verbatim, never recomputed.
class SurchargeBreakdown {
  SurchargeBreakdown({
    this.declaredWeightGrams,
    this.actualWeightGrams,
    this.rawDifferenceGrams,
    this.toleranceGrams,
    this.incrementGrams,
    this.billableDifferenceGrams,
    this.extraUnits,
    this.ratePerIncrementPaise,
    this.lines = const [],
    this.totalPaise,
    this.tariffVersion,
    this.display = const {},
  });

  factory SurchargeBreakdown.fromJson(dynamic j) {
    final m = _m(j);
    return SurchargeBreakdown(
      declaredWeightGrams: _i(m['declaredWeightGrams']),
      actualWeightGrams: _i(m['actualWeightGrams']),
      rawDifferenceGrams: _i(m['rawDifferenceGrams']),
      toleranceGrams: _i(m['toleranceGrams']),
      incrementGrams: _i(m['incrementGrams']),
      billableDifferenceGrams: _i(m['billableDifferenceGrams']),
      extraUnits: _i(m['extraUnits']),
      ratePerIncrementPaise: _i(m['ratePerIncrementPaise']),
      lines: _l(m['lines']).map(BreakdownLine.fromJson).toList(),
      totalPaise: _i(m['totalPaise']),
      tariffVersion: _i(m['tariffVersion']),
      display: _m(m['display']).map((k, v) => MapEntry(k, '$v')),
    );
  }

  final int? declaredWeightGrams;
  final int? actualWeightGrams;
  final int? rawDifferenceGrams;
  final int? toleranceGrams;
  final int? incrementGrams;
  final int? billableDifferenceGrams;
  final int? extraUnits;
  final int? ratePerIncrementPaise;
  final List<BreakdownLine> lines;
  final int? totalPaise;
  final int? tariffVersion;
  final Map<String, String> display;
}

class SurchargeQuote {
  SurchargeQuote({
    required this.id,
    this.version,
    required this.status,
    this.totalPaise,
    this.taxRateBps,
    this.tariffVersion,
    this.paymentDeadline,
    this.breakdown,
  });
  factory SurchargeQuote.fromJson(dynamic j) {
    final m = _m(j);
    return SurchargeQuote(
      id: _sd(m['id'] ?? m['quoteId']),
      version: _i(m['version']),
      status: _sd(m['status']),
      totalPaise: _i(m['totalPaise']),
      taxRateBps: _i(m['taxRateBps']),
      tariffVersion: _i(m['tariffVersion']),
      paymentDeadline: _dt(m['paymentDeadline']),
      breakdown: m['breakdown'] == null ? null : SurchargeBreakdown.fromJson(m['breakdown']),
    );
  }
  final String id;
  final int? version;
  final String status;
  final int? totalPaise;
  final int? taxRateBps;
  final int? tariffVersion;
  final DateTime? paymentDeadline;
  final SurchargeBreakdown? breakdown;
}

class PaymentIntentLite {
  PaymentIntentLite({required this.status});
  factory PaymentIntentLite.fromJson(dynamic j) => PaymentIntentLite(status: _sd(_m(j)['status']));
  final String status;
}

/// `surcharge` block of ShipmentView (SurchargeStatus).
class SurchargeStatus {
  SurchargeStatus({
    required this.driverLabel,
    this.driverLabelText,
    this.driverLabelSubtext,
    this.currentQuote,
    this.invoiceStatus,
    this.latestIntent,
    this.amountDuePaise = 0,
    this.amountDueDisplay,
    this.paymentDeadline,
    this.deadlinePassed = false,
    this.disputed = false,
  });

  factory SurchargeStatus.fromJson(dynamic j) {
    final m = _m(j);
    return SurchargeStatus(
      driverLabel: _sd(m['driverLabel'], 'NOT_REQUESTED'),
      driverLabelText: _s(m['driverLabelText']),
      driverLabelSubtext: _s(m['driverLabelSubtext']),
      currentQuote: m['currentQuote'] == null ? null : SurchargeQuote.fromJson(m['currentQuote']),
      invoiceStatus: _s(_m(m['invoice'])['status']),
      latestIntent: m['latestIntent'] == null ? null : PaymentIntentLite.fromJson(m['latestIntent']),
      amountDuePaise: _id(m['amountDuePaise']),
      amountDueDisplay: _s(m['amountDueDisplay']),
      paymentDeadline: _dt(m['paymentDeadline']),
      deadlinePassed: _b(m['deadlinePassed']),
      disputed: _b(m['disputed']),
    );
  }

  final String driverLabel;
  final String? driverLabelText;
  final String? driverLabelSubtext;
  final SurchargeQuote? currentQuote;
  final String? invoiceStatus;
  final PaymentIntentLite? latestIntent;
  final int amountDuePaise;
  final String? amountDueDisplay;
  final DateTime? paymentDeadline;
  final bool deadlinePassed;
  final bool disputed;

  /// Waived quote → PAID label with the "Waived by Dropzy" subtext.
  bool get waived => currentQuote?.status == 'WAIVED' || invoiceStatus == 'WAIVED';
}

class WeightMeasurement {
  WeightMeasurement({this.id, this.actualWeightGrams, this.rawDifferenceGrams, this.outcome});
  factory WeightMeasurement.fromJson(dynamic j) {
    final m = _m(j);
    return WeightMeasurement(
      id: _s(m['id']),
      actualWeightGrams: _i(m['actualWeightGrams']),
      rawDifferenceGrams: _i(m['rawDifferenceGrams']),
      outcome: _s(m['outcome']),
    );
  }
  final String? id;
  final int? actualWeightGrams;
  final int? rawDifferenceGrams;
  final String? outcome;
}

class WarehouseInfo {
  WarehouseInfo({this.id, this.name, this.address, this.openingHours});
  factory WarehouseInfo.fromJson(dynamic j) {
    final m = _m(j);
    return WarehouseInfo(
      id: _s(m['id']),
      name: _s(m['name']),
      address: _s(m['address']),
      openingHours: _s(m['openingHours']),
    );
  }
  final String? id;
  final String? name;
  final String? address;
  final String? openingHours;
}

class ShipmentView {
  ShipmentView({
    required this.id,
    this.dcn,
    required this.state,
    this.stateLabel,
    this.version = 0,
    this.tripId,
    this.routeName,
    this.operatorName,
    this.vehicleReg,
    this.tripStatus,
    this.origin,
    this.destination,
    this.plannedDepartureAt,
    this.serviceOption,
    this.sender,
    this.receiver,
    this.category,
    this.itemDescription,
    this.declaredWeightGrams,
    this.declaredWeightDisplay,
    this.dimensions,
    this.weighingRequired = false,
    this.measurementCount = 0,
    this.latestMeasurement,
    this.openWeightReview = false,
    this.baseFareStatus,
    this.surcharge,
    this.cutoffAt,
    this.cutoffPassed = false,
    this.warehouseRequired = false,
    this.warehouseRequiredReason,
    this.holds = const [],
    this.warehouse,
    this.allowedActions = const [],
    this.blockedActions = const [],
    this.serverTime,
    required this.raw,
  });

  factory ShipmentView.fromJson(Map<String, dynamic> j) {
    final route = _m(j['route']);
    final parties = _m(j['parties']);
    final parcel = _m(j['parcel']);
    final weight = _m(j['weight']);
    final dims = _m(parcel['dimensionsCm']);
    final review = _m(weight['openWeightReview']);
    return ShipmentView(
      id: _sd(j['id']),
      dcn: _s(j['dcn']),
      state: _sd(j['state']),
      stateLabel: _s(j['stateLabel']),
      version: _id(j['version']),
      tripId: _s(route['tripId']),
      routeName: _s(route['routeName']),
      operatorName: _s(route['operatorName']),
      vehicleReg: _s(route['vehicleReg']),
      tripStatus: _s(route['tripStatus']),
      origin: route['origin'] == null ? null : StopRef.fromJson(route['origin']),
      destination: route['destination'] == null ? null : StopRef.fromJson(route['destination']),
      plannedDepartureAt: _dt(route['plannedDepartureAt']),
      serviceOption: _s(j['serviceOption']),
      sender: parties['sender'] == null ? null : PartyView.fromJson(parties['sender']),
      receiver: parties['receiver'] == null ? null : PartyView.fromJson(parties['receiver']),
      category: _s(parcel['category']),
      itemDescription: _s(parcel['itemDescription']),
      declaredWeightGrams: _i(parcel['declaredWeightGrams']),
      declaredWeightDisplay: _s(parcel['declaredWeightDisplay']),
      dimensions: dims.isEmpty
          ? null
          : [dims['length'], dims['width'], dims['height']].map(_i).toList(),
      weighingRequired: _b(weight['weighingRequired']),
      measurementCount: _id(weight['measurementCount']),
      latestMeasurement: weight['latestMeasurement'] == null
          ? null
          : WeightMeasurement.fromJson(weight['latestMeasurement']),
      openWeightReview: review.isNotEmpty && _sd(review['status'], 'OPEN') == 'OPEN',
      baseFareStatus: _s(_m(j['baseFare'])['status']),
      surcharge: j['surcharge'] == null ? null : SurchargeStatus.fromJson(j['surcharge']),
      cutoffAt: _dt(j['cutoffAt']),
      cutoffPassed: _b(j['cutoffPassed']),
      warehouseRequired: _b(j['warehouseRequired']),
      warehouseRequiredReason: _s(j['warehouseRequiredReason']),
      holds: _l(j['holds']).map(Hold.fromJson).toList(),
      warehouse: j['warehouse'] is Map && _m(j['warehouse'])['info'] != null
          ? WarehouseInfo.fromJson(_m(j['warehouse'])['info'])
          : null,
      allowedActions: _strings(j['allowedActions']),
      blockedActions: _l(j['blockedActions']).map(BlockedAction.fromJson).toList(),
      serverTime: _dt(j['serverTime']),
      raw: j,
    );
  }

  final String id;
  final String? dcn;
  final String state;
  final String? stateLabel;
  final int version;
  final String? tripId;
  final String? routeName;
  final String? operatorName;
  final String? vehicleReg;
  final String? tripStatus;
  final StopRef? origin;
  final StopRef? destination;
  final DateTime? plannedDepartureAt;
  final String? serviceOption;
  final PartyView? sender;
  final PartyView? receiver;
  final String? category;
  final String? itemDescription;
  final int? declaredWeightGrams;
  final String? declaredWeightDisplay;
  final List<int?>? dimensions;
  final bool weighingRequired;
  final int measurementCount;
  final WeightMeasurement? latestMeasurement;
  final bool openWeightReview;
  final String? baseFareStatus;
  final SurchargeStatus? surcharge;
  final DateTime? cutoffAt;
  final bool cutoffPassed;
  final bool warehouseRequired;
  final String? warehouseRequiredReason;
  final List<Hold> holds;
  final WarehouseInfo? warehouse;
  final List<String> allowedActions;
  final List<BlockedAction> blockedActions;
  final DateTime? serverTime;
  final Map<String, dynamic> raw;

  String get driverLabel => surcharge?.driverLabel ?? 'NOT_REQUESTED';
  List<Hold> get activeHolds => holds.where((h) => h.isActive).toList();

  bool allows(String action) => allowedActions.contains(action);

  BlockedAction? blocked(String action) {
    for (final b in blockedActions) {
      if (b.action == action) return b;
    }
    return null;
  }

  /// Warehouse name for directives: shipment.warehouse, else any blocker or
  /// error details that carry it.
  String? get warehouseName {
    if (warehouse?.name != null) return warehouse!.name;
    for (final b in blockedActions) {
      final n = b.details?['warehouseName'];
      if (n != null) return '$n';
    }
    return null;
  }
}

// ─── weight ───

class MeasurementEvaluation {
  MeasurementEvaluation({
    this.declaredWeightGrams,
    this.actualWeightGrams,
    this.rawDifferenceGrams,
    this.toleranceGrams,
    this.incrementGrams,
    this.billableDifferenceGrams,
    this.extraUnits,
    required this.outcome,
    this.display = const {},
  });
  factory MeasurementEvaluation.fromJson(dynamic j) {
    final m = _m(j);
    return MeasurementEvaluation(
      declaredWeightGrams: _i(m['declaredWeightGrams']),
      actualWeightGrams: _i(m['actualWeightGrams']),
      rawDifferenceGrams: _i(m['rawDifferenceGrams']),
      toleranceGrams: _i(m['toleranceGrams']),
      incrementGrams: _i(m['incrementGrams']),
      billableDifferenceGrams: _i(m['billableDifferenceGrams']),
      extraUnits: _i(m['extraUnits']),
      outcome: _sd(m['outcome']),
      display: _m(m['display']).map((k, v) => MapEntry(k, '$v')),
    );
  }
  final int? declaredWeightGrams;
  final int? actualWeightGrams;
  final int? rawDifferenceGrams;
  final int? toleranceGrams;
  final int? incrementGrams;
  final int? billableDifferenceGrams;
  final int? extraUnits;
  final String outcome;
  final Map<String, String> display;
}

class MeasurementPreview {
  MeasurementPreview({
    required this.evaluation,
    this.wouldCharge = false,
    this.surcharge,
    this.paymentDeadline,
    this.evidenceRequired = false,
    this.tariffVersion,
  });
  factory MeasurementPreview.fromJson(Map<String, dynamic> j) => MeasurementPreview(
        evaluation: MeasurementEvaluation.fromJson(j['evaluation']),
        wouldCharge: _b(j['wouldCharge']),
        surcharge: j['surcharge'] == null ? null : SurchargeBreakdown.fromJson(j['surcharge']),
        paymentDeadline: _dt(j['paymentDeadline']),
        evidenceRequired: _b(j['evidenceRequired']),
        tariffVersion: _i(j['tariffVersion']),
      );
  final MeasurementEvaluation evaluation;
  final bool wouldCharge;
  final SurchargeBreakdown? surcharge;
  final DateTime? paymentDeadline;
  final bool evidenceRequired;
  final int? tariffVersion;

  bool get chargeable => wouldCharge || evaluation.outcome == 'CHARGEABLE';
}

// ─── misc ───

class ReceiverOtpIssued {
  ReceiverOtpIssued({
    this.purpose,
    this.sentTo,
    this.expiresAt,
    this.resendAfterSeconds = 30,
    this.codeLength = 6,
    this.issuesLeft24h,
  });
  factory ReceiverOtpIssued.fromJson(Map<String, dynamic> j) => ReceiverOtpIssued(
        purpose: _s(j['purpose']),
        sentTo: _s(j['sentTo']),
        expiresAt: _dt(j['expiresAt']),
        resendAfterSeconds: _id(j['resendAfterSeconds'], 30),
        // Box count from the API (RECEIVER_OTP_LENGTH, 6; 4 with the dev code).
        codeLength: _i(j['codeLength']) ?? 6,
        issuesLeft24h: _i(j['issuesLeft24h']),
      );
  final String? purpose;
  final String? sentTo;
  final DateTime? expiresAt;
  final int resendAfterSeconds;
  final int codeLength;
  final int? issuesLeft24h;
}

class AppNotification {
  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    this.templateCode,
    this.shipmentId,
    this.data = const {},
    this.readAt,
    this.createdAt,
  });
  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: _sd(j['id']),
        title: _sd(j['title']),
        body: _sd(j['body']),
        templateCode: _s(j['templateCode']),
        shipmentId: _s(j['shipmentId']),
        data: _m(j['data']),
        readAt: _dt(j['readAt']),
        createdAt: _dt(j['createdAt']),
      );
  final String id;
  final String title;
  final String body;
  final String? templateCode;
  final String? shipmentId;
  final Map<String, dynamic> data;
  final DateTime? readAt;
  final DateTime? createdAt;

  bool get unread => readAt == null;

  /// Deep link target (`data.screen` ∈ shipment | surchargePay).
  String? get targetShipmentId => _s(data['shipmentId']) ?? shipmentId;

  AppNotification markRead(DateTime at) => AppNotification(
        id: id,
        title: title,
        body: body,
        templateCode: templateCode,
        shipmentId: shipmentId,
        data: data,
        readAt: at,
        createdAt: createdAt,
      );
}

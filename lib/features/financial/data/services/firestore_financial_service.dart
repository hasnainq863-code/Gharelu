import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/servly_financial_record.dart';
import '../../domain/financial_period.dart';
import '../../domain/financial_summary.dart';
import '../financial_record_mapper.dart';

class FirestoreFinancialService {
  FirestoreFinancialService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _bookings =>
      _firestore.collection('bookings');

  Future<FinancialSummary> fetchCustomerSummary({
    required String customerId,
    required FinancialPeriod period,
    DateTime? nowUtc,
  }) {
    return _fetchSummary(
      ownerField: 'customerId',
      ownerId: customerId,
      period: period,
      nowUtc: nowUtc,
    );
  }

  Future<FinancialSummary> fetchWorkerSummary({
    required String workerId,
    required FinancialPeriod period,
    DateTime? nowUtc,
  }) {
    return _fetchSummary(
      ownerField: 'selectedWorkerId',
      ownerId: workerId,
      period: period,
      nowUtc: nowUtc,
    );
  }

  Future<FinancialSummary> fetchAdminSummary({
    required FinancialPeriod period,
    DateTime? nowUtc,
  }) {
    return _fetchSummary(period: period, nowUtc: nowUtc);
  }

  Future<List<ServlyFinancialRecord>> fetchCustomerTransactions({
    required String customerId,
    FinancialPeriod period = FinancialPeriod.allTime,
    DateTime? nowUtc,
    int limit = 50,
  }) {
    return _fetchTransactions(
      ownerField: 'customerId',
      ownerId: customerId,
      period: period,
      nowUtc: nowUtc,
      limit: limit,
    );
  }

  Future<List<ServlyFinancialRecord>> fetchWorkerTransactions({
    required String workerId,
    FinancialPeriod period = FinancialPeriod.allTime,
    DateTime? nowUtc,
    int limit = 50,
  }) {
    return _fetchTransactions(
      ownerField: 'selectedWorkerId',
      ownerId: workerId,
      period: period,
      nowUtc: nowUtc,
      limit: limit,
    );
  }

  Future<FinancialSummary> _fetchSummary({
    String? ownerField,
    String? ownerId,
    required FinancialPeriod period,
    DateTime? nowUtc,
  }) async {
    if (ownerField != null && (ownerId == null || ownerId.trim().isEmpty)) {
      return FinancialSummary.empty(period);
    }

    final query = _completedQuery(
      ownerField: ownerField,
      ownerId: ownerId,
      period: period,
      nowUtc: nowUtc,
    );

    final snapshot = await query
        .aggregate(count(), sum('finalPrice'), average('finalPrice'))
        .get();

    return FinancialSummary(
      period: period,
      completedBookingCount: snapshot.count ?? 0,
      completedServiceValuePkr: snapshot.getSum('finalPrice') ?? 0,
      averageBookingValuePkr: snapshot.getAverage('finalPrice') ?? 0,
    );
  }

  Future<List<ServlyFinancialRecord>> _fetchTransactions({
    required String ownerField,
    required String ownerId,
    required FinancialPeriod period,
    required DateTime? nowUtc,
    required int limit,
  }) async {
    final normalizedOwner = ownerId.trim();
    if (normalizedOwner.isEmpty) {
      return const <ServlyFinancialRecord>[];
    }

    final safeLimit = limit.clamp(1, 100);

    final snapshot = await _completedQuery(
      ownerField: ownerField,
      ownerId: normalizedOwner,
      period: period,
      nowUtc: nowUtc,
    ).orderBy('completedAt', descending: true).limit(safeLimit).get();

    return snapshot.docs
        .map(
          (document) => FinancialRecordMapper.tryFromBooking(<String, dynamic>{
            'id': document.id,
            ...document.data(),
          }, fallbackBookingId: document.id),
        )
        .whereType<ServlyFinancialRecord>()
        .toList(growable: false);
  }

  Query<Map<String, dynamic>> _completedQuery({
    String? ownerField,
    String? ownerId,
    required FinancialPeriod period,
    required DateTime? nowUtc,
  }) {
    Query<Map<String, dynamic>> query = _bookings.where(
      'status',
      isEqualTo: 'completed',
    );

    if (ownerField != null) {
      query = query.where(ownerField, isEqualTo: ownerId!.trim());
    }

    final window = PakistanBusinessTime.window(period, nowUtc: nowUtc);

    final start = window.startUtc;
    final end = window.endUtc;

    if (start != null) {
      query = query.where(
        'completedAt',
        isGreaterThanOrEqualTo: Timestamp.fromDate(start),
      );
    }

    if (end != null) {
      query = query.where('completedAt', isLessThan: Timestamp.fromDate(end));
    }

    return query;
  }
}

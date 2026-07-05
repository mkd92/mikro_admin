import '../../core/utils/constants.dart';

class Cheque {
  const Cheque({
    required this.id,
    required this.chequeNumber,
    required this.bankName,
    this.branch,
    required this.amount,
    required this.chequeDate,
    required this.partyId,
    required this.partyName,
    this.invoiceRefs = const [],
    this.purpose,
    required this.receivedBy,
    required this.receivedDate,
    this.depositDate,
    this.clearingDate,
    this.bounceDate,
    this.bounceReason,
    this.represented = false,
    required this.status,
    required this.siteId,
    this.notes,
    this.reconciled = false,
    this.reconciledDate,
    required this.organizationId,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String chequeNumber;
  final String bankName;
  final String? branch;
  final double amount;
  final DateTime chequeDate;
  final int partyId;
  final String partyName;
  final List<String> invoiceRefs;
  final String? purpose;
  final String receivedBy;
  final DateTime receivedDate;
  final DateTime? depositDate;
  final DateTime? clearingDate;
  final DateTime? bounceDate;
  final String? bounceReason;
  final bool represented;
  final ChequeStatus status;
  final int siteId;
  final String? notes;
  final bool reconciled;
  final DateTime? reconciledDate;
  final String organizationId;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isPdc => chequeDate.isAfter(receivedDate);

  static DateTime? _parseNullableDate(dynamic value) =>
      value == null ? null : DateTime.parse(value as String);

  factory Cheque.fromJson(Map<String, dynamic> json) => Cheque(
        id: json['id'] as int,
        chequeNumber: json['cheque_number'] as String,
        bankName: json['bank_name'] as String,
        branch: json['branch'] as String?,
        amount: (json['amount'] as num).toDouble(),
        chequeDate: DateTime.parse(json['cheque_date'] as String),
        partyId: json['party_id'] as int,
        partyName: json['party_name'] as String,
        invoiceRefs: (json['invoice_refs'] as List?)
                ?.map((e) => e as String)
                .toList() ??
            const [],
        purpose: json['purpose'] as String?,
        receivedBy: json['received_by'] as String,
        receivedDate: DateTime.parse(json['received_date'] as String),
        depositDate: _parseNullableDate(json['deposit_date']),
        clearingDate: _parseNullableDate(json['clearing_date']),
        bounceDate: _parseNullableDate(json['bounce_date']),
        bounceReason: json['bounce_reason'] as String?,
        represented: json['represented'] as bool? ?? false,
        status: ChequeStatusX.fromValue(json['status'] as String),
        siteId: json['site_id'] as int,
        notes: json['notes'] as String?,
        reconciled: json['reconciled'] as bool? ?? false,
        reconciledDate: _parseNullableDate(json['reconciled_date']),
        organizationId: json['organization_id'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'cheque_number': chequeNumber,
        'bank_name': bankName,
        'branch': branch,
        'amount': amount,
        'cheque_date': chequeDate.toIso8601String().split('T').first,
        'party_id': partyId,
        'party_name': partyName,
        'invoice_refs': invoiceRefs,
        'purpose': purpose,
        'received_by': receivedBy,
        'received_date': receivedDate.toIso8601String().split('T').first,
        'deposit_date': depositDate?.toIso8601String().split('T').first,
        'clearing_date': clearingDate?.toIso8601String().split('T').first,
        'bounce_date': bounceDate?.toIso8601String().split('T').first,
        'bounce_reason': bounceReason,
        'represented': represented,
        'status': status.value,
        'site_id': siteId,
        'notes': notes,
        'reconciled': reconciled,
        'reconciled_date': reconciledDate?.toIso8601String().split('T').first,
        'organization_id': organizationId,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };
}

class StatusLogEntry {
  const StatusLogEntry({
    required this.id,
    required this.chequeId,
    this.oldStatus,
    required this.newStatus,
    this.changedBy,
    this.changedByName,
    required this.changedAt,
    this.remark,
  });

  final int id;
  final int chequeId;
  final String? oldStatus;
  final String newStatus;
  final String? changedBy;
  final String? changedByName;
  final DateTime changedAt;
  final String? remark;

  factory StatusLogEntry.fromJson(Map<String, dynamic> json) => StatusLogEntry(
        id: json['id'] as int,
        chequeId: json['cheque_id'] as int,
        oldStatus: json['old_status'] as String?,
        newStatus: json['new_status'] as String,
        changedBy: json['changed_by'] as String?,
        changedByName: json['changed_by_name'] as String?,
        changedAt: DateTime.parse(json['changed_at'] as String),
        remark: json['remark'] as String?,
      );
}

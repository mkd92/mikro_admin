import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/shared/models/status_log_entry.dart';

void main() {
  test('StatusLogEntry.fromJson parses all fields', () {
    final entry = StatusLogEntry.fromJson({
      'id': 1,
      'cheque_id': 100010,
      'old_status': 'deposited',
      'new_status': 'bounced',
      'changed_by': 'user-1',
      'changed_by_name': 'Mogappair Admin',
      'changed_at': '2026-06-22T10:00:00.000Z',
      'remark': null,
    });
    expect(entry.id, 1);
    expect(entry.chequeId, 100010);
    expect(entry.oldStatus, 'deposited');
    expect(entry.newStatus, 'bounced');
    expect(entry.changedByName, 'Mogappair Admin');
    expect(entry.changedAt, DateTime.parse('2026-06-22T10:00:00.000Z'));
    expect(entry.remark, isNull);
  });

  test('StatusLogEntry.fromJson handles null old_status (first status)', () {
    final entry = StatusLogEntry.fromJson({
      'id': 2,
      'cheque_id': 100001,
      'old_status': null,
      'new_status': 'received',
      'changed_by': null,
      'changed_by_name': null,
      'changed_at': '2026-07-03T08:00:00.000Z',
      'remark': null,
    });
    expect(entry.oldStatus, isNull);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/shared/models/organization.dart';

void main() {
  test('Organization round-trips through fromJson/toJson', () {
    final json = {
      'id': 'org-1',
      'name': 'Banyam Mikro',
      'created_by': 'user-1',
      'created_at': '2026-07-05T08:00:00.000Z',
    };
    final org = Organization.fromJson(json);
    expect(org.id, 'org-1');
    expect(org.name, 'Banyam Mikro');
    expect(org.createdBy, 'user-1');
    expect(org.createdAt, DateTime.parse('2026-07-05T08:00:00.000Z'));
    expect(org.toJson(), json);
  });

  test('Organization equality is based on all fields', () {
    final a = Organization.fromJson({
      'id': 'org-1',
      'name': 'Banyam Mikro',
      'created_by': 'user-1',
      'created_at': '2026-07-05T08:00:00.000Z',
    });
    final b = Organization.fromJson({
      'id': 'org-1',
      'name': 'Banyam Mikro',
      'created_by': 'user-1',
      'created_at': '2026-07-05T08:00:00.000Z',
    });
    final c = Organization.fromJson({
      'id': 'org-2',
      'name': 'Banyam Mikro',
      'created_by': 'user-1',
      'created_at': '2026-07-05T08:00:00.000Z',
    });
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a == c, false);
  });
}

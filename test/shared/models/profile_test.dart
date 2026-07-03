import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/shared/models/profile.dart';

void main() {
  test('Profile round-trips through fromJson/toJson', () {
    final json = {
      'id': '00000000-0000-0000-0000-000000000001',
      'full_name': 'Mogappair Admin',
      'preferred_site_id': 1,
    };
    final profile = Profile.fromJson(json);
    expect(profile.id, '00000000-0000-0000-0000-000000000001');
    expect(profile.fullName, 'Mogappair Admin');
    expect(profile.preferredSiteId, 1);
    expect(profile.toJson(), json);
  });

  test('Profile handles null preferredSiteId (All sites)', () {
    final profile = Profile.fromJson({
      'id': 'u1',
      'full_name': 'Someone',
      'preferred_site_id': null,
    });
    expect(profile.preferredSiteId, isNull);
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/shared/models/profile.dart';
import 'package:mikro_admin/shared/providers/profile_provider.dart';

class FakeProfileRepository implements ProfileRepository {
  FakeProfileRepository(this.profile);
  final Profile profile;

  @override
  Future<Profile> fetchProfile(String userId) async => profile;
}

void main() {
  test('returns null when there is no signed-in user', () async {
    final container = ProviderContainer(overrides: [
      currentUserIdProvider.overrideWithValue(null),
    ]);
    addTearDown(container.dispose);

    final profile = await container.read(profileProvider.future);
    expect(profile, isNull);
  });

  test('fetches the profile for the signed-in user', () async {
    const expected = Profile(id: 'u1', fullName: 'Mogappair Admin', preferredSiteId: 1);
    final container = ProviderContainer(overrides: [
      currentUserIdProvider.overrideWithValue('u1'),
      profileRepositoryProvider.overrideWithValue(FakeProfileRepository(expected)),
    ]);
    addTearDown(container.dispose);

    final profile = await container.read(profileProvider.future);
    expect(profile, expected);
  });
}

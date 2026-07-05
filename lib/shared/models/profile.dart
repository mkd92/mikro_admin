class Profile {
  const Profile({
    required this.id,
    required this.fullName,
    this.preferredSiteId,
  });

  final String id;
  final String fullName;
  final int? preferredSiteId;

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
        id: json['id'] as String,
        fullName: json['full_name'] as String,
        preferredSiteId: json['preferred_site_id'] as int?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'full_name': fullName,
        'preferred_site_id': preferredSiteId,
      };

  @override
  bool operator ==(Object other) =>
      other is Profile &&
      other.id == id &&
      other.fullName == fullName &&
      other.preferredSiteId == preferredSiteId;

  @override
  int get hashCode => Object.hash(id, fullName, preferredSiteId);
}

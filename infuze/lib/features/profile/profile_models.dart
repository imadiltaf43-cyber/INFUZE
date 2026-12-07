/// Business profile (SRDS Business entity + website).
class BusinessProfile {
  BusinessProfile({
    required this.id,
    required this.email,
    required this.businessName,
    this.industry,
    this.location,
    this.website,
    required this.memberSince,
    required this.profileComplete,
  });

  final String id;
  final String email;
  final String businessName;
  final String? industry;
  final String? location;
  final String? website;
  final DateTime memberSince;
  final bool profileComplete;

  factory BusinessProfile.fromJson(Map<String, dynamic> j) => BusinessProfile(
    id: j['id'] as String,
    email: j['email'] as String,
    businessName: j['businessName'] as String,
    industry: j['industry'] as String?,
    location: j['location'] as String?,
    website: j['website'] as String?,
    memberSince: DateTime.parse(j['memberSince'] as String),
    profileComplete: j['profileComplete'] as bool,
  );
}

/// Creator profile (SRDS Creator entity + bio, price per post).
class CreatorProfile {
  CreatorProfile({
    required this.id,
    required this.email,
    this.displayName,
    this.niche,
    this.nicheSource,
    this.location,
    this.bio,
    this.pricePerPost,
    required this.memberSince,
    required this.profileComplete,
  });

  final String id;
  final String email;
  final String? displayName;
  final String? niche;
  final String? nicheSource; // manual | detected (from linked social profiles)
  final String? location;
  final String? bio;
  final double? pricePerPost;
  final DateTime memberSince;
  final bool profileComplete;

  /// Name to greet the creator with before they set a display name.
  String get greetingName => (displayName?.isNotEmpty ?? false)
      ? displayName!
      : email.split('@').first;

  factory CreatorProfile.fromJson(Map<String, dynamic> j) => CreatorProfile(
    id: j['id'] as String,
    email: j['email'] as String,
    displayName: j['displayName'] as String?,
    niche: j['niche'] as String?,
    nicheSource: j['nicheSource'] as String?,
    location: j['location'] as String?,
    bio: j['bio'] as String?,
    pricePerPost: (j['pricePerPost'] as num?)?.toDouble(),
    memberSince: DateTime.parse(j['memberSince'] as String),
    profileComplete: j['profileComplete'] as bool,
  );
}

/// Fixed lists for dropdowns (GET /api/v1/catalog).
class Catalog {
  Catalog({
    required this.niches,
    required this.cities,
    required this.industries,
    required this.platforms,
  });

  final List<String> niches;
  final List<String> cities;
  final List<String> industries;
  final List<String> platforms;

  factory Catalog.fromJson(Map<String, dynamic> j) {
    List<String> list(String k) => (j[k] as List).cast<String>();
    return Catalog(
      niches: list('niches'),
      cities: list('cities'),
      industries: list('industries'),
      platforms: list('platforms'),
    );
  }
}

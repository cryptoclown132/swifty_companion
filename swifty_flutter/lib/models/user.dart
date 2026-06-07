// lib/models/user.dart

class Skill {
  final String name;
  final double level;
  final double percentage;

  const Skill({
    required this.name,
    required this.level,
    required this.percentage,
  });

  factory Skill.fromJson(Map<String, dynamic> json) {
    final level = (json['level'] as num).toDouble();
    return Skill(
      name: json['name'] as String,
      level: level,
      percentage: ((level % 1) * 100).clamp(0.0, 100.0),
    );
  }

  /// A skill the student has not yet earned (level 0, no progress).
  factory Skill.empty(String name) =>
      Skill(name: name, level: 0, percentage: 0);
}

class Project {
  final String name;
  final String status;
  final String? grade;
  final bool validated;

  const Project({
    required this.name,
    required this.status,
    required this.validated,
    this.grade,
  });

  factory Project.fromJson(Map<String, dynamic> json) {
    return Project(
      name: json['project']['name'] as String,
      status: json['status'] as String,
      grade: json['final_mark']?.toString(),
      validated: json['validated?'] == true,
    );
  }

  bool get isCompleted => status == 'finished';
}

class User {
  final String login;
  final String displayName;
  final String? email;
  final String? phone;
  final String? location;
  final String? imageUrl;
  final double level;
  final int wallet;
  final int correctionPoints;
  final List<Skill> skills;
  final List<Project> projects;

  /// The cursus ID that was selected when parsing this user (default: 21).
  final int cursusId;

  /// Primary campus name (e.g. "Paris", "Wolfsburg").
  final String? campus;

  /// Campus latitude / longitude (looked up from known campuses).
  final double? campusLat;
  final double? campusLng;

  const User({
    required this.login,
    required this.displayName,
    required this.level,
    required this.wallet,
    required this.correctionPoints,
    required this.skills,
    required this.projects,
    this.cursusId = 21,
    this.email,
    this.phone,
    this.location,
    this.imageUrl,
    this.campus,
    this.campusLat,
    this.campusLng,
  });

  User copyWith({List<Skill>? skills}) => User(
        login: login,
        displayName: displayName,
        level: level,
        wallet: wallet,
        correctionPoints: correctionPoints,
        skills: skills ?? this.skills,
        projects: projects,
        cursusId: cursusId,
        email: email,
        phone: phone,
        location: location,
        imageUrl: imageUrl,
        campus: campus,
        campusLat: campusLat,
        campusLng: campusLng,
      );

  /// Known 42 campus coordinates (lat, lng).
  static const Map<String, List<double>> campusCoords = {
    'Paris':        [48.8966, 2.3183],
    'Lyon':         [45.7640, 4.8357],
    'Nice':         [43.6753, 7.2013],
    'Perpignan':    [42.6887, 2.8948],
    'Mulhouse':     [47.7508, 7.3359],
    'Angoulême':    [45.6500, 0.1600],
    'Le Havre':     [49.4944, 0.1079],
    'Lausanne':     [46.5197, 6.6323],
    'Heilbronn':    [49.1427, 9.2109],
    'Wolfsburg':    [52.4227, 10.7865],
    'Berlin':       [52.5003, 13.4026],
    'Vienna':       [48.2082, 16.3738],
    'Seoul':        [37.5247, 126.9218],
    'Tokyo':        [35.6942, 139.7008],
    'São Paulo':    [-23.5505, -46.6333],
    'Rio':          [-22.9068, -43.1729],
    'Belo Horizonte': [-19.9167, -43.9345],
    'Luanda':       [-8.8383, 13.2344],
    'Khouribga':    [32.8811, -6.9063],
    'Ben Guerir':   [32.2283, -7.9531],
    'Tetouan':      [35.5889, -5.3626],
    'Malaga':       [36.7213, -4.4214],
    'Urduliz':      [43.3763, -2.9584],
    'Barcelona':    [41.3874, 2.1686],
    'Madrid':       [40.4168, -3.7038],
    'Lisboa':       [38.7223, -9.1393],
    'Roma':         [41.9028, 12.4964],
    'Firenze':      [43.7696, 11.2558],
    'Istanbul':     [41.0082, 28.9784],
    'Abu Dhabi':    [24.4539, 54.3773],
    'Beirut':       [33.8938, 35.5018],
    'Amman':        [31.9454, 35.9284],
    'Yerevan':      [40.1872, 44.5152],
    'Tbilisi':      [41.7151, 44.8271],
    'Bangkok':      [13.7563, 100.5018],
    'Kuala Lumpur': [3.1390, 101.6869],
    'Singapore':    [1.3521, 103.8198],
    'Adelaide':     [-34.9285, 138.6007],
    'London':       [51.5074, -0.1278],
    'Antananarivo': [-18.8792, 47.5079],
    'Québec':       [46.8139, -71.2080],
    'Prague':       [50.0755, 14.4378],
    'Warsaw':       [52.2297, 21.0122],
  };

  factory User.fromJson(Map<String, dynamic> json) {
    final cursusUsers = json['cursus_users'] as List<dynamic>? ?? [];

    // Prefer main 42 cursus (id 21), fall back to last entry
    final mainCursus = cursusUsers.firstWhere(
      (c) => c['cursus_id'] == 21,
      orElse: () => cursusUsers.isNotEmpty ? cursusUsers.last : null,
    );

    final int cursusId =
        mainCursus != null ? (mainCursus['cursus_id'] as int? ?? 21) : 21;

    final double level =
        mainCursus != null ? (mainCursus['level'] as num).toDouble() : 0.0;

    final List<Skill> skills = mainCursus != null
        ? (mainCursus['skills'] as List<dynamic>? ?? [])
            .map((s) => Skill.fromJson(s as Map<String, dynamic>))
            .toList()
        : [];

    final List<Project> projects =
        (json['projects_users'] as List<dynamic>? ?? [])
            .map((p) => Project.fromJson(p as Map<String, dynamic>))
            .where((p) => p.isCompleted)
            .toList();

    final imageMap = json['image'] as Map<String, dynamic>?;
    final versions = imageMap?['versions'] as Map<String, dynamic>?;
    final imageUrl = versions?['large'] as String? ??
        versions?['medium'] as String? ??
        imageMap?['link'] as String?;


    // Campus: pick the primary campus from campus_users, fall back to first campus object
    final campusUsers = json['campus_users'] as List<dynamic>? ?? [];
    final primaryCampus = campusUsers.firstWhere(
      (cu) => cu['is_primary'] == true,
      orElse: () => campusUsers.isNotEmpty ? campusUsers.first : null,
    );
    String? campusName;
    if (primaryCampus != null) {
      final campusId = primaryCampus['campus_id'];
      final campusList = json['campus'] as List<dynamic>? ?? [];
      final campusObj = campusList.firstWhere(
        (c) => c['id'] == campusId,
        orElse: () => campusList.isNotEmpty ? campusList.first : null,
      );
      campusName = campusObj?['name'] as String?;
    }

    // Look up campus coordinates (try exact match, then prefix match)
    List<double>? coords;
    if (campusName != null) {
      coords = campusCoords[campusName];
      if (coords == null) {
        // Try partial match (e.g. "42 Paris" matches "Paris")
        for (final entry in campusCoords.entries) {
          if (campusName.contains(entry.key) ||
              entry.key.contains(campusName)) {
            coords = entry.value;
            break;
          }
        }
      }
    }

    return User(
      login: json['login'] as String,
      displayName: json['displayname'] as String? ?? json['login'] as String,
      email: json['email'] as String?,
      phone: (json['phone'] as String?) == 'hidden'
          ? null
          : json['phone'] as String?,
      location: json['location'] as String?,
      wallet: (json['wallet'] as num?)?.toInt() ?? 0,
      correctionPoints: (json['correction_point'] as num?)?.toInt() ?? 0,
      imageUrl: imageUrl,
      level: level,
      skills: skills,
      projects: projects,
      cursusId: cursusId,
      campus: campusName,
      campusLat: coords?[0],
      campusLng: coords?[1],
    );
  }
}
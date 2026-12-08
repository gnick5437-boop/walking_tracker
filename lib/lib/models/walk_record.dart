class WalkRecord {
  final String dateKey;
  final int steps;
  final double distanceMeters;
  final double calories;

  const WalkRecord({
    required this.dateKey,
    required this.steps,
    required this.distanceMeters,
    required this.calories,
  });

  double get distanceKm => distanceMeters / 1000.0;

  WalkRecord copyWith({
    String? dateKey,
    int? steps,
    double? distanceMeters,
    double? calories,
  }) {
    return WalkRecord(
      dateKey: dateKey ?? this.dateKey,
      steps: steps ?? this.steps,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      calories: calories ?? this.calories,
    );
  }

  Map<String, dynamic> toJson() => {
        'dateKey': dateKey,
        'steps': steps,
        'distanceMeters': distanceMeters,
        'calories': calories,
      };

  factory WalkRecord.fromJson(Map<String, dynamic> json) => WalkRecord(
        dateKey: json['dateKey'] as String,
        steps: json['steps'] as int,
        distanceMeters: (json['distanceMeters'] as num).toDouble(),
        calories: (json['calories'] as num).toDouble(),
      );
}

class BadgeItem {
  final String title;
  final int targetSteps;
  final bool unlocked;

  const BadgeItem({
    required this.title,
    required this.targetSteps,
    required this.unlocked,
  });
}

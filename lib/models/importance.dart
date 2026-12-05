/// How important a task is, 1 (low) to 5 (critical). Set by the user.
/// It is one input to the priority score (see logic/priority_score.dart).
class Importance {
  static const min = 1;
  static const max = 5;
  static const normal = 3;

  /// Tasks at this level or above are never suggested for dropping.
  static const protectedFrom = 4;

  static const labels = {1: 'Low', 2: 'Minor', 3: 'Normal', 4: 'High', 5: 'Critical'};

  static String label(int i) => labels[i.clamp(min, max)]!;

  static int clampValue(int i) => i.clamp(min, max);

  /// Old saved tasks used high / medium / low.
  static int fromLegacyPriority(String? name) => switch (name) {
        'high' => 5,
        'low' => 1,
        _ => 3,
      };
}

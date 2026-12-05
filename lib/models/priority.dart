/// How important a task is. The order matters: low < medium < high.
enum Priority {
  low,
  medium,
  high;

  String get label => switch (this) {
        Priority.low => 'Low',
        Priority.medium => 'Medium',
        Priority.high => 'High',
      };

  /// Numeric weight used by sorting and the "what to drop" suggestions.
  int get weight => index + 1;

  static Priority fromName(String? name) =>
      Priority.values.firstWhere((p) => p.name == name, orElse: () => Priority.medium);
}

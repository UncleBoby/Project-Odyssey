import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_settings.dart';
import '../models/routine_block.dart';
import '../models/task.dart';

/// Everything the app saves on the phone.
class AppData {
  final List<Task> tasks;
  final List<RoutineBlock> routines;
  final AppSettings settings;

  const AppData({
    this.tasks = const [],
    this.routines = const [],
    this.settings = const AppSettings(),
  });
}

/// Where data is stored. The rest of the app only talks to this interface,
/// so the storage can be swapped (e.g. for SQLite or a cloud backend)
/// without touching logic or UI.
abstract class Repository {
  Future<AppData> load();
  Future<void> saveTasks(List<Task> tasks);
  Future<void> saveRoutines(List<RoutineBlock> routines);
  Future<void> saveSettings(AppSettings settings);
}

/// Stores data as JSON in Android SharedPreferences.
/// Simple and dependable for a personal task list (hundreds of tasks).
class SharedPrefsRepository implements Repository {
  static const _tasksKey = 'tasks_v1';
  static const _routinesKey = 'routines_v1';
  static const _settingsKey = 'settings_v1';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  @override
  Future<AppData> load() async {
    final p = await _prefs;
    List<dynamic> list(String key) {
      final raw = p.getString(key);
      return raw == null ? const [] : jsonDecode(raw) as List<dynamic>;
    }

    final settingsRaw = p.getString(_settingsKey);
    return AppData(
      tasks: list(_tasksKey).map((e) => Task.fromJson(e as Map<String, dynamic>)).toList(),
      routines: list(_routinesKey)
          .map((e) => RoutineBlock.fromJson(e as Map<String, dynamic>))
          .toList(),
      settings: AppSettings.fromJson(
          settingsRaw == null ? null : jsonDecode(settingsRaw) as Map<String, dynamic>),
    );
  }

  @override
  Future<void> saveTasks(List<Task> tasks) async =>
      (await _prefs).setString(_tasksKey, jsonEncode(tasks.map((t) => t.toJson()).toList()));

  @override
  Future<void> saveRoutines(List<RoutineBlock> routines) async => (await _prefs)
      .setString(_routinesKey, jsonEncode(routines.map((r) => r.toJson()).toList()));

  @override
  Future<void> saveSettings(AppSettings settings) async =>
      (await _prefs).setString(_settingsKey, jsonEncode(settings.toJson()));
}

/// Keeps data in memory only. Used by tests.
class InMemoryRepository implements Repository {
  AppData data;
  InMemoryRepository([this.data = const AppData()]);

  @override
  Future<AppData> load() async => data;

  @override
  Future<void> saveTasks(List<Task> tasks) async =>
      data = AppData(tasks: List.of(tasks), routines: data.routines, settings: data.settings);

  @override
  Future<void> saveRoutines(List<RoutineBlock> routines) async =>
      data = AppData(tasks: data.tasks, routines: List.of(routines), settings: data.settings);

  @override
  Future<void> saveSettings(AppSettings settings) async =>
      data = AppData(tasks: data.tasks, routines: data.routines, settings: settings);
}

import 'dart:async';
import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:pedometer/pedometer.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/walk_record.dart';

class TrackerService {
  static const _recordsKey = 'walk_records_v1';
  static const _goalKey = 'daily_step_goal_v1';

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  StreamSubscription<StepCount>? _stepSub;
  StreamSubscription<Position>? _gpsSub;
  Position? _lastPosition;
  int? _baselineSensorSteps;
  bool _goalNotifiedToday = false;

  Future<void> initNotifications() async {
    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings();
    const settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );
    await _notifications.initialize(settings);
  }

  Future<void> showGoalNotification(int steps, int goal) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'walking_goal_channel',
        'Walking Goal Alerts',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );
    await _notifications.show(
      1001,
      'Goal Reached!',
      'You walked $steps steps today (Goal: $goal).',
      details,
    );
  }

  String todayKey(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '${dt.year}-$m-$d';
  }

  double estimateCalories(int steps, double weightKg) {
    return steps * 0.045 * (weightKg / 70.0);
  }

  Future<int> loadDailyGoal() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_goalKey) ?? 8000;
  }

  Future<void> saveDailyGoal(int goal) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_goalKey, goal);
  }

  Future> loadRecords() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_recordsKey);
    if (raw == null) return {};
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map(
      (k, v) => MapEntry(k, WalkRecord.fromJson(v as Map<String, dynamic>)),
    );
  }

  Future<void> saveRecords(Map<String, WalkRecord> records) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded =
        jsonEncode(records.map((k, v) => MapEntry(k, v.toJson())));
    await prefs.setString(_recordsKey, encoded);
  }

  List<BadgeItem> evaluateBadges(int maxSteps) {
    const milestones = [
      ('Starter Walker', 2000),
      ('Daily Strider', 5000),
      ('Goal Crusher', 8000),
      ('Ten-K Explorer', 10000),
    ];
    return milestones
        .map((m) => BadgeItem(
              title: m.$1,
              targetSteps: m.$2,
              unlocked: maxSteps >= m.$2,
            ))
        .toList();
  }

  Future<void> startTracking({
    required double weightKg,
    required int dailyGoal,
    required void Function(WalkRecord updatedToday, Position? currentPos) onUpdate,
  }) async {
    await stopTracking();
    _goalNotifiedToday = false;

    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      await Geolocator.requestPermission();
    }

    _stepSub = Pedometer.stepCountStream.listen((StepCount event) async {
      _baselineSensorSteps ??= event.steps;
      final deltaSteps =
          (event.steps - _baselineSensorSteps!).clamp(0, 1000000);

      final records = await loadRecords();
      final key = todayKey(DateTime.now());
      final prev = records[key] ??
          WalkRecord(dateKey: key, steps: 0, distanceMeters: 0, calories: 0);

      final newSteps = prev.steps + deltaSteps;
      _baselineSensorSteps = event.steps;
      final stepDistance = deltaSteps * 0.76;
      final newDistance = prev.distanceMeters + stepDistance;
      final newCalories = estimateCalories(newSteps, weightKg);

      final updated = prev.copyWith(
        steps: newSteps,
        distanceMeters: newDistance,
        calories: newCalories,
      );
      records[key] = updated;
      await saveRecords(records);

      if (!_goalNotifiedToday && newSteps >= dailyGoal) {
        _goalNotifiedToday = true;
        await showGoalNotification(newSteps, dailyGoal);
      }

      onUpdate(updated, _lastPosition);
    });

    _gpsSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
      ),
    ).listen((Position pos) async {
      double gpsDelta = 0;
      if (_lastPosition != null) {
        gpsDelta = Geolocator.distanceBetween(
          _lastPosition!.latitude,
          _lastPosition!.longitude,
          pos.latitude,
          pos.longitude,
        );
      }
      _lastPosition = pos;

      final records = await loadRecords();
      final key = todayKey(DateTime.now());
      final prev = records[key] ??
          WalkRecord(dateKey: key, steps: 0, distanceMeters: 0, calories: 0);
      final updated = prev.copyWith(
        distanceMeters: prev.distanceMeters + gpsDelta,
      );
      records[key] = updated;
      await saveRecords(records);
      onUpdate(updated, pos);
    });
  }

  Future<void> stopTracking() async {
    await _stepSub?.cancel();
    await _gpsSub?.cancel();
    _stepSub = null;
    _gpsSub = null;
    _lastPosition = null;
    _baselineSensorSteps = null;
  }
}

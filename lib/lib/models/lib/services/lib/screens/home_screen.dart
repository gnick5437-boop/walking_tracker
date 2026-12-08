import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../models/walk_record.dart';
import '../services/tracker_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TrackerService _service = TrackerService();
  Map<String, WalkRecord> _records = {};
  int _dailyGoal = 8000;
  bool _isTracking = false;
  Position? _position;
  String _period = 'Daily';

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await _service.initNotifications();
    final goal = await _service.loadDailyGoal();
    final recs = await _service.loadRecords();
    setState(() {
      _dailyGoal = goal;
      _records = recs;
    });
  }

  Future<void> _toggleTracking() async {
    if (_isTracking) {
      await _service.stopTracking();
      setState(() => _isTracking = false);
      return;
    }
    setState(() => _isTracking = true);
    await _service.startTracking(
      weightKg: 65,
      dailyGoal: _dailyGoal,
      onUpdate: (todayRec, pos) {
        setState(() {
          _records[todayRec.dateKey] = todayRec;
          _position = pos;
        });
      },
    );
  }

  Future<void> _editGoalDialog() async {
    final controller = TextEditingController(text: _dailyGoal.toString());
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Set Daily Step Goal'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(suffixText: 'steps'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = int.tryParse(controller.text.trim());
              if (parsed != null && parsed > 0) {
                Navigator.pop(ctx, parsed);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != null) {
      await _service.saveDailyGoal(result);
      setState(() => _dailyGoal = result);
    }
  }

  List<BarChartGroupData> _buildChartGroups() {
    final now = DateTime.now();
    final count = _period == 'Daily'
        ? 7
        : _period == 'Weekly'
            ? 4
            : 6;

    return List.generate(count, (i) {
      double value = 0;
      if (_period == 'Daily') {
        final day = now.subtract(Duration(days: count - 1 - i));
        value = (_records[_service.todayKey(day)]?.steps ?? 0).toDouble();
      } else if (_period == 'Weekly') {
        for (int d = 0; d < 7; d++) {
          final day = now.subtract(Duration(days: (count - 1 - i) * 7 + d));
          value += (_records[_service.todayKey(day)]?.steps ?? 0).toDouble();
        }
      } else {
        final monthDate = DateTime(now.year, now.month - (count - 1 - i), 1);
        for (final r in _records.values) {
          final parts = r.dateKey.split('-');
          if (parts.length == 3) {
            final y = int.tryParse(parts[0]);
            final m = int.tryParse(parts[1]);
            if (y == monthDate.year && m == monthDate.month) {
              value += r.steps.toDouble();
            }
          }
        }
      }

      return BarChartGroupData(
        x: i,
        barRods: [
          BarChartRodData(
            toY: value,
            width: 16,
            borderRadius: BorderRadius.circular(4),
          ),
        ],
      );
    });
  }

  @override
  void dispose() {
    _service.stopTracking();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final todayKey = _service.todayKey(DateTime.now());
    final today = _records[todayKey] ??
        WalkRecord(dateKey: todayKey, steps: 0, distanceMeters: 0, calories: 0);
    final progress = (today.steps / _dailyGoal).clamp(0.0, 1.0);
    final maxRecordedSteps = _records.values.fold<int>(
      today.steps,
      (best, item) => item.steps > best ? item.steps : best,
    );
    final badges = _service.evaluateBadges(maxRecordedSteps);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Walking Tracker'),
        actions: [
          IconButton(
            onPressed: _editGoalDialog,
            icon: const Icon(Icons.flag_outlined),
            tooltip: 'Set Goal',
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Today: ${today.steps} / $_dailyGoal steps',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: progress),
                  const SizedBox(height: 12),
                  Text(
                    'Distance: ${today.distanceMeters.toStringAsFixed(0)} m '
                    '(${today.distanceKm.toStringAsFixed(2)} km)',
                  ),
                  Text('Calories: ${today.calories.toStringAsFixed(1)} kcal'),
                  Text(
                    _position == null
                        ? 'GPS Route: Waiting for location...'
                        : 'GPS Route: ${_position!.latitude.toStringAsFixed(5)}, '
                            '${_position!.longitude.toStringAsFixed(5)}',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Daily', label: Text('Daily')),
              ButtonSegment(value: 'Weekly', label: Text('Weekly')),
              ButtonSegment(value: 'Monthly', label: Text('Monthly')),
            ],
            selected: {_period},
            onSelectionChanged: (s) => setState(() => _period = s.first),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 200,
            child: BarChart(
              BarChartData(
                barGroups: _buildChartGroups(),
                borderData: FlBorderData(show: false),
                titlesData: const FlTitlesData(
                  topTitles:
                      AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles:
                      AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Achievement Badges',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: badges
                .map((b) => Chip(
                      avatar: Icon(
                        b.unlocked ? Icons.emoji_events : Icons.lock_outline,
                        size: 18,
                      ),
                      label: Text('${b.title} (${b.targetSteps})'),
                    ))
                .toList(),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _toggleTracking,
            icon: Icon(_isTracking ? Icons.stop : Icons.play_arrow),
            label: Text(_isTracking ? 'Stop Walking' : 'Start Walking'),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:vibration/vibration.dart';
import 'package:flutter/material.dart';

import 'battery_monitor.dart';
import 'battery_warning_presenter.dart';
import 'shared_prefs_usage_storage.dart';

void main() {
  runApp(const SmartAssistiveApp());
}

const navy = Color(0xFF102A43);
const teal = Color(0xFF176B87);
const background = Color(0xFFF4F7FA);
const muted = Color(0xFF718096);

class SmartAssistiveApp extends StatelessWidget {
  const SmartAssistiveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Smart Assistive Device',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: background,
        colorScheme: ColorScheme.fromSeed(
          seedColor: teal,
          surface: Colors.white,
        ),
        fontFamily: 'Arial',
      ),
      home: const HomeScreen(),
    );
  }
}

class AlertRecord {
  final int distance;
  final String risk;
  final DateTime time;

  AlertRecord({required this.distance, required this.risk, required this.time});
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool soundEnabled = true;
  bool vibrationEnabled = true;

  int distance = 250;
  int battery = 86;
  int selectedPage = 0;
  int readingIndex = 0;

  String historyFilter = 'ALL';

  final List<int> readings = [250, 220, 180, 150, 90, 70, 120, 180, 230, 280];

  final List<AlertRecord> alertHistory = [];

  Timer? timer;
  String previousRisk = 'SAFE';

  final BatteryMonitor batteryMonitor = BatteryMonitor(
    SharedPrefsUsageStorage(),
  );
  final BatteryWarningPresenter batteryWarningPresenter =
      BatteryWarningPresenter();
  int tripTicks = 0;

  @override
  void initState() {
    super.initState();

    batteryMonitor.init().then((_) {
      if (mounted) setState(() {});
    });

    timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) return;

      setState(() {
        distance = readings[readingIndex];
        readingIndex = (readingIndex + 1) % readings.length;

        final currentRisk = risk;

        if (currentRisk != previousRisk && currentRisk != 'SAFE') {
          alertHistory.insert(
            0,
            AlertRecord(
              distance: distance,
              risk: currentRisk,
              time: DateTime.now(),
            ),
          );
          if (vibrationEnabled && currentRisk != 'UNRELIABLE') {
            Vibration.vibrate(duration: 500);
          }
        }

        previousRisk = currentRisk;

        if (batteryMonitor.isTripActive) {
          tripTicks++;
          if (tripTicks % 10 == 0 && battery > 0) battery--;
        }
      });
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  String get risk {
    if (distance < 0) return 'UNRELIABLE';
    if (distance < 50) return 'CRITICAL';
    if (distance < 100) return 'DANGER';
    if (distance < 200) return 'WARNING';
    return 'SAFE';
  }

  Color get riskColor {
    if (risk == 'UNRELIABLE') return Colors.grey;
    if (risk == 'CRITICAL') return const Color(0xFF8B0000);
    if (risk == 'DANGER') return const Color(0xFFDC4545);
    if (risk == 'WARNING') return const Color(0xFFE99A32);
    return const Color(0xFF239B75);
  }

  Color colorForRisk(String value) {
    if (value == 'UNRELIABLE') return Colors.grey;
    if (value == 'CRITICAL') return const Color(0xFF8B0000);
    if (value == 'DANGER') return const Color(0xFFDC4545);
    if (value == 'WARNING') return const Color(0xFFE99A32);
    return const Color(0xFF239B75);
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  String formatTime(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    final day = time.day.toString().padLeft(2, '0');
    final month = time.month.toString().padLeft(2, '0');

    return '$day/$month/${time.year}  $hour:$minute';
  }

  Widget panel({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE9EEF3)),
        boxShadow: [
          BoxShadow(
            color: navy.withOpacity(0.035),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget sectionHeader(String title, {String? subtitle}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: navy,
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle, style: const TextStyle(color: muted, fontSize: 13)),
          ],
        ],
      ),
    );
  }

  Widget metricCard({
    required String title,
    required String value,
    required String description,
    required IconData icon,
    required Color color,
  }) {
    return panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withOpacity(0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 23),
          ),
          const SizedBox(height: 17),
          Text(title, style: const TextStyle(color: muted, fontSize: 13)),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 24,
              color: navy,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(description, style: const TextStyle(color: muted, fontSize: 12)),
        ],
      ),
    );
  }

  Widget settingTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      secondary: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFEAF3F6),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: teal),
      ),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w600, color: navy),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 12, color: muted),
      ),
      value: value,
      activeColor: teal,
      onChanged: onChanged,
    );
  }

  Widget buildHeader() {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: navy,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(
            Icons.accessibility_new,
            color: Colors.white,
            size: 27,
          ),
        ),
        const SizedBox(width: 13),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'SMART ASSISTIVE',
                style: TextStyle(
                  color: navy,
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                  letterSpacing: 1,
                ),
              ),
              Text(
                'Intelligent Mobility Monitoring',
                style: TextStyle(color: muted, fontSize: 12),
              ),
            ],
          ),
        ),
        const Icon(Icons.notifications_none, color: navy, size: 26),
      ],
    );
  }

  Widget buildDemoBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF3F6),
        borderRadius: BorderRadius.circular(13),
      ),
      child: const Row(
        children: [
          Icon(Icons.info_outline, color: teal),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'DEMO MODE  •  Simulated data is active',
              style: TextStyle(
                color: teal,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildDistanceCard() {
    return panel(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Row(
            children: [
              Icon(Icons.radar, color: teal, size: 22),
              SizedBox(width: 9),
              Text(
                'Obstacle Detection',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: navy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
          Text(
            '$distance',
            style: const TextStyle(
              fontSize: 62,
              fontWeight: FontWeight.bold,
              color: navy,
            ),
          ),
          const Text(
            'CENTIMETERS',
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 2,
              color: muted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 24),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 15),
            decoration: BoxDecoration(
              color: riskColor.withOpacity(0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.circle, size: 10, color: riskColor),
                const SizedBox(width: 9),
                Text(
                  risk,
                  style: TextStyle(
                    color: riskColor,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 13),
          const Text(
            'Simulated sensor readings',
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget buildConnectionCard() {
    return panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.bluetooth, color: teal, size: 25),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Device Connection',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: navy,
                    fontSize: 16,
                  ),
                ),
              ),
              Text(
                'Offline',
                style: TextStyle(
                  color: Colors.red,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () {
                showMessage('Bluetooth integration is not implemented yet.');
              },
              icon: const Icon(Icons.bluetooth_searching),
              label: const Text('Connect Device'),
              style: FilledButton.styleFrom(
                backgroundColor: teal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> toggleTrip() async {
    if (batteryMonitor.isTripActive) {
      final saved = await batteryMonitor.endTrip(battery, DateTime.now());
      if (!mounted) return;
      setState(() {});
      showMessage(
        saved
            ? 'Trip saved.'
            : 'Trip not saved (shorter than 5 minutes or no battery used).',
      );
      return;
    }

    final result = batteryMonitor.checkBeforeTrip(battery);
    setState(() {
      tripTicks = 0;
      batteryMonitor.startTrip(battery, DateTime.now());
    });
    await batteryWarningPresenter.present(
      context,
      result,
      soundEnabled: soundEnabled,
      vibrationEnabled: vibrationEnabled,
    );
  }

  Future<void> loadSampleHistory() async {
    final now = DateTime.now();
    final samples = List.generate(5, (i) {
      final start = now.subtract(Duration(days: 5 - i, hours: 2));
      return TripRecord(
        startTime: start,
        endTime: start.add(Duration(minutes: 35 + i * 5)),
        startBattery: 100,
        endBattery: 70 - (i % 3 - 1),
      );
    });
    await batteryMonitor.storage.save([...batteryMonitor.trips, ...samples]);
    await batteryMonitor.init();
    if (!mounted) return;
    setState(() {});
    showMessage('Sample trip history loaded.');
  }

  Widget buildBatteryDemoCard() {
    final average = batteryMonitor.averageUsagePercent;
    final tripActive = batteryMonitor.isTripActive;

    return panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.battery_std, color: teal, size: 22),
              SizedBox(width: 9),
              Text(
                'Battery Demo',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: navy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            average == null
                ? 'Average usage per trip: Not enough trips yet'
                : 'Average usage per trip: ${average.round()}%',
            style: const TextStyle(color: muted, fontSize: 13),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: toggleTrip,
              icon: Icon(tripActive ? Icons.stop : Icons.play_arrow),
              label: Text(tripActive ? 'End trip' : 'Start trip'),
              style: FilledButton.styleFrom(
                backgroundColor: tripActive ? const Color(0xFFDC4545) : teal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: loadSampleHistory,
                child: const Text('Load sample history'),
              ),
              for (final level in [100, 20, 8])
                OutlinedButton(
                  onPressed: () => setState(() => battery = level),
                  child: Text('$level%'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget buildDashboard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Dashboard',
          style: TextStyle(
            color: navy,
            fontSize: 29,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Monitor your device and safety status.',
          style: TextStyle(color: muted, fontSize: 14),
        ),
        const SizedBox(height: 25),
        buildDemoBanner(),
        const SizedBox(height: 25),
        sectionHeader('Device Overview'),
        buildConnectionCard(),
        const SizedBox(height: 20),
        sectionHeader('Live Monitoring'),
        buildDistanceCard(),
        const SizedBox(height: 15),
        Row(
          children: [
            Expanded(
              child: metricCard(
                title: 'Risk Level',
                value: risk,
                description: 'Safety assessment',
                icon: Icons.shield_outlined,
                color: riskColor,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: metricCard(
                title: 'Battery',
                value: '$battery%',
                description: 'Simulated level',
                icon: Icons.battery_charging_full,
                color: Colors.green,
              ),
            ),
          ],
        ),
        const SizedBox(height: 15),
        buildBatteryDemoCard(),
        const SizedBox(height: 28),
      ],
    );
  }

  Widget buildHistoryPage() {
    final filteredHistory = historyFilter == 'ALL'
        ? alertHistory
        : alertHistory.where((item) => item.risk == historyFilter).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Alert History',
          style: TextStyle(
            color: navy,
            fontSize: 29,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Review previous safety alerts.',
          style: TextStyle(color: muted, fontSize: 14),
        ),
        const SizedBox(height: 25),

        Row(
          children: [
            Expanded(
              child: metricCard(
                title: 'Total Alerts',
                value: '${alertHistory.length}',
                description: 'Recorded alerts',
                icon: Icons.notifications_active_outlined,
                color: teal,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: metricCard(
                title: 'Danger Alerts',
                value:
                    '${alertHistory.where((e) => e.risk == 'DANGER' || e.risk == 'CRITICAL').length}',
                description: 'High risk events',
                icon: Icons.warning_amber_rounded,
                color: const Color(0xFFDC4545),
              ),
            ),
          ],
        ),

        const SizedBox(height: 25),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            sectionHeader('Recent Alerts'),
            TextButton.icon(
              onPressed: alertHistory.isEmpty
                  ? null
                  : () {
                      setState(() {
                        alertHistory.clear();
                      });
                      showMessage('Alert history cleared.');
                    },
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Clear'),
            ),
          ],
        ),

        Wrap(
          spacing: 8,
          children: ['ALL', 'WARNING', 'DANGER', 'CRITICAL', 'UNRELIABLE'].map((
            filter,
          ) {
            final selected = historyFilter == filter;

            return ChoiceChip(
              label: Text(filter),
              selected: selected,
              selectedColor: const Color(0xFFDCEEF2),
              labelStyle: TextStyle(
                color: selected ? teal : muted,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
              onSelected: (_) {
                setState(() {
                  historyFilter = filter;
                });
              },
            );
          }).toList(),
        ),

        const SizedBox(height: 18),

        if (filteredHistory.isEmpty)
          panel(
            child: const Column(
              children: [
                Icon(Icons.notifications_off_outlined, size: 45, color: muted),
                SizedBox(height: 12),
                Text(
                  'No alerts found',
                  style: TextStyle(
                    color: navy,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'New warnings will appear here automatically.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ],
            ),
          )
        else
          ...filteredHistory.map((alert) {
            final color = colorForRisk(alert.risk);

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: panel(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.10),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        alert.risk == 'DANGER'
                            ? Icons.warning_rounded
                            : Icons.error_outline,
                        color: color,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            alert.risk,
                            style: TextStyle(
                              color: color,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Obstacle detected at ${alert.distance} cm',
                            style: const TextStyle(color: navy, fontSize: 12),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            formatTime(alert.time),
                            style: const TextStyle(color: muted, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: color),
                  ],
                ),
              ),
            );
          }),

        const SizedBox(height: 20),
      ],
    );
  }

  Widget buildSettingsPage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Settings',
          style: TextStyle(
            color: navy,
            fontSize: 29,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Customize your warning preferences.',
          style: TextStyle(color: muted, fontSize: 14),
        ),
        const SizedBox(height: 25),

        sectionHeader(
          'Alert Preferences',
          subtitle: 'Manage sound and vibration alerts.',
        ),
        panel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              settingTile(
                icon: Icons.volume_up_outlined,
                title: 'Sound Alert',
                subtitle: 'Audible buzzer warning',
                value: soundEnabled,
                onChanged: (value) {
                  setState(() => soundEnabled = value);
                },
              ),
              const Divider(height: 1, indent: 65, endIndent: 15),
              settingTile(
                icon: Icons.vibration,
                title: 'Vibration Alert',
                subtitle: 'Haptic warning system',
                value: vibrationEnabled,
                onChanged: (value) {
                  setState(() => vibrationEnabled = value);
                },
              ),
            ],
          ),
        ),

        const SizedBox(height: 25),
        sectionHeader('About Device'),
        panel(
          child: const Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.accessibility_new, color: teal),
                title: Text(
                  'Smart Assistive Device',
                  style: TextStyle(color: navy, fontWeight: FontWeight.bold),
                ),
                subtitle: Text('Assistive Technology Project'),
              ),
              Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.info_outline, color: teal),
                title: Text('Application Version'),
                subtitle: Text('Version 1.0.0 - Demo'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 25),
      ],
    );
  }

  Widget getCurrentPage() {
    switch (selectedPage) {
      case 1:
        return buildHistoryPage();
      case 2:
        return buildSettingsPage();
      default:
        return buildDashboard();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth > 750;

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: wide ? 36 : 20,
                vertical: 22,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      buildHeader(),
                      const SizedBox(height: 32),
                      getCurrentPage(),
                      const SizedBox(height: 15),
                      const Center(
                        child: Column(
                          children: [
                            Text(
                              'SMART ASSISTIVE DEVICE',
                              style: TextStyle(
                                color: navy,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.3,
                                fontSize: 11,
                              ),
                            ),
                            SizedBox(height: 5),
                            Text(
                              'Assistive Technology Project',
                              style: TextStyle(color: muted, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedPage,
        onDestinationSelected: (index) {
          setState(() {
            selectedPage = index;
          });
        },
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFDCEEF2),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.history),
            selectedIcon: Icon(Icons.history),
            label: 'History',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

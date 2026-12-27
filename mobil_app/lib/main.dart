import 'package:flutter/foundation.dart';

import 'dart:typed_data';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import 'dart:async';

import 'package:vibration/vibration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'battery_monitor.dart';
import 'battery_percent.dart';
import 'battery_smoother.dart';
import 'battery_warning_presenter.dart';
import 'shared_prefs_usage_storage.dart';
import 'simulated_battery.dart';

void main() {
  runApp(const SmartAssistiveApp());
}

const navy = Color(0xFF102A43);
const teal = Color(0xFF176B87);
const background = Color(0xFFF4F7FA);
const muted = Color(0xFF718096);

class SmartAssistiveApp extends StatelessWidget {
  const SmartAssistiveApp({
    super.key,
    this.useSimulatedBattery = kUseSimulatedBattery,
  });

  final bool useSimulatedBattery;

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
      home: HomeScreen(useSimulatedBattery: useSimulatedBattery),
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
  const HomeScreen({
    super.key,
    this.useSimulatedBattery = kUseSimulatedBattery,
  });

  final bool useSimulatedBattery;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool soundEnabled = true;
  bool vibrationEnabled = true;

  final FlutterTts obstacleTts = FlutterTts();

  int distance = -1;
  int battery = -1;
  int selectedPage = 0;

  String historyFilter = 'ALL';

  final List<AlertRecord> alertHistory = [];

  Timer? timer;
  String previousRisk = 'SAFE';

  final BatteryMonitor batteryMonitor = BatteryMonitor(
    SharedPrefsUsageStorage(),
  );
  final BatteryWarningPresenter batteryWarningPresenter =
      BatteryWarningPresenter();

  @override
  void initState() {
    super.initState();
    _initializeObstacleTts();

    batteryMonitor.init().then((_) {
      if (mounted) setState(() {});
    });

    if (widget.useSimulatedBattery) {
      simulatedBatteryStorage.load().then((value) {
        if (mounted) setState(() => simulatedBattery = value);
      });
    }
  }

  BluetoothDevice? device;
  StreamSubscription<List<int>>? packets;
  StreamSubscription<BluetoothConnectionState>? link;
  bool connecting = false;
  bool online = false;
  String risk = 'UNRELIABLE';
  String motion = 'No telemetry';
  String voltage = '--';
  bool batteryEstimated = false;
  final BatterySmoother batterySmoother = BatterySmoother();
  final Stopwatch clock = Stopwatch()..start();

  final SimulatedBatteryStorage simulatedBatteryStorage =
      SimulatedBatteryStorage();
  Timer? simulatedBatteryTimer;
  SimulatedBattery? simulatedBattery;

  int get shownBattery =>
      widget.useSimulatedBattery ? simulatedBattery?.percent ?? -1 : battery;

  void startSimulatedBattery() {
    var ticks = 0;
    simulatedBatteryTimer?.cancel();
    simulatedBatteryTimer = Timer.periodic(kSimulatedBatteryTick, (t) {
      final time = kSimulatedBatteryTick * (t.tick - ticks);
      ticks = t.tick;
      final value = simulatedBattery;
      if (value == null) return;
      if (value.addConnectedTime(time)) {
        setState(() {});
        simulatedBatteryStorage.save(value, lastDrop: DateTime.now());
      } else if (value.connectedTime.inSeconds %
              kSimulatedBatterySaveInterval.inSeconds ==
          0) {
        simulatedBatteryStorage.save(value);
      }
    });
  }

  void stopSimulatedBattery() {
    if (simulatedBatteryTimer == null) return;
    simulatedBatteryTimer?.cancel();
    simulatedBatteryTimer = null;
    final value = simulatedBattery;
    if (value != null) simulatedBatteryStorage.save(value);
  }

  void disconnect() {
    stopSimulatedBattery();
    batterySmoother.reset();
    timer?.cancel();
    packets?.cancel();
    link?.cancel();
    // Fails when Bluetooth is off; the link is already gone in that case.
    device?.disconnect().catchError((_) {});
    device = null;
    if (!mounted) return;
    setState(() {
      online = connecting = false;
      risk = previousRisk = 'UNRELIABLE';
      motion = 'No telemetry';
      voltage = '--';
      batteryEstimated = false;
      distance = battery = -1;
    });
  }

  Future<void> connect() async {
    setState(() => connecting = true);
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final grants = await [
          Permission.bluetoothScan,
          Permission.bluetoothConnect,
        ].request();
        if (!grants.values.every((s) => s.isGranted)) {
          throw Exception('Bluetooth permissions required');
        }
      }
      final service = Guid('a3250001-9412-4972-b05a-0b78292e4b19');
      final id = Guid('a3250002-9412-4972-b05a-0b78292e4b19');
      await FlutterBluePlus.startScan(
        withServices: [service],
        timeout: const Duration(seconds: 8),
      );
      final results = await FlutterBluePlus.scanResults
          .firstWhere((r) => r.isNotEmpty)
          .timeout(const Duration(seconds: 9));
      await FlutterBluePlus.stopScan();
      if (!mounted) return;
      final peer = results.first.device;
      device = peer;
      await peer.connect(timeout: const Duration(seconds: 10));
      if (!mounted || device != peer) {
        await peer.disconnect();
        return;
      }
      final services = await peer.discoverServices();
      if (!mounted || device != peer) return;
      final chr = services
          .firstWhere((s) => s.uuid == service)
          .characteristics
          .firstWhere((c) => c.uuid == id);
      link = peer.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) disconnect();
      });
      packets = chr.onValueReceived.listen(
        receive,
        onError: (_) => disconnect(),
      );
      timer = Timer(const Duration(seconds: 5), disconnect);
      await chr.setNotifyValue(true);
    } catch (e) {
      if (!mounted) return;
      disconnect();
      showMessage('BLE connection failed: $e');
    }
  }

  Future<void> _initializeObstacleTts() async {
    try {
      await obstacleTts.setLanguage('en-US');
      await obstacleTts.setSpeechRate(0.48);
      await obstacleTts.setPitch(1.0);
      await obstacleTts.setVolume(1.0);
      await obstacleTts.awaitSpeakCompletion(true);
    } catch (e) {
      debugPrint('Could not initialize obstacle speech: $e');
    }
  }

  Future<void> _speakObstacleWarning(String level, int distanceCm) async {
    if (!soundEnabled || !mounted || distanceCm < 0) return;

    String message;
    switch (level) {
      case 'WARNING':
        message = 'Warning. Obstacle ahead. $distanceCm centimeters.';
        break;
      case 'DANGER':
        message = 'Danger. Obstacle close. $distanceCm centimeters.';
        break;
      case 'CRITICAL':
        message =
            'Critical. Stop. Obstacle very close. $distanceCm centimeters.';
        break;
      default:
        return;
    }

    try {
      await obstacleTts.stop();
      if (!mounted || !soundEnabled) return;
      await obstacleTts.speak(message);
    } catch (e) {
      debugPrint('Could not speak obstacle warning: $e');
    }
  }

  void receive(List<int> bytes) {
    const levels = ['SAFE', 'WARNING', 'DANGER', 'CRITICAL', 'UNRELIABLE'];
    if (!mounted ||
        bytes.length != 16 ||
        bytes[0] != 1 ||
        bytes[1] >= levels.length)
      return;
    final data = ByteData.sublistView(Uint8List.fromList(bytes));
    int word(int i) => data.getUint16(i, Endian.little);
    final mm = word(4), tilt = word(6);
    if ((mm == 65535) != (bytes[1] == 4) ||
        (mm != 65535 && (mm < 20 || mm > 4000)))
      return;
    timer?.cancel();
    timer = Timer(const Duration(seconds: 2), disconnect);
    if (widget.useSimulatedBattery && !online) startSimulatedBattery();
    final nextDistance = mm == 65535 ? -1 : (mm / 10).round();
    final nextRisk = levels[bytes[1]];
    final riskChanged = nextRisk != previousRisk;

    setState(() {
      connecting = false;
      online = true;
      distance = nextDistance;
      risk = nextRisk;
      final reading = readBattery(data);
      batterySmoother.add(word(8), clock.elapsed);
      final mv = batterySmoother.millivolts;
      // 255 means the firmware sends no percent, so estimate it from voltage.
      battery = bytes[3] == 255 ? batterySmoother.percent : reading.percent;
      batteryEstimated = bytes[3] == 255 && battery >= 0;
      voltage = mv == null ? '--' : '${(mv / 1000).toStringAsFixed(2)} V';
      motion = bytes[2] & 1 != 0
          ? 'FALL DETECTED'
          : tilt == 65535
          ? 'Motion unavailable'
          : 'Tilt ${tilt / 10}°';
      if (riskChanged &&
          distance >= 0 &&
          risk != 'SAFE' &&
          risk != 'UNRELIABLE') {
        alertHistory.insert(
          0,
          AlertRecord(distance: distance, risk: risk, time: DateTime.now()),
        );
        if (vibrationEnabled) Vibration.vibrate(duration: 500);
      }
      previousRisk = risk;
    });

    // Speak only when the firmware-reported risk level changes, not on every BLE packet.
    if (riskChanged &&
        nextDistance >= 0 &&
        nextRisk != 'SAFE' &&
        nextRisk != 'UNRELIABLE') {
      _speakObstacleWarning(nextRisk, nextDistance);
    }
  }

  @override
  void dispose() {
    stopSimulatedBattery();
    timer?.cancel();
    packets?.cancel();
    link?.cancel();
    device?.disconnect();
    obstacleTts.stop();
    super.dispose();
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
      // List tiles draw their ink on the nearest Material.
      child: Material(type: MaterialType.transparency, child: child),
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
          Semantics(
            label: distance < 0
                ? 'Obstacle distance unavailable'
                : 'Obstacle distance $distance centimeters',
            child: ExcludeSemantics(
              child: Text(
                distance < 0 ? '--' : '$distance',
                style: const TextStyle(
                  fontSize: 62,
                  fontWeight: FontWeight.bold,
                  color: navy,
                ),
              ),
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
            'Filtered distance',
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
          Row(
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
                online ? 'Online' : 'Offline',
                style: TextStyle(
                  color: online ? const Color(0xFF239B75) : Colors.red,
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
              onPressed: connecting
                  ? null
                  : online
                  ? disconnect
                  : connect,
              icon: const Icon(Icons.bluetooth_searching),
              label: Text(
                online
                    ? 'Disconnect'
                    : connecting
                    ? 'Connecting...'
                    : 'Connect Device',
              ),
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
    if (shownBattery < 0) return;
    if (batteryMonitor.isTripActive) {
      final saved = await batteryMonitor.endTrip(shownBattery, DateTime.now());
      if (!mounted) return;
      setState(() {});
      showMessage(
        saved
            ? 'Trip saved.'
            : 'Trip not saved (shorter than 5 minutes or no battery used).',
      );
      return;
    }

    final result = batteryMonitor.checkBeforeTrip(
      shownBattery,
      estimated: !widget.useSimulatedBattery && batteryEstimated,
    );
    setState(() {
      batteryMonitor.startTrip(shownBattery, DateTime.now());
    });
    await batteryWarningPresenter.present(
      context,
      result,
      soundEnabled: soundEnabled,
      vibrationEnabled: vibrationEnabled,
    );
  }

  Widget buildBatteryCard() {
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
                'Trip battery',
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
            'Average usage: ${average.round()}% per trip',
            style: const TextStyle(color: muted, fontSize: 13),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: shownBattery < 0 ? null : toggleTrip,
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
        Text(motion),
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
                value: widget.useSimulatedBattery
                    ? batteryLabel(shownBattery, estimated: false)
                    : batteryLabel(battery, estimated: batteryEstimated),
                description: widget.useSimulatedBattery
                    ? ''
                    : voltage == '--'
                    ? 'Voltage unavailable'
                    : voltage,
                icon: Icons.battery_charging_full,
                color: Colors.green,
              ),
            ),
          ],
        ),
        const SizedBox(height: 15),
        buildBatteryCard(),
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
                subtitle: 'Voice warning and audible alerts',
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
                subtitle: Text('Version 1.0.0'),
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

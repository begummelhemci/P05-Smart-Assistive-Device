import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:vibration/vibration.dart';

import 'battery_monitor.dart';

/// Shows a battery warning to the user: speech, vibration and a dialog.
class BatteryWarningPresenter {
  final FlutterTts _tts = FlutterTts();

  Future<void> present(
    BuildContext context,
    BatteryCheckResult result, {
    required bool soundEnabled,
    required bool vibrationEnabled,
  }) async {
    if (result.level == BatteryWarningLevel.none) return;
    final critical = result.level == BatteryWarningLevel.critical;

    if (vibrationEnabled) {
      if (critical) {
        Vibration.vibrate(pattern: [0, 800, 300, 800, 300, 800]);
      } else {
        Vibration.vibrate(duration: 500);
      }
    }

    if (soundEnabled) {
      try {
        await _tts.setLanguage('en-US');
        await _tts.speak(result.message);
      } catch (_) {
        // Speech is optional; the dialog still shows the message.
      }
    }

    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          critical ? Icons.battery_alert : Icons.battery_3_bar,
          color: critical ? const Color(0xFF8B0000) : const Color(0xFFE99A32),
        ),
        title: Text(critical ? 'Critical Battery' : 'Low Battery'),
        content: Text(result.message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

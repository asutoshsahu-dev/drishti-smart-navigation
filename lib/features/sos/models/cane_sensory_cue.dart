import '../../../shared/models/remote_command.dart';
import '../../../shared/models/sos_event.dart';

/// Defines tactile vibration patterns on smart cane handle
enum CaneVibrationMode {
  continuousDistress, // Stage 1 & 2: Continuous urgent alert
  shortShort, // Stage 3: Acknowledged (··)
  shortShortLong, // Stage 4: Responding (··—)
  longLong, // Stage 5: Resolved (——)
}

/// Defines acoustic buzzer tunes on smart cane piezo sounder
enum CaneBuzzerTune {
  emergencySiren, // Continuous alternating alarm frequency
  doubleChirp, // Rising double confirmation tone (880Hz -> 1046Hz)
  tripleAlertCadence, // 2 short beeps + 1 sustained note (beep · beep · beeeep)
  resolutionChime, // Descending pleasant chord (High -> Mid -> Low)
}

/// Multi-sensory cue delivered to the physical smart cane and blind user app
class CaneSensoryCue {
  final SosStatus status;
  final String stageTitle;
  final CaneVibrationMode vibrationMode;
  final String vibrationLabel;
  final String vibrationPatternSymbol; // e.g. "··", "··—", "——"
  final List<int> vibrationPatternMs; // e.g. [0, 180, 120, 180]
  final List<int> vibrationIntensities; // e.g. [0, 255, 0, 255]
  final CaneBuzzerTune buzzerTune;
  final String buzzerLabel;
  final String buzzerNotes; // e.g. "880Hz → 1046Hz"
  final String spokenAnnouncement;
  final CommandType commandType;

  const CaneSensoryCue({
    required this.status,
    required this.stageTitle,
    required this.vibrationMode,
    required this.vibrationLabel,
    required this.vibrationPatternSymbol,
    required this.vibrationPatternMs,
    required this.vibrationIntensities,
    required this.buzzerTune,
    required this.buzzerLabel,
    required this.buzzerNotes,
    required this.spokenAnnouncement,
    required this.commandType,
  });

  /// Total number of tactile pulses in the pattern
  int get pulseCount {
    switch (vibrationMode) {
      case CaneVibrationMode.shortShort:
        return 2;
      case CaneVibrationMode.shortShortLong:
        return 3;
      case CaneVibrationMode.longLong:
        return 2;
      case CaneVibrationMode.continuousDistress:
        return 4;
    }
  }

  static CaneSensoryCue forStatus(SosStatus status) {
    switch (status) {
      case SosStatus.acknowledged:
        return const CaneSensoryCue(
          status: SosStatus.acknowledged,
          stageTitle: '3. Acknowledged',
          vibrationMode: CaneVibrationMode.shortShort,
          vibrationLabel: 'Short • Short',
          vibrationPatternSymbol: '··',
          vibrationPatternMs: [0, 180, 120, 180],
          vibrationIntensities: [0, 255, 0, 255],
          buzzerTune: CaneBuzzerTune.doubleChirp,
          buzzerLabel: 'Double Confirmation Chirp',
          buzzerNotes: 'Rising two-tone pitch (880 Hz → 1046 Hz)',
          spokenAnnouncement:
              'Guardian acknowledged your emergency. Help is on the way.',
          commandType: CommandType.guardianAcknowledged,
        );
      case SosStatus.responding:
        return const CaneSensoryCue(
          status: SosStatus.responding,
          stageTitle: '4. Responding',
          vibrationMode: CaneVibrationMode.shortShortLong,
          vibrationLabel: 'Short • Short • Long',
          vibrationPatternSymbol: '··—',
          vibrationPatternMs: [0, 180, 120, 180, 120, 700],
          vibrationIntensities: [0, 255, 0, 255, 0, 255],
          buzzerTune: CaneBuzzerTune.tripleAlertCadence,
          buzzerLabel: 'Triple Melodic Alert',
          buzzerNotes: 'Two quick chirps + sustained beacon (Beep-Beep-BEEEEEP)',
          spokenAnnouncement:
              'Guardian is responding and moving to your location right now.',
          commandType: CommandType.guardianResponding,
        );
      case SosStatus.resolved:
      case SosStatus.closed:
        return const CaneSensoryCue(
          status: SosStatus.resolved,
          stageTitle: '5. Resolved',
          vibrationMode: CaneVibrationMode.longLong,
          vibrationLabel: 'Long • Long',
          vibrationPatternSymbol: '——',
          vibrationPatternMs: [0, 600, 250, 800],
          vibrationIntensities: [0, 200, 0, 200],
          buzzerTune: CaneBuzzerTune.resolutionChime,
          buzzerLabel: 'Peaceful Resolution Chime',
          buzzerNotes: 'Descending calming melody (High → Mid → Low)',
          spokenAnnouncement:
              'Emergency resolved. Smart cane normal navigation resumed.',
          commandType: CommandType.emergencyResolved,
        );
      case SosStatus.triggered:
      case SosStatus.alertSent:
        return const CaneSensoryCue(
          status: SosStatus.triggered,
          stageTitle: '1. Triggered',
          vibrationMode: CaneVibrationMode.continuousDistress,
          vibrationLabel: 'Continuous Alarm Pulse',
          vibrationPatternSymbol: '⚡⚡⚡',
          vibrationPatternMs: [0, 800, 400, 800, 400, 1200],
          vibrationIntensities: [0, 255, 0, 255, 0, 255],
          buzzerTune: CaneBuzzerTune.emergencySiren,
          buzzerLabel: 'Urgent Piezo Siren',
          buzzerNotes: 'High-power 95dB distress siren sweep',
          spokenAnnouncement:
              'Distress SOS triggered. Notifying your guardian immediately.',
          commandType: CommandType.findMyCane,
        );
    }
  }
}

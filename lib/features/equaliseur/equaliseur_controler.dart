import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Courbe en dB sur 5 points (graves → aigus). Elle est étirée sur le nombre
/// de bandes réel de l'appareil (souvent 5, parfois 6 à 10).
class EqPreset {
  const EqPreset(this.name, this.curve);
  final String name;
  final List<double> curve;
}

const eqPresets = <EqPreset>[
  EqPreset('Flat', [0, 0, 0, 0, 0]),
  EqPreset('Bass boost', [6, 4, 0, 0, 0]),
  EqPreset('Treble boost', [0, 0, 0, 4, 6]),
  EqPreset('Vocal', [-2, 0, 4, 3, 0]),
  EqPreset('Rock', [5, 3, -2, 3, 5]),
  EqPreset('Pop', [-1, 3, 5, 3, -1]),
  EqPreset('Jazz', [3, 1, -1, 2, 4]),
  EqPreset('Classical', [3, 2, 0, 2, 3]),
  EqPreset('Electronic', [5, 3, 0, 3, 5]),
  EqPreset('Hip-hop', [6, 4, 0, 1, 3]),
];

const kCustomPreset = 'Custom';

/// Égaliseur global de l'application.
///
/// IMPORTANT : [pipeline] doit être donné à l'AudioPlayer À LA CRÉATION :
///   AudioPlayer(audioPipeline: EqualizerController.instance.pipeline)
class EqualizerController extends ChangeNotifier {
  EqualizerController._();
  static final EqualizerController instance = EqualizerController._();

  final AndroidEqualizer equalizer = AndroidEqualizer();
  final AndroidLoudnessEnhancer loudness = AndroidLoudnessEnhancer();

  /// Les effets audio n'existent que sur Android.
  bool get supported => !kIsWeb && Platform.isAndroid;

  late final AudioPipeline pipeline = AudioPipeline(
    androidAudioEffects: supported ? [equalizer, loudness] : const [],
  );

  bool _enabled = true; // activé par défaut : Flat ne change rien au son
  double _boost = 0; // 0..1 (renfort de volume)
  String _preset = 'Flat';
  bool _restored = false;
  SharedPreferences? _prefs;
  AndroidEqualizerParameters? _params;

  bool get enabled => _enabled;
  double get boost => _boost;
  String get preset => _preset;

  // ------------------------------------------------------------ Démarrage

  /// À appeler une fois au lancement de l'app (voir le guide).
  Future<void> restore() async {
    if (_restored || !supported) return;
    _restored = true;
    try {
      final prefs = _prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool('eq_enabled') ?? true;
      _boost = prefs.getDouble('eq_boost') ?? 0;
      _preset = prefs.getString('eq_preset') ?? 'Flat';
      notifyListeners();

      await equalizer.setEnabled(_enabled);
      await loudness.setTargetGain(_boost);
      await loudness.setEnabled(_boost > 0);

      // Les bandes ne sont accessibles qu'une fois un morceau chargé :
      // on attend en arrière-plan sans bloquer le démarrage.
      unawaited(_restoreBands(prefs.getStringList('eq_gains')));
    } catch (e, s) {
      debugPrint('Equalizer restore failed: $e\n$s');
    }
  }

  Future<void> _restoreBands(List<String>? saved) async {
    try {
      final params = _params = await equalizer.parameters;
      if (saved == null || saved.length != params.bands.length) return;
      for (var i = 0; i < saved.length; i++) {
        final gain = double.tryParse(saved[i]);
        if (gain == null) continue;
        await params.bands[i].setGain(_clamp(params, gain));
      }
    } catch (e, s) {
      debugPrint('Equalizer bands restore failed: $e\n$s');
    }
  }

  double _clamp(AndroidEqualizerParameters p, double gain) =>
      gain.clamp(p.minDecibels, p.maxDecibels).toDouble();

  // ---------------------------------------------------------------- Actions

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    notifyListeners();
    try {
      await equalizer.setEnabled(value);
    } catch (e, s) {
      debugPrint('Equalizer enable failed: $e\n$s');
    }
    await save();
  }

  Future<void> setBoost(double value) async {
    _boost = value;
    notifyListeners();
    try {
      await loudness.setTargetGain(value);
      await loudness.setEnabled(value > 0);
    } catch (e, s) {
      debugPrint('Loudness boost failed: $e\n$s');
    }
  }

  Future<void> setBandGain(AndroidEqualizerBand band, double gain) async {
    if (_preset != kCustomPreset) {
      _preset = kCustomPreset;
      notifyListeners();
    }
    await band.setGain(gain);
  }

  Future<void> applyPreset(String name) async {
    final preset = eqPresets.firstWhere((p) => p.name == name);
    final params = _params = await equalizer.parameters;
    final count = params.bands.length;
    for (var i = 0; i < count; i++) {
      final t = count == 1 ? 0.0 : i / (count - 1);
      await params.bands[i].setGain(_clamp(params, _sample(preset.curve, t)));
    }
    _preset = name;
    notifyListeners();
    await save();
  }

  Future<void> reset() async {
    await setBoost(0);
    await applyPreset('Flat');
  }

  double _sample(List<double> curve, double t) {
    final position = t * (curve.length - 1);
    final low = position.floor();
    final high = math.min(low + 1, curve.length - 1);
    return curve[low] + (curve[high] - curve[low]) * (position - low);
  }

  /// Sauvegarde l'état (appelé à la fin d'un geste sur un curseur).
  Future<void> save() async {
    try {
      final prefs = _prefs ??= await SharedPreferences.getInstance();
      await prefs.setBool('eq_enabled', _enabled);
      await prefs.setDouble('eq_boost', _boost);
      await prefs.setString('eq_preset', _preset);
      final params = _params;
      if (params != null) {
        await prefs.setStringList('eq_gains', [
          for (final band in params.bands) band.gain.toString(),
        ]);
      }
    } catch (e, s) {
      debugPrint('Equalizer save failed: $e\n$s');
    }
  }
}
import 'dart:async';

import 'package:aura/features/equaliseur/equaliseur_controler.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../app/theme/aura_theme.dart';

String _frequency(double hz) {
  if (hz >= 1000) {
    final k = hz / 1000;
    return '${k.toStringAsFixed(k >= 10 ? 0 : 1)}k';
  }
  return hz.round().toString();
}

String _gainLabel(double gain) {
  final rounded = gain.round();
  return rounded > 0 ? '+$rounded' : '$rounded';
}

class EqualizerScreen extends StatefulWidget {
  const EqualizerScreen({super.key});

  @override
  State<EqualizerScreen> createState() => _EqualizerScreenState();
}

class _EqualizerScreenState extends State<EqualizerScreen> {
  final _eq = EqualizerController.instance;

  Future<AndroidEqualizerParameters>? _params;

  @override
  void initState() {
    super.initState();
    if (_eq.supported) {
      unawaited(_eq.restore()); // sans effet s'il a déjà été fait au démarrage
      _params = _load();
    }
  }

  // Ne se termine qu'une fois un morceau chargé dans le lecteur.
  Future<AndroidEqualizerParameters> _load() =>
      _eq.equalizer.parameters.timeout(const Duration(seconds: 5));

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final tonal = IconButton.styleFrom(
      backgroundColor: palette.overlay.withValues(alpha: 0.06),
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: ListenableBuilder(
              listenable: _eq,
              builder: (context, _) => ListView(
                padding: EdgeInsets.fromLTRB(wide ? 40 : 24, 20, wide ? 40 : 24, 40),
                children: [
                  // ---------------------------------------------- En-tête
                  Row(
                    children: [
                      if (Navigator.of(context).canPop()) ...[
                        IconButton.filledTonal(
                          tooltip: 'Back',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_back_rounded),
                          style: tonal,
                        ),
                        const SizedBox(width: 14),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'YOUR SOUND',
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: AuraColors.highlight,
                                    letterSpacing: 2,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Equalizer',
                              style: Theme.of(context).textTheme.headlineLarge
                                  ?.copyWith(fontSize: wide ? 46 : 40),
                            ),
                          ],
                        ),
                      ),
                      if (_eq.supported)
                        Switch(
                          value: _eq.enabled,
                          onChanged: _eq.setEnabled,
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  if (!_eq.supported)
                    _InfoCard(
                      palette: palette,
                      icon: Icons.info_outline_rounded,
                      text: 'The equalizer is only available on Android.',
                    )
                  else ...[
                    // ---------------------------------------------- Presets
                    Text(
                      'Presets',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final preset in eqPresets) ...[
                            ChoiceChip(
                              label: Text(preset.name),
                              selected: _eq.preset == preset.name,
                              onSelected: (_) => _eq.applyPreset(preset.name),
                            ),
                            const SizedBox(width: 8),
                          ],
                          ChoiceChip(
                            label: const Text(kCustomPreset),
                            selected: _eq.preset == kCustomPreset,
                            onSelected: null,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),

                    // ---------------------------------------------- Bandes
                    _Panel(
                      palette: palette,
                      child: FutureBuilder<AndroidEqualizerParameters>(
                        future: _params,
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            final timedOut = snapshot.error is TimeoutException;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _InfoCard(
                                  palette: palette,
                                  icon: Icons.error_outline_rounded,
                                  text: timedOut
                                      ? 'The equalizer is not ready yet. Start a song first. If a song is already playing, this device may not expose an equalizer to apps.'
                                      : 'The equalizer is not available on this device.\n${snapshot.error}',
                                  boxed: false,
                                ),
                                Padding(
                                  padding: const EdgeInsets.only(left: 6),
                                  child: OutlinedButton.icon(
                                    onPressed: () =>
                                        setState(() => _params = _load()),
                                    icon: const Icon(Icons.refresh_rounded),
                                    label: const Text('Try again'),
                                  ),
                                ),
                              ],
                            );
                          }
                          final params = snapshot.data;
                          if (params == null) {
                            return _InfoCard(
                              palette: palette,
                              icon: Icons.play_circle_outline_rounded,
                              text:
                                  'Start playing a song to unlock the equalizer.',
                              boxed: false,
                            );
                          }
                          return Opacity(
                            opacity: _eq.enabled ? 1 : 0.45,
                            child: IgnorePointer(
                              ignoring: !_eq.enabled,
                              child: Column(
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      for (final band in params.bands)
                                        Expanded(
                                          child: _BandSlider(
                                            band: band,
                                            min: params.minDecibels,
                                            max: params.maxDecibels,
                                            palette: palette,
                                            onChanged: (value) =>
                                                _eq.setBandGain(band, value),
                                            onChangeEnd: (_) => _eq.save(),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Gain in dB · frequency in Hz',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: palette.muted),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ---------------------------------------------- Renfort
                    _Panel(
                      palette: palette,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Volume boost',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                              Text(
                                _eq.boost == 0
                                    ? 'Off'
                                    : '${(_eq.boost * 100).round()} %',
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: AuraColors.highlight),
                              ),
                            ],
                          ),
                          Slider(
                            value: _eq.boost.clamp(0.0, 1.0).toDouble(),
                            onChanged: _eq.setBoost,
                            onChangeEnd: (_) => _eq.save(),
                          ),
                          Text(
                            'Makes quiet tracks louder. A high boost can distort the sound.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: palette.muted, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _eq.reset,
                        icon: const Icon(Icons.restart_alt_rounded),
                        label: const Text('Reset'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.palette, required this.child});
  final AuraPalette palette;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(14, 18, 14, 16),
    decoration: BoxDecoration(
      color: palette.raisedSurface,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: palette.border),
    ),
    child: child,
  );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.palette,
    required this.icon,
    required this.text,
    this.boxed = true,
  });
  final AuraPalette palette;
  final IconData icon;
  final String text;
  final bool boxed;

  @override
  Widget build(BuildContext context) {
    final content = Row(
      children: [
        Icon(icon, color: AuraColors.highlight),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: palette.muted, height: 1.4),
          ),
        ),
      ],
    );
    if (!boxed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 6),
        child: content,
      );
    }
    return _Panel(palette: palette, child: content);
  }
}

/// Un curseur vertical pour une bande de fréquence.
class _BandSlider extends StatelessWidget {
  const _BandSlider({
    required this.band,
    required this.min,
    required this.max,
    required this.palette,
    required this.onChanged,
    required this.onChangeEnd,
  });
  final AndroidEqualizerBand band;
  final double min;
  final double max;
  final AuraPalette palette;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  Widget build(BuildContext context) => StreamBuilder<double>(
    stream: band.gainStream,
    builder: (context, snapshot) {
      final gain = (snapshot.data ?? 0).clamp(min, max).toDouble();
      return Column(
        children: [
          Text(
            _gainLabel(gain),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: gain == 0 ? palette.muted : AuraColors.highlight,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(
            height: 210,
            child: RotatedBox(
              quarterTurns: 3,
              child: Slider(
                value: gain,
                min: min,
                max: max,
                onChanged: onChanged,
                onChangeEnd: onChangeEnd,
              ),
            ),
          ),
          Text(
            _frequency(band.centerFrequency),
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: palette.muted),
          ),
        ],
      );
    },
  );
}
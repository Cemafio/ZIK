import 'package:flutter/material.dart';

@immutable
class AuraAccentPreset {
  const AuraAccentPreset({
    required this.id,
    required this.name,
    required this.accent,
    required this.highlight,
    required this.blue,
  });

  final String id;
  final String name;
  final Color accent;
  final Color highlight;
  final Color blue;
}

abstract final class AuraAccents {
  static const all = <AuraAccentPreset>[
    AuraAccentPreset(
      id: 'violet',
      name: 'Violet',
      accent: Color(0xFFA970FF),
      highlight: Color(0xFFD4A6FF),
      blue: Color(0xFF5B8CFF),
    ),
    AuraAccentPreset(
      id: 'ocean',
      name: 'Ocean',
      accent: Color(0xFF448AFF),
      highlight: Color(0xFF9CCBFF),
      blue: Color(0xFF55D6E8),
    ),
    AuraAccentPreset(
      id: 'mint',
      name: 'Mint',
      accent: Color(0xFF22B995),
      highlight: Color(0xFF8DE8CA),
      blue: Color(0xFF64D8E8),
    ),
    AuraAccentPreset(
      id: 'rose',
      name: 'Rose',
      accent: Color.fromARGB(255, 255, 3, 3),
      highlight: Color.fromARGB(255, 255, 0, 47),
      blue: Color.fromARGB(255, 255, 0, 0),
    ),
    AuraAccentPreset(
      id: 'amber',
      name: 'Amber',
      accent: Color(0xFFE5A52E),
      highlight: Color(0xFFFFD987),
      blue: Color(0xFFF07854),
    ),
    AuraAccentPreset(
      id: 'ice',
      name: 'Ice',
      accent: Color(0xFF36BFD1),
      highlight: Color(0xFF9AF0F2),
      blue: Color(0xFF668DFF),
    ),
  ];

  static AuraAccentPreset fromId(String? id) =>
      all.firstWhere((preset) => preset.id == id, orElse: () => all.first);
}

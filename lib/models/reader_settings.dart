import 'package:flutter/material.dart';

class ColorPreset {
  const ColorPreset(this.name, this.background, this.text);
  final String name;
  final Color background;
  final Color text;
}

const colorPresets = [
  ColorPreset('Beyaz', Color(0xFFFFFFFF), Color(0xFF111111)),
  ColorPreset('Krem', Color(0xFFFAF3E0), Color(0xFF2B2B2B)),
  ColorPreset('Açık sarı', Color(0xFFFFF9C4), Color(0xFF1A237E)),
  ColorPreset('Açık mavi', Color(0xFFE3F2FD), Color(0xFF0D1B2A)),
  ColorPreset('Koyu', Color(0xFF1E1E1E), Color(0xFFE8E8E8)),
];

/// Font dosyası projeye eklenmediyse Flutter varsayılan fonta döner (hata vermez).
const Map<String, String?> fontChoices = {
  'Varsayılan': null,
  'OpenDyslexic': 'OpenDyslexic',
  'Lexend': 'Lexend',
  'Serif': 'serif',
  'Monospace': 'monospace',
};

class ReaderSettings extends ChangeNotifier {
  String fontName = 'Varsayılan';
  double fontSize = 26;
  double letterSpacing = 1;
  double wordSpacing = 10;
  double lineHeight = 1.8;
  int presetIndex = 1;
  bool showLine = true;
  bool focusMode = false;

  ColorPreset get preset => colorPresets[presetIndex];

  TextStyle get textStyle => TextStyle(
        fontFamily: fontChoices[fontName],
        fontSize: fontSize,
        letterSpacing: letterSpacing,
        height: lineHeight,
        color: preset.text,
      );

  void update(VoidCallback change) {
    change();
    notifyListeners();
  }
}
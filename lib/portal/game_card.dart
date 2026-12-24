import 'package:flutter/material.dart';
import 'game_logic.dart';

class GameSummaryCard extends StatelessWidget {
  final String childId;
  const GameSummaryCard({super.key, required this.childId});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<GameStats>(
      future: fetchStats(childId),
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox(height: 60);
        final s = snap.data!;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Motivasyon', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text('🔥 Güncel seri: ${s.streak} gün   •   En uzun seri: ${s.bestStreak} gün'),
              Text('📖 Biten okuma: ${s.sessions}   •   Toplam kelime: ${s.words}'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final b in s.badges)
                    Chip(
                      label: Text('${b.earned ? b.emoji : '🔒'} ${b.title}'),
                      backgroundColor: b.earned ? Colors.amber.shade100 : Colors.grey.shade200,
                    ),
                ],
              ),
            ]),
          ),
        );
      },
    );
  }
}
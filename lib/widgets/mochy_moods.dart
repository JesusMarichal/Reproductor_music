import 'package:flutter/material.dart';

import 'mochy_motion.dart';

class MoodChoice {
  const MoodChoice(this.title, this.query, this.colors, this.icon);

  final String title;
  final String query;
  final List<Color> colors;
  final IconData icon;
}

const mochyMoods = <MoodChoice>[
  MoodChoice('Chill', 'chill', [
    Color(0xFF334858),
    Color(0xFF34333D),
  ], Icons.spa_rounded),
  MoodChoice('Viaje', 'viaje', [
    Color(0xFF5D5736),
    Color(0xFF232A37),
  ], Icons.directions_car_rounded),
  MoodChoice('Energía', 'energia', [
    Color(0xFF665836),
    Color(0xFF282932),
  ], Icons.bolt_rounded),
  MoodChoice('Buen ánimo', 'feel good', [
    Color(0xFF31584B),
    Color(0xFF2D3036),
  ], Icons.wb_sunny_rounded),
  MoodChoice('Concentración', 'focus', [
    Color(0xFF4D5055),
    Color(0xFF2B2B34),
  ], Icons.center_focus_strong_rounded),
  MoodChoice('Gaming', 'gaming', [
    Color(0xFF545660),
    Color(0xFF2A2A37),
  ], Icons.sports_esports_rounded),
  MoodChoice('Fiesta', 'party', [
    Color(0xFF5E436C),
    Color(0xFF2E2840),
  ], Icons.celebration_rounded),
  MoodChoice('Romance', 'romance', [
    Color(0xFF673D48),
    Color(0xFF302731),
  ], Icons.favorite_rounded),
  MoodChoice('Tristeza', 'sad', [
    Color(0xFF48484B),
    Color(0xFF25262B),
  ], Icons.cloud_rounded),
  MoodChoice('Dormir', 'sleep', [
    Color(0xFF4C4166),
    Color(0xFF242638),
  ], Icons.bedtime_rounded),
];

class MochyMoods extends StatelessWidget {
  const MochyMoods({super.key, required this.onSelected});

  final ValueChanged<MoodChoice> onSelected;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    key: const ValueKey('moods'),
    slivers: [
      const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(24, 20, 24, 22),
          child: Text(
            'Estados de ánimo y momentos',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        sliver: SliverGrid.builder(
          itemCount: mochyMoods.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisExtent: 92,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
          ),
          itemBuilder: (context, index) {
            final mood = mochyMoods[index];
            return MochyReveal(
              order: index % 6,
              animate: true,
              child: MochyPress(
                onTap: () => onSelected(mood),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(17),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: mood.colors,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      Positioned(
                        right: -9,
                        bottom: -13,
                        child: Transform.rotate(
                          angle: -0.18,
                          child: Container(
                            width: 85,
                            height: 76,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(
                              mood.icon,
                              color: Colors.white70,
                              size: 38,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(15),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            mood.title,
                            maxLines: 2,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ],
  );
}

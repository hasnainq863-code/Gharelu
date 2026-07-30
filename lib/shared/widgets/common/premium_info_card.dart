import 'package:flutter/material.dart';

import '../../cards/glass_card.dart';
import 'info_tile.dart';

class PremiumInfoCard extends StatelessWidget {
  final String title;
  final String description;

  final List<InfoTile> tiles;

  const PremiumInfoCard({
    super.key,
    required this.title,
    required this.description,
    required this.tiles,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 32,
              height: 1.15,
              fontWeight: FontWeight.w700,
              color: Color(0xff0F172A),
            ),
          ),

          const SizedBox(height: 20),

          Text(
            description,
            style: const TextStyle(
              fontSize: 16,
              height: 1.65,
              color: Color(0xff64748B),
            ),
          ),

          const SizedBox(height: 20),

          Row(
            children: [
              for (int i = 0; i < tiles.length; i++) ...[
                tiles[i],

                if (i != tiles.length - 1) const SizedBox(width: 12),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

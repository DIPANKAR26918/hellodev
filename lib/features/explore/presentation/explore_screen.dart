import 'package:flutter/material.dart';

import '../../../shared/widgets/feature_empty_state.dart';

class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const FeatureEmptyState(
      eyebrow: 'Explore',
      title: 'Find your next collaborator.',
      description:
          'Discover developers, independent projects, and ideas worth learning from across the community.',
      icon: Icons.explore_outlined,
      statusTitle: 'Discovery is being prepared',
      statusDescription:
          'Builder profiles and project topics will make it easier to find the right people.',
    );
  }
}

import 'package:flutter/material.dart';

import '../../../shared/widgets/feature_empty_state.dart';

class FeedScreen extends StatelessWidget {
  const FeedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const FeatureEmptyState(
      eyebrow: 'The feed',
      title: 'Build in public.',
      description:
          'A home for progress updates, project notes, and useful conversations from builders you choose to follow.',
      icon: Icons.dynamic_feed_outlined,
      statusTitle: 'Your feed is ready to grow',
      statusDescription:
          'Follow builders and projects to see meaningful updates here.',
    );
  }
}

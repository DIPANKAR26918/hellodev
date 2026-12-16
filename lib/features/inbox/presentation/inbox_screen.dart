import 'package:flutter/material.dart';

import '../../../shared/widgets/feature_empty_state.dart';

class InboxScreen extends StatelessWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const FeatureEmptyState(
      eyebrow: 'Inbox',
      title: 'Good work starts conversations.',
      description:
          'Keep collaboration discussions and direct conversations connected to the people and projects that matter.',
      icon: Icons.chat_bubble_outline_rounded,
      statusTitle: 'No conversations yet',
      statusDescription:
          'Messaging and collaboration requests will appear here when those flows are introduced.',
    );
  }
}

import 'package:flutter/material.dart';

import '../../../shared/widgets/feature_empty_state.dart';

class CreateScreen extends StatelessWidget {
  const CreateScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const FeatureEmptyState(
      eyebrow: 'Create',
      title: 'Share the work in progress.',
      description:
          'Publish a build log, introduce a project, share a technical lesson, or ask the community a focused question.',
      icon: Icons.add_box_outlined,
      statusTitle: 'The post composer comes next',
      statusDescription:
          'The content model will support progress updates and project-first posts—not just empty status messages.',
    );
  }
}

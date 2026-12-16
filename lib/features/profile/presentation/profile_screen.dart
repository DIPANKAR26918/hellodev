import 'package:flutter/material.dart';

import '../../../shared/widgets/feature_empty_state.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const FeatureEmptyState(
      eyebrow: 'Profile',
      title: 'Give your work a home.',
      description:
          'Your profile will bring together your introduction, skills, projects, and the progress you share with the community.',
      icon: Icons.person_outline_rounded,
      statusTitle: 'Your builder profile is next',
      statusDescription:
          'Identity, project ownership, and profile visibility will be designed before social features are connected.',
    );
  }
}

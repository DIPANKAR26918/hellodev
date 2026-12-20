import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../social/presentation/social_widgets.dart';
import '../application/developer_tools_providers.dart';
import '../domain/developer_tools_models.dart';

class DeveloperDirectoryScreen extends ConsumerStatefulWidget {
  const DeveloperDirectoryScreen({this.projectId, super.key});

  final String? projectId;

  @override
  ConsumerState<DeveloperDirectoryScreen> createState() =>
      _DeveloperDirectoryScreenState();
}

class _DeveloperDirectoryScreenState
    extends ConsumerState<DeveloperDirectoryScreen> {
  static const _skillOptions = [
    'Flutter',
    'Dart',
    'React',
    'TypeScript',
    'JavaScript',
    'Node.js',
    'Python',
    'Java',
    'Kotlin',
    'Swift',
    'Rust',
    'Go',
    'Supabase',
    'Firebase',
    'PostgreSQL',
    'Machine Learning',
  ];
  static const _roleOptions = [
    'Frontend',
    'Backend',
    'Full-stack',
    'Mobile',
    'UI/UX',
    'DevOps',
    'AI/ML',
    'QA',
    'Product',
  ];

  final _search = TextEditingController();
  final Set<String> _skills = {};
  final Set<String> _roles = {};
  bool _verifiedOnly = false;
  String _availability = 'any';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isMatching = widget.projectId != null;
    final filters = DeveloperSearchFilters(
      query: _search.text,
      skills: _skills.toList()..sort(),
      roles: _roles.toList()..sort(),
      verifiedOnly: _verifiedOnly,
      availability: _availability,
    );
    final results = isMatching
        ? ref.watch(developerProjectMatchesProvider(widget.projectId!))
        : ref.watch(developerDirectorySearchProvider(filters));
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(isMatching ? 'Project collaborators' : 'Find developers'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: CustomScrollView(
            slivers: [
              if (!isMatching)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(17, 14, 17, 12),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Find the right people to build with.',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'Search by name, bio, language, framework, role and availability.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: 'Name, username or what they build',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _search.text.isEmpty
                                ? null
                                : IconButton(
                                    onPressed: () {
                                      _search.clear();
                                      setState(() {});
                                    },
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Technologies',
                          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: [
                            for (final skill in _skillOptions)
                              FilterChip(
                                label: Text(skill),
                                selected: _skills.contains(skill),
                                onSelected: (selected) => setState(() {
                                  selected ? _skills.add(skill) : _skills.remove(skill);
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Roles',
                          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: [
                            for (final role in _roleOptions)
                              FilterChip(
                                label: Text(role),
                                selected: _roles.contains(role),
                                onSelected: (selected) => setState(() {
                                  selected ? _roles.add(role) : _roles.remove(role);
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          runSpacing: 9,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            FilterChip(
                              avatar: const Icon(Icons.verified_rounded, size: 17),
                              label: const Text('Verified only'),
                              selected: _verifiedOnly,
                              onSelected: (value) => setState(() => _verifiedOnly = value),
                            ),
                            SizedBox(
                              width: 180,
                              child: DropdownButtonFormField<String>(
                                initialValue: _availability,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Availability',
                                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                ),
                                items: const [
                                  DropdownMenuItem(value: 'any', child: Text('Any availability')),
                                  DropdownMenuItem(value: 'open', child: Text('Open to work')),
                                  DropdownMenuItem(value: 'selective', child: Text('Selective')),
                                  DropdownMenuItem(value: 'unavailable', child: Text('Unavailable')),
                                ],
                                onChanged: (value) => setState(() => _availability = value ?? 'any'),
                              ),
                            ),
                          ],
                        ),
                        if (_skills.isNotEmpty || _roles.isNotEmpty || _verifiedOnly || _availability != 'any')
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () => setState(() {
                                _skills.clear();
                                _roles.clear();
                                _verifiedOnly = false;
                                _availability = 'any';
                              }),
                              child: const Text('Clear filters'),
                            ),
                          ),
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      'People are ranked using overlap between their listed skills and roles your project is seeking. Private profiles and blocked accounts are excluded.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
              results.when(
                loading: () => const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, stackTrace) => SliverFillRemaining(
                  hasScrollBody: false,
                  child: _DirectoryState(
                    icon: Icons.cloud_off_rounded,
                    title: 'Developer search is unavailable',
                    message: 'Check your connection and try again.',
                    action: () {
                      if (isMatching) {
                        ref.invalidate(developerProjectMatchesProvider(widget.projectId!));
                      } else {
                        ref.invalidate(developerDirectorySearchProvider(filters));
                      }
                    },
                  ),
                ),
                data: (developers) {
                  if (developers.isEmpty) {
                    return SliverFillRemaining(
                      hasScrollBody: false,
                      child: _DirectoryState(
                        icon: Icons.person_search_rounded,
                        title: isMatching ? 'No close matches yet' : 'No developers found',
                        message: isMatching
                            ? 'Try broadening the project roles or skills. Developers can also discover the project and request to join.'
                            : 'Try another search or remove one of the filters.',
                      ),
                    );
                  }
                  return SliverPadding(
                    padding: const EdgeInsets.fromLTRB(15, 2, 15, 28),
                    sliver: SliverList.separated(
                      itemCount: developers.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        color: colors.outlineVariant,
                      ),
                      itemBuilder: (context, index) => _DeveloperTile(
                        developer: developers[index],
                        showMatchScore: isMatching,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeveloperTile extends StatelessWidget {
  const _DeveloperTile({
    required this.developer,
    required this.showMatchScore,
  });

  final DeveloperDirectoryEntry developer;
  final bool showMatchScore;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => context.push(AppRoutes.publicProfilePath(developer.id)),
            customBorder: const CircleBorder(),
            child: AuthorAvatar(
              name: developer.displayName,
              imageUrl: developer.avatarUrl,
              radius: 26,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      developer.displayName,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (developer.isVerified)
                      Tooltip(
                        message: 'Verified developer',
                        child: Icon(Icons.verified_rounded, size: 16, color: colors.primary),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '@${developer.username} · ${_availabilityLabel(developer.availabilityStatus)}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                if (developer.bio.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    developer.bio,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 7),
                if (showMatchScore)
                  Text(
                    '${developer.matchScore} match points',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                if (developer.matchedSkills.isNotEmpty || developer.matchedRoles.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: [
                        for (final skill in developer.matchedSkills)
                          _MatchTag(label: skill),
                        for (final role in developer.matchedRoles)
                          _MatchTag(label: role),
                      ],
                    ),
                  )
                else if (developer.techStack.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: [
                        for (final skill in developer.techStack.take(5))
                          _MatchTag(label: skill),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 7),
          IconButton(
            tooltip: 'View developer profile',
            onPressed: () => context.push(AppRoutes.publicProfilePath(developer.id)),
            icon: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
          ),
        ],
      ),
    );
  }

  String _availabilityLabel(String value) => switch (value) {
    'open' => 'Open to work',
    'selective' => 'Selective',
    _ => 'Unavailable',
  };
}

class _MatchTag extends StatelessWidget {
  const _MatchTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colors.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _DirectoryState extends StatelessWidget {
  const _DirectoryState({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 36, color: colors.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          if (action != null) ...[
            const SizedBox(height: 10),
            TextButton(onPressed: action, child: const Text('Retry')),
          ],
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/build_providers.dart';
import '../data/build_repository.dart';
import '../domain/build_models.dart';

class ProjectUpdateCard extends StatelessWidget {
  const ProjectUpdateCard({required this.update, super.key});

  final ProjectUpdate update;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final type = switch (update.updateType) {
      'milestone' => 'MILESTONE',
      'release' => 'RELEASE',
      'blocker' => 'BLOCKER',
      _ => 'PROGRESS UPDATE',
    };
    final icon = switch (update.updateType) {
      'milestone' => Icons.flag_outlined,
      'release' => Icons.rocket_launch_outlined,
      'blocker' => Icons.warning_amber_rounded,
      _ => Icons.timeline_rounded,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: colors.primary),
              const SizedBox(width: 7),
              Text(
                type,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.75,
                ),
              ),
              const Spacer(),
              Text(
                _shortDate(update.createdAt),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            update.title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 5),
          Text(update.body, style: theme.textTheme.bodySmall?.copyWith(height: 1.5)),
          if (update.repositoryUrl != null || update.demoUrl != null) ...[
            const SizedBox(height: 8),
            if (update.repositoryUrl != null)
              SelectableText('Repository: ' + update.repositoryUrl!),
            if (update.demoUrl != null)
              SelectableText('Demo: ' + update.demoUrl!),
          ],
          const SizedBox(height: 9),
          _ProjectActivityAuthor(
            name: update.authorName,
            username: update.authorUsername,
            avatarUrl: update.authorAvatarUrl,
          ),
        ],
      ),
    );
  }
}

class ProjectDiscussionTile extends StatelessWidget {
  const ProjectDiscussionTile({required this.post, super.key});

  final ProjectDiscussionPost post;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ProjectActivityAuthor(
            name: post.authorName,
            username: post.authorUsername,
            avatarUrl: post.authorAvatarUrl,
          ),
          const SizedBox(height: 8),
          Text(post.body, style: const TextStyle(height: 1.5)),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              _shortDate(post.createdAt),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ProjectResourceTile extends StatelessWidget {
  const ProjectResourceTile({required this.resource, super.key});

  final ProjectResource resource;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final icon = switch (resource.resourceType) {
      'documentation' => Icons.description_outlined,
      'design' => Icons.design_services_outlined,
      'api' => Icons.api_rounded,
      'repository' => Icons.code_rounded,
      'demo' => Icons.rocket_launch_outlined,
      _ => Icons.link_rounded,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(icon, size: 19, color: colors.primary),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  resource.title,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  resource.url,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectActivityAuthor extends StatelessWidget {
  const _ProjectActivityAuthor({
    required this.name,
    required this.username,
    required this.avatarUrl,
  });

  final String name;
  final String username;
  final String? avatarUrl;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: colors.primaryContainer,
          foregroundImage: avatarUrl == null ? null : NetworkImage(avatarUrl!),
          child: avatarUrl == null
              ? Text(
                  name.isEmpty ? 'D' : name.characters.first.toUpperCase(),
                  style: const TextStyle(fontSize: 10),
                )
              : null,
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            name + '  @' + username,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class CreateProjectUpdateSheet extends ConsumerStatefulWidget {
  const CreateProjectUpdateSheet({required this.projectId, super.key});

  final String projectId;

  @override
  ConsumerState<CreateProjectUpdateSheet> createState() =>
      _CreateProjectUpdateSheetState();
}

class _CreateProjectUpdateSheetState
    extends ConsumerState<CreateProjectUpdateSheet> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _repository = TextEditingController();
  final _demo = TextEditingController();
  String _type = 'progress';
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _repository.dispose();
    _demo.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref.read(buildRepositoryProvider)?.addProjectUpdate(
        projectId: widget.projectId,
        updateType: _type,
        title: _title.text,
        body: _body.text,
        repositoryUrl: _repository.text,
        demoUrl: _demo.text,
      );
      ref.invalidate(builderProjectDetailProvider(widget.projectId));
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not publish this build update.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Post a build update',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'Record progress, a milestone, a release or a blocker for the team.',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Update type'),
                items: const [
                  DropdownMenuItem(value: 'progress', child: Text('Progress update')),
                  DropdownMenuItem(value: 'milestone', child: Text('Milestone')),
                  DropdownMenuItem(value: 'release', child: Text('Release')),
                  DropdownMenuItem(value: 'blocker', child: Text('Blocker')),
                ],
                onChanged: (value) => setState(() => _type = value ?? _type),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _title,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Headline'),
                validator: (value) => (value?.trim().length ?? 0) < 3
                    ? 'Use at least 3 characters.'
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _body,
                minLines: 3,
                maxLines: 6,
                maxLength: 3000,
                decoration: const InputDecoration(
                  labelText: 'What changed?',
                  alignLabelWithHint: true,
                ),
                validator: (value) => (value?.trim().length ?? 0) < 10
                    ? 'Add at least 10 characters.'
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _repository,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Repository URL (optional)'),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _demo,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Demo URL (optional)'),
              ),
              const SizedBox(height: 15),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Publish update'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AddProjectDiscussionSheet extends ConsumerStatefulWidget {
  const AddProjectDiscussionSheet({required this.projectId, super.key});

  final String projectId;

  @override
  ConsumerState<AddProjectDiscussionSheet> createState() =>
      _AddProjectDiscussionSheetState();
}

class _AddProjectDiscussionSheetState
    extends ConsumerState<AddProjectDiscussionSheet> {
  final _body = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_body.text.trim().length < 2) return;
    setState(() => _busy = true);
    try {
      await ref.read(buildRepositoryProvider)?.addProjectDiscussionPost(
        projectId: widget.projectId,
        body: _body.text,
      );
      ref.invalidate(builderProjectDetailProvider(widget.projectId));
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not post to the team discussion.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Team discussion',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _body,
            minLines: 3,
            maxLines: 6,
            maxLength: 2000,
            decoration: const InputDecoration(
              hintText: 'Ask a question, share an idea or discuss the next step…',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Post to discussion'),
          ),
        ],
      ),
    );
  }
}

class AddProjectResourceSheet extends ConsumerStatefulWidget {
  const AddProjectResourceSheet({required this.projectId, super.key});

  final String projectId;

  @override
  ConsumerState<AddProjectResourceSheet> createState() =>
      _AddProjectResourceSheetState();
}

class _AddProjectResourceSheetState
    extends ConsumerState<AddProjectResourceSheet> {
  final _title = TextEditingController();
  final _url = TextEditingController();
  String _type = 'documentation';
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final uri = Uri.tryParse(_url.text.trim());
    if (_title.text.trim().length < 2 ||
        uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add a title and a valid http(s) link.')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(buildRepositoryProvider)?.addProjectResource(
        projectId: widget.projectId,
        resourceType: _type,
        title: _title.text,
        url: _url.text,
      );
      ref.invalidate(builderProjectDetailProvider(widget.projectId));
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not add this resource.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Share a project resource',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _type,
            decoration: const InputDecoration(labelText: 'Resource type'),
            items: const [
              DropdownMenuItem(value: 'documentation', child: Text('Documentation')),
              DropdownMenuItem(value: 'design', child: Text('Design')),
              DropdownMenuItem(value: 'api', child: Text('API')),
              DropdownMenuItem(value: 'repository', child: Text('Repository')),
              DropdownMenuItem(value: 'demo', child: Text('Demo')),
              DropdownMenuItem(value: 'other', child: Text('Other')),
            ],
            onChanged: (value) => setState(() => _type = value ?? _type),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _title,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Resource title'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'URL (https://…)'),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Add resource'),
          ),
        ],
      ),
    );
  }
}

String _shortDate(DateTime date) =>
    date.day.toString().padLeft(2, '0') +
    '/' +
    date.month.toString().padLeft(2, '0') +
    '/' +
    date.year.toString();

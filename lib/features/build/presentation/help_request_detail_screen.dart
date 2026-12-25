import 'package:flutter/material.dart';

import '../../../app/layout/app_responsive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/build_providers.dart';
import '../domain/build_models.dart';

class HelpRequestDetailScreen extends ConsumerStatefulWidget {
  const HelpRequestDetailScreen({required this.requestId, super.key});

  final String requestId;

  @override
  ConsumerState<HelpRequestDetailScreen> createState() =>
      _HelpRequestDetailScreenState();
}

class _HelpRequestDetailScreenState
    extends ConsumerState<HelpRequestDetailScreen> {
  final _body = TextEditingController();
  final _code = TextEditingController();
  final _repositoryUrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _body.dispose();
    _code.dispose();
    _repositoryUrl.dispose();
    super.dispose();
  }

  Future<void> _submitResponse() async {
    if (_body.text.trim().length < 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Write a little more detail before posting.')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      await ref.read(buildRepositoryProvider)?.addHelpResponse(
        requestId: widget.requestId,
        body: _body.text,
        codeSnippet: _code.text,
        repositoryUrl: _repositoryUrl.text,
      );
      _body.clear();
      _code.clear();
      _repositoryUrl.clear();
      ref.invalidate(helpRequestDetailProvider(widget.requestId));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your solution could not be posted. Try again.')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _acceptSolution(String responseId) async {
    try {
      await ref.read(buildRepositoryProvider)?.acceptHelpResponse(responseId);
      ref.invalidate(helpRequestDetailProvider(widget.requestId));
      ref.invalidate(builderReputationProvider);
      ref.invalidate(builderLeaderboardProvider);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not accept this solution.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(helpRequestDetailProvider(widget.requestId));
    final userId = ref.watch(buildRepositoryProvider)?.currentUserId;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return Scaffold(
      appBar: AppBar(title: const Text('Help desk')),
      body: detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: TextButton.icon(
            onPressed: () => ref.invalidate(
              helpRequestDetailProvider(widget.requestId),
            ),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Could not open request. Try again.'),
          ),
        ),
        data: (detail) {
          final request = detail.request;
          final isOwner = request.authorId == userId;
          final isOpen = request.status == 'open' || request.status == 'in_progress';

          return Column(
            children: [
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async => ref.invalidate(
                    helpRequestDetailProvider(widget.requestId),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: AppResponsive.isDesktopWeb(context) ? 1120 : 760,
                      ),
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(18, 15, 18, 24),
                    children: [
                      Row(
                        children: [
                          _RequestTypePill(type: request.requestType),
                          const Spacer(),
                          _RequestStatusPill(status: request.status),
                        ],
                      ),
                      const SizedBox(height: 13),
                      Text(
                        request.title,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 9),
                      _AuthorLine(
                        name: request.authorName,
                        username: request.authorUsername,
                        avatarUrl: request.authorAvatarUrl,
                      ),
                      const SizedBox(height: 17),
                      Text(
                        request.description,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          height: 1.6,
                        ),
                      ),
                      if (request.techStack.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: [
                            for (final item in request.techStack)
                              Chip(
                                label: Text(item),
                                visualDensity: VisualDensity.compact,
                              ),
                          ],
                        ),
                      ],
                      if (request.codeSnippet.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _CodeBlock(code: request.codeSnippet),
                      ],
                      if (request.repositoryUrl != null) ...[
                        const SizedBox(height: 10),
                        SelectableText('Repository: ${request.repositoryUrl!}'),
                      ],
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Community responses',
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          Text(
                            detail.responses.length.toString(),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (detail.responses.isEmpty)
                        const _NoResponses()
                      else
                        for (final response in detail.responses)
                          _ResponseCard(
                            response: response,
                            canAccept: isOwner && isOpen && !response.isAccepted,
                            onAccept: () => _acceptSolution(response.id),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (isOpen)
                SafeArea(
                  top: false,
                  child: Container(
                    padding: EdgeInsets.fromLTRB(15, 12, 15, 12 + bottom),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      border: Border(
                        top: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextField(
                          controller: _body,
                          minLines: 2,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            hintText: 'Share a solution or useful direction…',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _code,
                          minLines: 1,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            hintText: 'Code snippet (optional)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _repositoryUrl,
                                keyboardType: TextInputType.url,
                                decoration: const InputDecoration(
                                  hintText: 'Repository / gist URL',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 9),
                            FilledButton(
                              onPressed: _submitting ? null : _submitResponse,
                              child: _submitting
                                  ? const SizedBox(
                                      width: 17,
                                      height: 17,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.send_rounded, size: 18),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )
              else
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(13),
                    child: Text(
                      'This request is resolved or closed. Thanks for helping the community.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ResponseCard extends StatelessWidget {
  const _ResponseCard({
    required this.response,
    required this.canAccept,
    required this.onAccept,
  });

  final HelpResponse response;
  final bool canAccept;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 11),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: response.isAccepted
            ? colors.primaryContainer.withValues(alpha: 0.42)
            : colors.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: response.isAccepted ? colors.primary.withValues(alpha: 0.35) : colors.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _AuthorLine(
                  name: response.authorName,
                  username: response.authorUsername,
                  avatarUrl: response.authorAvatarUrl,
                ),
              ),
              if (response.isAccepted)
                const Icon(Icons.verified_rounded, color: Colors.green, size: 19),
            ],
          ),
          if (response.isAccepted) ...[
            const SizedBox(height: 8),
            Text(
              'ACCEPTED SOLUTION',
              style: TextStyle(
                color: colors.primary,
                fontWeight: FontWeight.w900,
                fontSize: 10,
                letterSpacing: 0.8,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(response.body, style: const TextStyle(height: 1.5)),
          if (response.codeSnippet.isNotEmpty) ...[
            const SizedBox(height: 10),
            _CodeBlock(code: response.codeSnippet),
          ],
          if (response.repositoryUrl != null) ...[
            const SizedBox(height: 8),
            SelectableText('Reference: ${response.repositoryUrl!}'),
          ],
          if (canAccept) ...[
            const SizedBox(height: 11),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: onAccept,
                icon: const Icon(Icons.check_rounded, size: 17),
                label: const Text('Accept solution'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CodeBlock extends StatelessWidget {
  const _CodeBlock({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: SelectableText(
        code,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 12,
          height: 1.5,
        ),
      ),
    );
  }
}

class _AuthorLine extends StatelessWidget {
  const _AuthorLine({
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
          radius: 15,
          backgroundColor: colors.primaryContainer,
          foregroundImage: avatarUrl == null ? null : NetworkImage(avatarUrl!),
          child: avatarUrl == null
              ? Text(name.isEmpty ? 'D' : name.characters.first.toUpperCase())
              : null,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '$name  @$username',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

class _RequestTypePill extends StatelessWidget {
  const _RequestTypePill({required this.type});

  final String type;

  @override
  Widget build(BuildContext context) {
    final label = switch (type) {
      'debug' => 'DEBUG',
      'code_review' => 'CODE REVIEW',
      _ => 'QUESTION',
    };
    return Text(
      label,
      style: TextStyle(
        color: Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.w900,
        letterSpacing: 0.8,
        fontSize: 10,
      ),
    );
  }
}

class _RequestStatusPill extends StatelessWidget {
  const _RequestStatusPill({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: status == 'resolved'
            ? colors.primaryContainer
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.replaceAll('_', ' '),
        style: TextStyle(
          color: colors.onSurfaceVariant,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _NoResponses extends StatelessWidget {
  const _NoResponses();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Icon(
            Icons.forum_outlined,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            size: 30,
          ),
          const SizedBox(height: 8),
          const Text('Be the first developer to help.'),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../messaging/application/messaging_providers.dart';
import '../../messaging/domain/chat_models.dart';
import '../../social/application/social_providers.dart';
import '../../social/domain/social_models.dart';

class InboxScreen extends ConsumerWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conversations = ref.watch(conversationsProvider);
    final currentUserId = ref.watch(messagingRepositoryProvider)?.currentUserId;
    final colors = Theme.of(context).colorScheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(conversationsProvider);
            await ref.read(conversationsProvider.future);
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 24, 18, 16),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Messages',
                              style: Theme.of(context).textTheme.headlineMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.75,
                                  ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Build together, one conversation at a time.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () => _startConversation(context),
                        icon: const Icon(Icons.edit_square, size: 18),
                        label: const Text('New'),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: conversations.when(
                  loading: () => const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (error, stackTrace) => SliverFillRemaining(
                    hasScrollBody: false,
                    child: _InboxEmptyState(
                      title: 'Your inbox could not load.',
                      description: 'Check your connection and refresh.',
                      actionLabel: 'Retry',
                      onAction: () => ref.invalidate(conversationsProvider),
                    ),
                  ),
                  data: (items) {
                    if (items.isEmpty) {
                      return SliverFillRemaining(
                        hasScrollBody: false,
                        child: _InboxEmptyState(
                          title: 'Good work starts conversations.',
                          description:
                              'Message a developer directly or bring a few builders together in a group chat.',
                          actionLabel: 'Start a conversation',
                          onAction: () => _startConversation(context),
                        ),
                      );
                    }
                    return SliverList.separated(
                      itemCount: items.length,
                      separatorBuilder: (context, index) => Divider(
                        height: 1,
                        indent: 72,
                        color: colors.outlineVariant,
                      ),
                      itemBuilder: (context, index) =>
                          _ConversationTile(
                            conversation: items[index],
                            currentUserId: currentUserId,
                          ),
                    );
                  },
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _startConversation(BuildContext context) async {
    final conversationId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const _NewConversationSheet(),
    );
    if (conversationId == null || !context.mounted) return;
    context.push(AppRoutes.conversationPath(conversationId));
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    required this.currentUserId,
  });

  final ChatConversation conversation;
  final String? currentUserId;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final otherMembers = conversation.members.where(
      (member) => member.userId != currentUserId,
    );
    final avatarMember = otherMembers.isNotEmpty
        ? otherMembers.first
        : (conversation.members.isEmpty ? null : conversation.members.first);
    final avatar = avatarMember?.avatarUrl;
    final initial = conversation.title.trim().isEmpty
        ? 'H'
        : conversation.title.trim().substring(0, 1).toUpperCase();

    return InkWell(
      onTap: () => context.push(AppRoutes.conversationPath(conversation.id)),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 3),
        child: Row(
          children: [
            Stack(
              children: [
                CircleAvatar(
                  radius: 25,
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  backgroundImage: avatar == null || avatar.isEmpty
                      ? null
                      : NetworkImage(avatar),
                  child: avatar == null || avatar.isEmpty
                      ? conversation.isGroup
                            ? const Icon(Icons.groups_rounded)
                            : Text(
                                initial,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                ),
                              )
                      : null,
                ),
                if (conversation.isGroup)
                  Positioned(
                    right: -1,
                    bottom: -1,
                    child: Container(
                      width: 19,
                      height: 19,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.surface, width: 2),
                      ),
                      child: const Icon(
                        Icons.group_rounded,
                        color: Colors.white,
                        size: 11,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    conversation.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: conversation.hasUnread
                          ? FontWeight.w900
                          : FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    conversation.lastMessagePreview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: conversation.hasUnread
                          ? colors.onSurface
                          : colors.onSurfaceVariant,
                      fontWeight: conversation.hasUnread
                          ? FontWeight.w800
                          : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (conversation.lastMessageAt != null)
                  Text(
                    _timeLabel(conversation.lastMessageAt!),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(height: 7),
                if (conversation.hasUnread)
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NewConversationSheet extends ConsumerStatefulWidget {
  const _NewConversationSheet();

  @override
  ConsumerState<_NewConversationSheet> createState() =>
      _NewConversationSheetState();
}

class _NewConversationSheetState extends ConsumerState<_NewConversationSheet> {
  final _searchController = TextEditingController();
  final _groupTitleController = TextEditingController();
  String _query = '';
  final Set<String> _selectedIds = {};
  bool _creating = false;

  @override
  void dispose() {
    _searchController.dispose();
    _groupTitleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final results = _query.isEmpty
        ? null
        : ref.watch(creatorSearchProvider(_query));
    final isGroup = _selectedIds.length > 1;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Container(
        height: MediaQuery.sizeOf(context).height * 0.86,
        padding: EdgeInsets.fromLTRB(18, 13, 18, 14 + bottomInset),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: colors.outlineVariant,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'New conversation',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _creating ? null : () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 5),
            TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _query = value.trim()),
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: 'Find developers by username',
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
            if (isGroup) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _groupTitleController,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'Group name',
                  counterText: '',
                  prefixIcon: Icon(Icons.groups_outlined),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Expanded(
              child: results == null
                  ? Center(
                      child: Text(
                        'Search for a developer to start a direct chat or select several people for a group.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.5,
                        ),
                      ),
                    )
                  : results.when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (error, stackTrace) => Center(
                        child: Text(
                          'Could not search for developers.',
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                      ),
                      data: (creators) => creators.isEmpty
                          ? Center(
                              child: Text(
                                'No public match for “$_query”.',
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            )
                          : ListView.separated(
                              itemCount: creators.length,
                              separatorBuilder: (context, index) => Divider(
                                height: 1,
                                color: colors.outlineVariant,
                              ),
                              itemBuilder: (context, index) =>
                                  _CreatorSelectTile(
                                    creator: creators[index],
                                    selected: _selectedIds.contains(
                                      creators[index].id,
                                    ),
                                    onTap: () =>
                                        _toggleSelection(creators[index]),
                                  ),
                            ),
                    ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _creating || _selectedIds.isEmpty ? null : _create,
                child: Text(
                  _creating
                      ? 'Creating…'
                      : isGroup
                      ? 'Create group (${_selectedIds.length})'
                      : 'Start direct message',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _toggleSelection(SocialCreator creator) {
    setState(() {
      if (_selectedIds.contains(creator.id)) {
        _selectedIds.remove(creator.id);
      } else {
        _selectedIds.add(creator.id);
      }
    });
  }

  Future<void> _create() async {
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    if (_selectedIds.length > 1 && _groupTitleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Add a group name first.')));
      return;
    }

    setState(() => _creating = true);
    try {
      final id = await repository.createConversation(
        participantIds: _selectedIds.toList(growable: false),
        title: _groupTitleController.text,
      );
      ref.invalidate(conversationsProvider);
      if (mounted) Navigator.pop(context, id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not create the conversation.')),
        );
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }
}

class _CreatorSelectTile extends StatelessWidget {
  const _CreatorSelectTile({
    required this.creator,
    required this.selected,
    required this.onTap,
  });

  final SocialCreator creator;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      leading: CircleAvatar(
        radius: 22,
        backgroundColor: colors.primaryContainer,
        foregroundColor: colors.onPrimaryContainer,
        backgroundImage: creator.avatarUrl == null || creator.avatarUrl!.isEmpty
            ? null
            : NetworkImage(creator.avatarUrl!),
        child: creator.avatarUrl == null || creator.avatarUrl!.isEmpty
            ? Text(
                creator.displayName.isEmpty
                    ? 'D'
                    : creator.displayName.substring(0, 1).toUpperCase(),
              )
            : null,
      ),
      title: Text(
        creator.displayName,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text('@${creator.username}'),
      trailing: Checkbox(value: selected, onChanged: (_) => onTap()),
    );
  }
}

class _InboxEmptyState extends StatelessWidget {
  const _InboxEmptyState({
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String description;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(
                Icons.forum_outlined,
                color: colors.onPrimaryContainer,
                size: 29,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 7),
            Text(
              description,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}

String _timeLabel(DateTime date) {
  final local = date.toLocal();
  final now = DateTime.now();
  if (now.year == local.year &&
      now.month == local.month &&
      now.day == local.day) {
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
  return '${local.day}/${local.month}';
}

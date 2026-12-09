import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/db/collections_repository.dart';
import '../../core/http/curl_parser.dart';
import '../../core/models/api_request.dart';
import '../../core/models/folder.dart';
import '../../core/motion/motion.dart';
import '../../core/providers.dart';
import '../../core/routing/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/util/format.dart';
import '../../core/util/ids.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/app_icon_button.dart';
import '../../core/widgets/app_menu.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/chips.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/states.dart';
import '../workspace/open_requests_sheet.dart';
import '../workspace/paste_curl_sheet.dart';
import '../workspace/workspace_controller.dart';
import 'folder_sheet.dart';

/// Folders destination (Tab 3): Open tabs strip, hierarchical folders/requests,
/// and Kuber-style dual bottom actions (Add folder + Add request).
class CollectionsScreen extends ConsumerStatefulWidget {
  const CollectionsScreen({super.key});

  @override
  ConsumerState<CollectionsScreen> createState() => _CollectionsScreenState();
}

class _CollectionsScreenState extends ConsumerState<CollectionsScreen> {
  final Set<String> _expanded = <String>{};
  bool _fabVisible = true;

  void _openWorkspace() => context.push(Routes.workspace);

  void _newRequest({String? folderId}) {
    ref.read(workspaceProvider.notifier).openBlank(folderId: folderId);
    _openWorkspace();
  }

  String? _inferredSingleExpandedFolder(List<Folder> folders) {
    if (_expanded.length != 1) return null;
    final String candidate = _expanded.single;
    return folders.any((Folder f) => f.id == candidate) ? candidate : null;
  }

  bool _onScrollNotification(ScrollNotification n) {
    if (n is ScrollUpdateNotification && n.metrics.axis == Axis.vertical) {
      final double delta = n.scrollDelta ?? 0;
      if (n.metrics.extentBefore <= 0 || delta < -2) {
        if (!_fabVisible) setState(() => _fabVisible = true);
      } else if (delta > 2 && n.metrics.extentBefore > 24) {
        if (_fabVisible) setState(() => _fabVisible = false);
      }
    }
    return false;
  }

  Future<void> _folderActions(Folder folder, List<ApiRequest> ownRequests) async {
    final String? action = await showAppMenu<String>(
      context: context,
      entries: const <AppMenuEntry<String>>[
        AppMenuEntry<String>(
          value: 'add_request',
          label: 'New request in folder',
          icon: Icons.add_rounded,
        ),
        AppMenuEntry<String>(
          value: 'add_subfolder',
          label: 'New subfolder',
          icon: Icons.create_new_folder_outlined,
        ),
        AppMenuEntry<String>(
          value: 'rename',
          label: 'Rename folder',
          icon: Icons.edit_outlined,
        ),
        AppMenuEntry<String>.divider(),
        AppMenuEntry<String>(
          value: 'delete',
          label: 'Delete folder',
          icon: Icons.delete_outline_rounded,
          danger: true,
        ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'add_request':
        _newRequest(folderId: folder.id);
      case 'add_subfolder':
        setState(() => _expanded.add(folder.id));
        await showFolderSheet(context, ref, parentId: folder.id);
      case 'rename':
        await showFolderSheet(context, ref, existing: folder);
      case 'delete':
        final bool ok = await confirmDialog(
          context,
          title: 'Delete "${folder.name}"?',
          message: ownRequests.isEmpty
              ? 'This folder will be removed.'
              : 'This folder and its ${ownRequests.length} request(s) inside will be removed.',
          confirmLabel: 'Delete',
        );
        if (ok) {
          await ref.read(collectionsRepositoryProvider).deleteFolder(folder.id);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Folder>> folders = ref.watch(foldersProvider);
    final AsyncValue<List<ApiRequest>> requests = ref.watch(requestsProvider);
    final WorkspaceState workspace = ref.watch(workspaceProvider);

    final List<Folder> folderList = folders.value ?? const <Folder>[];
    final List<ApiRequest> requestList = requests.value ?? const <ApiRequest>[];
    final bool loading = folders.isLoading || requests.isLoading;
    final bool emptyAll =
        !loading &&
        folderList.isEmpty &&
        requestList.isEmpty &&
        workspace.tabs.isEmpty;
    final bool emptyLibraryOnly =
        !loading &&
        folderList.isEmpty &&
        requestList.isEmpty &&
        workspace.tabs.isNotEmpty;
    final bool pushedRoute =
        GoRouter.maybeOf(context)?.canPop() ?? Navigator.of(context).canPop();
    final double bottomInset = MediaQuery.paddingOf(context).bottom;
    final double fabBottom = pushedRoute
        ? bottomInset + NavSpec.bottom
        : bottomInset + NavSpec.bottom + NavSpec.height + Space.md;

    return Scaffold(
      body: NotificationListener<ScrollNotification>(
        onNotification: _onScrollNotification,
        child: Stack(
          children: <Widget>[
            HeaderPage(
              header: AppHeader(
                title: 'Folders',
                onBack: pushedRoute ? () => context.pop() : null,
                actions: <Widget>[
                  Builder(
                    builder: (BuildContext anchor) => AppIconButton(
                      icon: Icons.more_horiz_rounded,
                      onPressed: () => _overflow(anchor),
                      semanticLabel: 'More options',
                    ),
                  ),
                ],
              ),
              body: emptyAll
                  ? CustomScrollView(
                      slivers: <Widget>[
                        HeaderPage.sliverGap(),
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: EmptyState(
                            icon: Icons.folder_open_rounded,
                            title: 'No folders or requests yet',
                            message:
                                'Create a folder or add a request below, or '
                                'explore public APIs.',
                            primaryLabel: 'Explore APIs',
                            primaryIcon: Icons.explore_outlined,
                            onPrimary: () => context.go(Routes.explore),
                          ),
                        ),
                      ],
                    )
                  : _Body(
                      folders: folderList,
                      requests: requestList,
                      workspace: workspace,
                      expanded: _expanded,
                      loading: loading,
                      emptyLibraryOnly: emptyLibraryOnly,
                      bottomClearance: fabBottom + 88,
                      onToggleFolder: (String id) => setState(
                        () => _expanded.contains(id)
                            ? _expanded.remove(id)
                            : _expanded.add(id),
                      ),
                      onNewRequestInFolder: (String folderId) =>
                          _newRequest(folderId: folderId),
                      onFolderLongPress: _folderActions,
                      onOpenRequest: (ApiRequest r) {
                        ref.read(workspaceProvider.notifier).open(r);
                        _openWorkspace();
                      },
                      onFocusTab: (String id) {
                        ref.read(workspaceProvider.notifier).focusId(id);
                        _openWorkspace();
                      },
                      onCloseTab: (String id) =>
                          ref.read(workspaceProvider.notifier).close(id),
                      onShowOpen: () => showOpenRequestsSheet(context, ref),
                    ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: fabBottom,
              child: _DualBottomActions(
                visible: _fabVisible,
                onAddFolder: () => showFolderSheet(context, ref),
                onAddRequest: () => _newRequest(
                  folderId: _inferredSingleExpandedFolder(folderList),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _overflow(BuildContext anchor) async {
    final List<Folder> folderList =
        ref.read(foldersProvider).value ?? const <Folder>[];
    final String? choice = await showAppMenu<String>(
      context: anchor,
      entries: const <AppMenuEntry<String>>[
        AppMenuEntry<String>(
          value: 'new',
          label: 'New request',
          icon: Icons.add_rounded,
        ),
        AppMenuEntry<String>(
          value: 'folder',
          label: 'New folder',
          icon: Icons.create_new_folder_outlined,
        ),
        AppMenuEntry<String>(
          value: 'curl',
          label: 'Paste cURL',
          icon: Icons.content_paste_rounded,
        ),
        AppMenuEntry<String>(
          value: 'docs',
          label: 'API docs',
          icon: Icons.description_outlined,
        ),
      ],
    );
    if (!mounted) return;
    switch (choice) {
      case 'new':
        _newRequest(folderId: _inferredSingleExpandedFolder(folderList));
      case 'folder':
        await showFolderSheet(context, ref);
      case 'curl':
        await showPasteCurlSheet(context, ref);
      case 'docs':
        if (mounted) await context.push(Routes.apiDocs);
    }
  }
}

class _DualBottomActions extends StatelessWidget {
  const _DualBottomActions({
    required this.visible,
    required this.onAddFolder,
    required this.onAddRequest,
  });

  final bool visible;
  final VoidCallback onAddFolder;
  final VoidCallback onAddRequest;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final ColorScheme cs = Theme.of(context).colorScheme;
    final MotionLevel level = Motion.levelOf(context);
    final bool off = level == MotionLevel.off;

    final Widget buttons = Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.screen),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.md,
          children: <Widget>[
            Tooltip(
              message: 'Add folder',
              child: Pressable(
                kind: PressKind.fab,
                haptic: false,
                restRadius: 28,
                pressedRadius: 16,
                child: Material(
                  color: cs.secondaryContainer,
                  shape: RoundedRectangleBorder(
                    borderRadius: Radii.fullR,
                    side: BorderSide(color: c.outline),
                  ),
                  elevation: 0,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    enableFeedback: false,
                    onTap: () {
                      AppHaptics.tick();
                      onAddFolder();
                    },
                    child: SizedBox(
                      width: 56,
                      height: 56,
                      child: Icon(
                        Icons.create_new_folder_outlined,
                        color: cs.onSecondaryContainer,
                        size: 24,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Pressable(
              kind: PressKind.fab,
              haptic: false,
              restRadius: 28,
              pressedRadius: 16,
              child: Material(
                color: cs.primaryContainer,
                shape: RoundedRectangleBorder(
                  borderRadius: Radii.fullR,
                  side: BorderSide(color: c.outline),
                ),
                elevation: 0,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  enableFeedback: false,
                  onTap: () {
                    AppHaptics.tick();
                    onAddRequest();
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.xl),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: Space.sm,
                        children: <Widget>[
                          Icon(
                            Icons.add_rounded,
                            color: cs.onPrimaryContainer,
                            size: 24,
                          ),
                          Text(
                            'Add request',
                            style: AppType.buttonLarge.copyWith(
                              color: cs.onPrimaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (off) {
      return IgnorePointer(
        ignoring: !visible,
        child: Opacity(opacity: visible ? 1 : 0, child: buttons),
      );
    }

    final Curve slideCurve = level == MotionLevel.expressive
        ? Motion.standardCurve
        : Motion.subtleCurve;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSlide(
        offset: visible ? Offset.zero : const Offset(0, 1.5),
        duration: Motion.containerTransform,
        curve: slideCurve,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: Motion.fxFast,
          child: buttons,
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.folders,
    required this.requests,
    required this.workspace,
    required this.expanded,
    required this.loading,
    required this.emptyLibraryOnly,
    required this.bottomClearance,
    required this.onToggleFolder,
    required this.onNewRequestInFolder,
    required this.onFolderLongPress,
    required this.onOpenRequest,
    required this.onFocusTab,
    required this.onCloseTab,
    required this.onShowOpen,
  });

  final List<Folder> folders;
  final List<ApiRequest> requests;
  final WorkspaceState workspace;
  final Set<String> expanded;
  final bool loading;
  final bool emptyLibraryOnly;
  final double bottomClearance;
  final ValueChanged<String> onToggleFolder;
  final ValueChanged<String> onNewRequestInFolder;
  final Future<void> Function(Folder, List<ApiRequest>) onFolderLongPress;
  final ValueChanged<ApiRequest> onOpenRequest;
  final ValueChanged<String> onFocusTab;
  final ValueChanged<String> onCloseTab;
  final VoidCallback onShowOpen;

  @override
  Widget build(BuildContext context) {
    final FolderIndex index = FolderIndex.of(folders, requests);
    final List<Folder> top = index.roots;
    final List<ApiRequest> unfiled = index.unfiled;
    final bool empty = folders.isEmpty && requests.isEmpty;

    return CustomScrollView(
      slivers: <Widget>[
        HeaderPage.sliverGap(),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            Space.screen,
            Space.md,
            Space.screen,
            0,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (workspace.tabs.isNotEmpty) ...<Widget>[
                  SectionHeader(
                    label: 'Open · ${workspace.tabs.length}',
                    note: 'swipe up to close',
                  ),
                  const SizedBox(height: Space.row),
                  _OpenStrip(
                    workspace: workspace,
                    onFocus: onFocusTab,
                    onClose: onCloseTab,
                    onShowAll: onShowOpen,
                  ),
                  const SizedBox(height: Space.section),
                ],
                if (loading && empty)
                  const Delayed(
                    child: RowGroup(
                      children: <Widget>[
                        SkeletonRow(),
                        SkeletonRow(titleFactor: 0.45),
                      ],
                    ),
                  ),
                if (unfiled.isNotEmpty)
                  SectionHeader(
                    label: 'No folder · ${unfiled.length}',
                    note: 'top level',
                  ),
                if (unfiled.isNotEmpty) const SizedBox(height: Space.row),
              ],
            ),
          ),
        ),
        if (emptyLibraryOnly)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.folder_open_rounded,
              title: 'No folders or requests saved yet',
              message:
                  'Use Add folder or Add request below to save and organize '
                  'your APIs.',
              topPadding: 32,
            ),
          )
        else ...<Widget>[
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: Space.screen),
            sliver: SliverRowGroup(
              itemCount: unfiled.length,
              itemBuilder: (BuildContext context, int i) => _RequestRow(
                request: unfiled[i],
                onTap: () => onOpenRequest(unfiled[i]),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              Space.screen,
              unfiled.isEmpty ? 0 : Space.section,
              Space.screen,
              0,
            ),
            sliver: SliverToBoxAdapter(
              child: top.isEmpty
                  ? const SizedBox.shrink()
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        SectionHeader(
                          label: 'Folders · ${top.length}',
                          note: 'tap to open',
                        ),
                        const SizedBox(height: Space.row),
                      ],
                    ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: Space.screen),
            sliver: SliverList.builder(
              itemCount: top.length,
              itemBuilder: (BuildContext context, int i) => Padding(
                padding: const EdgeInsets.only(bottom: Space.row),
                child: _FolderBlock(
                  folder: top[i],
                  index: index,
                  expanded: expanded,
                  onToggle: onToggleFolder,
                  onNewRequestInFolder: onNewRequestInFolder,
                  onLongPressFolder: onFolderLongPress,
                  onOpenRequest: onOpenRequest,
                ),
              ),
            ),
          ),
        ],
        SliverToBoxAdapter(
          child: SizedBox(height: bottomClearance),
        ),
      ],
    );
  }
}

/// A folder and, while it is open, its subfolders and requests inside one
/// container. Closed, it is a 56dp card on its own.
class _FolderBlock extends StatelessWidget {
  const _FolderBlock({
    required this.folder,
    required this.index,
    required this.expanded,
    required this.onToggle,
    required this.onNewRequestInFolder,
    required this.onLongPressFolder,
    required this.onOpenRequest,
  });

  final Folder folder;
  final FolderIndex index;
  final Set<String> expanded;
  final ValueChanged<String> onToggle;
  final ValueChanged<String> onNewRequestInFolder;
  final Future<void> Function(Folder, List<ApiRequest>) onLongPressFolder;
  final ValueChanged<ApiRequest> onOpenRequest;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final bool open = expanded.contains(folder.id);
    final int count = index.totalIn(folder.id);
    final List<ApiRequest> own = index.requestsOf(folder.id);
    final List<Folder> children = index.childrenOf(folder.id);

    final Widget head = AppRow(
      title: folder.name,
      count: '$count',
      leading: Icon(
        open ? Icons.folder_open_rounded : Icons.folder_rounded,
        size: IconSpec.size,
        color: open ? c.accent : c.iconMuted,
        fill: open ? 1 : 0,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AppIconButton(
            icon: Icons.add_rounded,
            filled: false,
            tint: c.accent,
            semanticLabel: 'New request in ${folder.name}',
            onPressed: () => onNewRequestInFolder(folder.id),
          ),
          Padding(
            padding: const EdgeInsets.only(right: Space.sm),
            child: ChevronTurn(
              expanded: open,
              openDegrees: 180,
              color: c.iconMuted,
            ),
          ),
        ],
      ),
      onTap: () => onToggle(folder.id),
      onLongPress: () => onLongPressFolder(folder, own),
    );

    return RowGroup(
      children: <Widget>[
        head,
        ExpandCollapse(
          expanded: open,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final Folder child in children)
                _SubfolderRow(
                  folder: child,
                  index: index,
                  expanded: expanded,
                  onToggle: onToggle,
                  onNewRequestInFolder: onNewRequestInFolder,
                  onLongPressFolder: onLongPressFolder,
                  onOpenRequest: onOpenRequest,
                ),
              for (final ApiRequest r in own)
                _RequestRow(
                  request: r,
                  indent: Space.lg,
                  onTap: () => onOpenRequest(r),
                ),
              if (own.isEmpty && children.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Space.lg,
                    Space.md,
                    Space.lg,
                    Space.xs,
                  ),
                  child: Text(
                    'Nothing in here yet.',
                    style: AppType.bodyMedium.copyWith(
                      color: c.onSurfaceVariant,
                    ),
                  ),
                ),
              AddRowButton(
                label: 'Add request in ${folder.name}',
                onPressed: () => onNewRequestInFolder(folder.id),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A nested folder drawn as a row inside its parent's container. Indented, with
/// the board's `subdirectory_arrow_right` glyph.
class _SubfolderRow extends StatelessWidget {
  const _SubfolderRow({
    required this.folder,
    required this.index,
    required this.expanded,
    required this.onToggle,
    required this.onNewRequestInFolder,
    required this.onLongPressFolder,
    required this.onOpenRequest,
  });

  final Folder folder;
  final FolderIndex index;
  final Set<String> expanded;
  final ValueChanged<String> onToggle;
  final ValueChanged<String> onNewRequestInFolder;
  final Future<void> Function(Folder, List<ApiRequest>) onLongPressFolder;
  final ValueChanged<ApiRequest> onOpenRequest;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final bool open = expanded.contains(folder.id);
    final List<ApiRequest> own = index.requestsOf(folder.id);
    final int count = index.totalIn(folder.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppRow(
          title: folder.name,
          count: '$count',
          indent: Space.xl,
          leading: Icon(
            Icons.subdirectory_arrow_right_rounded,
            size: IconSpec.size,
            color: c.iconMuted,
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AppIconButton(
                icon: Icons.add_rounded,
                filled: false,
                tint: c.accent,
                semanticLabel: 'New request in ${folder.name}',
                onPressed: () => onNewRequestInFolder(folder.id),
              ),
              Padding(
                padding: const EdgeInsets.only(right: Space.sm),
                child: ChevronTurn(
                  expanded: open,
                  openDegrees: 180,
                  color: c.iconMuted,
                ),
              ),
            ],
          ),
          onTap: () => onToggle(folder.id),
          onLongPress: () => onLongPressFolder(folder, own),
        ),
        ExpandCollapse(
          expanded: open,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final ApiRequest r in own)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Divider(color: c.divider, height: 1),
                    _RequestRow(
                      request: r,
                      indent: Space.xxl,
                      onTap: () => onOpenRequest(r),
                    ),
                  ],
                ),
              AddRowButton(
                label: 'Add request in ${folder.name}',
                onPressed: () => onNewRequestInFolder(folder.id),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RequestRow extends StatelessWidget {
  const _RequestRow({
    required this.request,
    required this.onTap,
    this.indent = 0,
  });

  final ApiRequest request;
  final VoidCallback onTap;
  final double indent;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Pressable(
      kind: PressKind.row,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(Space.lg + indent, 11, Space.lg, 11),
        child: Row(
          spacing: Space.md,
          children: <Widget>[
            MethodChip(request.method),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: <Widget>[
                  Text(
                    request.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.titleMedium.copyWith(color: c.onSurface),
                  ),
                  Text(
                    Fmt.bareUrl(request.url),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.monoLabel.copyWith(
                      color: c.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The Open strip: the board's horizontal run of 196dp cards that bleeds off
/// the right edge, with a swipe up to close one.
class _OpenStrip extends StatelessWidget {
  const _OpenStrip({
    required this.workspace,
    required this.onFocus,
    required this.onClose,
    required this.onShowAll,
  });

  final WorkspaceState workspace;
  final ValueChanged<String> onFocus;
  final ValueChanged<String> onClose;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        // Bleeds into the screen margin, as the board's -20 does.
        padding: const EdgeInsets.only(right: Space.screen),
        itemCount: workspace.tabs.length,
        separatorBuilder: (BuildContext context, int _) =>
            const SizedBox(width: Space.row),
        itemBuilder: (BuildContext context, int i) {
          final WorkspaceTab tab = workspace.tabs[i];
          final bool active = i == workspace.activeIndex;
          return Dismissible(
            key: ValueKey<String>('open-${tab.id}'),
            direction: DismissDirection.up,
            onDismissed: (_) => onClose(tab.id),
            child: SizedBox(
              width: 196,
              child: AppCard(
                selected: active,
                onTap: () => onFocus(tab.id),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: Space.md,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: <Widget>[
                    Row(
                      spacing: Space.sm,
                      children: <Widget>[
                        MethodChip.auto(tab.draft.method),
                        Expanded(
                          child: Text(
                            tab.draft.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.titleMedium.copyWith(
                              color: active
                                  ? c.onPrimaryContainer
                                  : c.onSurface,
                            ),
                          ),
                        ),
                        if (tab.dirty)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: c.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    Text(
                      _statusLine(tab),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.monoLabel.copyWith(
                        color: active
                            ? c.onPrimaryContainer
                            : c.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static String _statusLine(WorkspaceTab tab) {
    final String path = Uri.tryParse(tab.draft.url)?.path ?? '';
    final String head = path.isEmpty ? 'no URL' : path;
    if (tab.sending) return '$head · sending';
    if (tab.response != null) {
      final int status = tab.response!.statusCode;
      return '$head · ${status == 0 ? 'failed' : status}';
    }
    return tab.dirty ? '$head · unsaved' : head;
  }
}

/// The FAB's long press, from wherever the FAB happens to live.
Future<void> quickActions(BuildContext context, WidgetRef ref) async {
  final String? choice = await showAppMenu<String>(
    context: context,
    entries: const <AppMenuEntry<String>>[
      AppMenuEntry<String>(
        value: 'curl',
        label: 'Paste cURL',
        icon: Icons.content_paste_rounded,
      ),
      AppMenuEntry<String>(
        value: 'repeat',
        label: 'Repeat last',
        icon: Icons.history_rounded,
      ),
    ],
  );
  if (!context.mounted) return;
  switch (choice) {
    case 'curl':
      await pasteCurlIntoWorkspace(context, ref);
    case 'repeat':
      await repeatLastRequest(context, ref);
  }
}

/// Opens whatever cURL command is on the clipboard, or says there is none.
Future<void> pasteCurlIntoWorkspace(BuildContext context, WidgetRef ref) async {
  final ApiRequest? parsed = await pasteCurlFromClipboard();
  if (!context.mounted) return;
  if (parsed == null) {
    AppSnackbar.info(context, 'The clipboard does not hold a cURL command');
    return;
  }
  ref.read(workspaceProvider.notifier).openDraft(parsed);
  if (context.mounted) unawaited(context.push<void>(Routes.workspace));
}

/// Reopens the request that was edited most recently.
Future<void> repeatLastRequest(BuildContext context, WidgetRef ref) async {
  final List<ApiRequest> all =
      ref.read(requestsProvider).value ?? const <ApiRequest>[];
  if (all.isEmpty) {
    AppSnackbar.info(context, 'Nothing to repeat yet');
    return;
  }
  final ApiRequest latest = all.reduce(
    (ApiRequest a, ApiRequest b) => a.updatedAt.isAfter(b.updatedAt) ? a : b,
  );
  ref.read(workspaceProvider.notifier).open(latest);
  if (context.mounted) unawaited(context.push<void>(Routes.workspace));
}

/// Reads the clipboard and parses a cURL command out of it.
Future<ApiRequest?> pasteCurlFromClipboard() async {
  final String text = await readClipboard();
  if (text.trim().isEmpty) return null;
  if (!CurlParser.looksLikeCurl(text)) return null;
  return CurlParser.parse(text, id: newId());
}

/// Kept here so the two callers (Collections and the workspace) share it.
Future<String> readClipboard() async {
  final ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
  return data?.text ?? '';
}

/// A count line for the More screen's Folders row.
String collectionsSummary(List<Folder> folders, List<ApiRequest> requests) =>
    '${Fmt.count(requests.length, 'request')} · '
    '${Fmt.count(folders.length, 'folder')}';

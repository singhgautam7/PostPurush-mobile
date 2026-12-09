import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/db/app_db.dart';
import '../../core/db/collections_repository.dart';
import '../../core/db/environments_repository.dart';
import '../../core/models/api_request.dart';
import '../../core/models/environment.dart';
import '../../core/models/folder.dart';
import '../../core/motion/motion.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/fields.dart';
import '../../core/widgets/section_header.dart';
import 'backup_service.dart';

/// Backup, Export & Import screen (`Routes.data`) wired to `file_picker` for
/// PostPurush JSON backups, Postman v2.1 collections, and batch cURL imports.
class DataScreen extends ConsumerStatefulWidget {
  const DataScreen({super.key});

  @override
  ConsumerState<DataScreen> createState() => _DataScreenState();
}

class _DataScreenState extends ConsumerState<DataScreen> {
  bool _stripSecrets = true;
  bool _busy = false;

  Future<void> _exportBackup() async {
    setState(() => _busy = true);
    try {
      final List<Folder> folders =
          ref.read(foldersProvider).value ?? const <Folder>[];
      final List<ApiRequest> requests =
          ref.read(requestsProvider).value ?? const <ApiRequest>[];
      final List<Environment> envs =
          ref.read(environmentsProvider).value ?? const <Environment>[];

      final String payload = BackupService.encodePostPurushJson(
        folders: folders,
        requests: requests,
        environments: envs,
        stripSecrets: _stripSecrets,
      );

      final Directory tempDir = await Directory.systemTemp.createTemp(
        'postpurush_export_',
      );
      final File outFile = File(
        '${tempDir.path}/postpurush-backup-${DateTime.now().millisecondsSinceEpoch}.json',
      );
      await outFile.writeAsString(payload);

      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(outFile.path)],
          subject: 'PostPurush Backup',
        ),
      );
      AppHaptics.confirm();
    } catch (e) {
      AppHaptics.reject();
      if (mounted) AppSnackbar.info(context, 'Export failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importFile() async {
    setState(() => _busy = true);
    try {
      // FileType.any ensures Android SAF never rejects .curl / .sh files lacking
      // registered MIME mappings; BackupService validates the file content.
      final PlatformFile? pf = await FilePicker.pickFile(type: FileType.any);
      if (pf == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }

      final String content = utf8.decode(await pf.readAsBytes());

      final ImportOutcome outcome = BackupService.parseImportText(content);
      final AppDatabase db = ref.read(databaseProvider);
      final CollectionsRepository colRepo = ref.read(
        collectionsRepositoryProvider,
      );
      final EnvironmentsRepository envRepo = ref.read(
        environmentsRepositoryProvider,
      );

      await db.transaction(() async {
        for (final Folder f in outcome.payload.folders) {
          await colRepo.saveFolder(f);
        }
        for (final ApiRequest r in outcome.payload.requests) {
          await colRepo.saveRequest(r);
        }
        for (final Environment env in outcome.payload.environments) {
          await envRepo.save(env);
        }
      });

      AppHaptics.confirm();
      if (mounted) {
        AppSnackbar.info(
          context,
          'Imported ${outcome.payload.requests.length} requests and '
          '${outcome.payload.folders.length} folders (${outcome.formatLabel}).',
        );
      }
    } catch (e) {
      AppHaptics.reject();
      if (mounted) AppSnackbar.info(context, 'Import failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearHistory() async {
    final bool ok = await confirmDialog(
      context,
      title: 'Clear history?',
      message:
          'All saved request runs and timings will be removed permanently.',
      confirmLabel: 'Clear all',
    );
    if (!ok || !mounted) return;
    await ref.read(historyRepositoryProvider).clear();
    AppHaptics.confirm();
    if (mounted) AppSnackbar.info(context, 'Request history cleared.');
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final int foldersCount =
        (ref.watch(foldersProvider).value ?? const <Folder>[]).length;
    final int reqsCount =
        (ref.watch(requestsProvider).value ?? const <ApiRequest>[]).length;
    final int envCount =
        (ref.watch(environmentsProvider).value ?? const <Environment>[]).length;

    return PageScaffold(
      title: 'Backup & Import',
      subtitle: 'Your local collections stay on-device',
      children: <Widget>[
        AppCard(
          child: Row(
            children: <Widget>[
              Expanded(
                child: StatCard(
                  label: 'Folders',
                  value: '$foldersCount',
                  tint: c.primary,
                ),
              ),
              Expanded(
                child: StatCard(
                  label: 'Requests',
                  value: '$reqsCount',
                  tint: c.hue(AppColors.catHues[1]),
                ),
              ),
              Expanded(
                child: StatCard(
                  label: 'Envs',
                  value: '$envCount',
                  tint: c.success,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.section),
        const SectionHeader(label: 'Export JSON backup'),
        const SizedBox(height: Space.sm),
        RowGroup(
          children: <Widget>[
            SwitchRow(
              icon: Icons.visibility_off_outlined,
              label: 'Strip secret variable values',
              note: 'Recommended before sharing a backup file',
              value: _stripSecrets,
              onChanged: (bool v) => setState(() => _stripSecrets = v),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        AppButton(
          label: 'Export PostPurush JSON',
          icon: Icons.upload_file_rounded,
          fullWidth: true,
          isLoading: _busy,
          onPressed: _exportBackup,
        ),
        const SizedBox(height: Space.section),
        const SectionHeader(label: 'Import'),
        const SizedBox(height: Space.sm),
        AppCard(
          child: Text(
            'Supports PostPurush JSON backups, Postman v2.1 collection files, '
            'and batch .txt / .sh cURL files.',
            style: AppType.bodyMedium.copyWith(color: c.onSurfaceVariant),
          ),
        ),
        const SizedBox(height: Space.md),
        AppButton(
          label: 'Pick file to import',
          icon: Icons.folder_open_rounded,
          type: AppButtonType.secondary,
          fullWidth: true,
          isLoading: _busy,
          onPressed: _importFile,
        ),
        const SizedBox(height: Space.section),
        const SectionHeader(label: 'Maintenance'),
        const SizedBox(height: Space.sm),
        RowGroup(
          children: <Widget>[
            AppRow(
              title: 'Clear request history',
              subtitle: 'Keep collections and environments untouched',
              trailing: AppButton(
                label: 'Clear',
                compact: true,
                type: AppButtonType.danger,
                onPressed: _clearHistory,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

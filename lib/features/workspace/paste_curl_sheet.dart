import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/http/curl_parser.dart';
import '../../core/models/api_request.dart';
import '../../core/motion/motion.dart';
import '../../core/routing/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/typography.dart';
import '../../core/util/ids.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_icon_button.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/fields.dart';
import 'workspace_controller.dart';

/// Opens a sheet to paste or pull a cURL command from the clipboard and open
/// it as a draft request in Workspace.
Future<void> showPasteCurlSheet(BuildContext context, WidgetRef ref) async {
  final TextEditingController controller = TextEditingController();
  final ClipboardData? clip = await Clipboard.getData(Clipboard.kTextPlain);
  if (clip?.text != null && CurlParser.looksLikeCurl(clip!.text!)) {
    controller.text = clip.text!.trim();
  }
  if (!context.mounted) {
    controller.dispose();
    return;
  }

  String? error;
  await showAppSheet<void>(
    context: context,
    title: 'Paste cURL',
    subtitle: 'Parse flags, headers, query params, and body into Workspace',
    builder: (BuildContext sheetContext) => StatefulBuilder(
      builder: (BuildContext context, StateSetter setSheetState) {
        final AppColors c = context.colors;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.md,
          children: <Widget>[
            LabelledField(
              label: 'cURL command',
              controller: controller,
              onSurface: true,
              hint: "curl -X POST 'https://httpbin.org/post' -d '{\"hi\":1}'",
              maxLines: 6,
              mono: true,
              autofocus: controller.text.isEmpty,
              trailing: AppIconButton(
                icon: Icons.content_paste_rounded,
                semanticLabel: 'Read clipboard',
                filled: false,
                onPressed: () async {
                  final ClipboardData? next = await Clipboard.getData(
                    Clipboard.kTextPlain,
                  );
                  if (next?.text != null) {
                    controller.text = next!.text!.trim();
                    setSheetState(() => error = null);
                  }
                },
              ),
            ),
            if (error != null)
              Text(
                error!,
                style: AppType.bodyMedium.copyWith(color: c.danger),
              ),
            AppButton(
              label: 'Open in Workspace',
              icon: Icons.bolt_rounded,
              fullWidth: true,
              onPressed: () {
                final String text = controller.text.trim();
                final ApiRequest? parsed = CurlParser.parse(
                  text,
                  id: newId(),
                );
                if (parsed == null) {
                  AppHaptics.reject();
                  setSheetState(
                    () => error =
                        'No valid HTTP/HTTPS URL found in this command.',
                  );
                  return;
                }
                AppHaptics.confirm();
                ref.read(workspaceProvider.notifier).openDraft(parsed);
                Navigator.of(sheetContext).pop();
                context.push(Routes.workspace);
              },
            ),
            AppButton(
              label: 'Sample POST cURL',
              compact: true,
              type: AppButtonType.text,
              onPressed: () {
                controller.text =
                    "curl -X POST 'https://postman-echo.com/post' "
                    "-H 'Content-Type: application/json' "
                    "-d '{\"source\":\"postpurush\"}'";
                setSheetState(() => error = null);
              },
            ),
          ],
        );
      },
    ),
  );
  controller.dispose();
  if (context.mounted && error == null) {
    // Only toast when closed via action inside caller if desired.
  }
}

/// Quick helper when triggered from a notification or snackbar action.
void showCurlMissingSnack(BuildContext context) =>
    AppSnackbar.info(context, 'Clipboard has no cURL command yet.');

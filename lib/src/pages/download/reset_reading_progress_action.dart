import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/service/read_progress_service.dart';

class ResetReadingProgressAction {
  static const menuValue = -1;

  static PopupMenuItem<int> menuItem() => PopupMenuItem(
        value: menuValue,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.restart_alt),
            const SizedBox(width: 12),
            Flexible(child: Text('resetReadingProgress'.tr, maxLines: 2, overflow: TextOverflow.ellipsis)),
          ],
        ),
      );

  static Future<void> confirmAndReset(BuildContext context, {ReadProgressService? service}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('resetReadingProgress'.tr),
        content: Text('resetReadingProgressConfirm'.tr),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text('cancel'.tr)),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: Text('resetReadingProgress'.tr)),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    String result = 'resetReadingProgressDone';
    try {
      await (service ?? readProgressService).resetAllReadProgress();
    } catch (_) {
      result = 'resetReadingProgressFailed';
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.tr)));
    }
  }
}

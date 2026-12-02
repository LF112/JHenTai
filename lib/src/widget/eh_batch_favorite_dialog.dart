import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../model/favorite_account_page.dart';
import '../model/gallery_url.dart';
import '../service/batch_favorite_service.dart';

class EHBatchFavoriteDialog extends StatefulWidget {
  final BatchFavoriteService service;
  final List<GalleryUrl> galleries;

  const EHBatchFavoriteDialog({super.key, required this.service, required this.galleries});

  @override
  State<EHBatchFavoriteDialog> createState() => _EHBatchFavoriteDialogState();
}

class _EHBatchFavoriteDialogState extends State<EHBatchFavoriteDialog> {
  late Future<List<FavoriteFolder>> _folders = widget.service.folders();
  String? _working;
  String? _outcome;

  Future<void> _save(int index, String name) async {
    if (_working != null || _outcome != null) return;
    setState(() => _working = 'batchFavoriteChecking'.tr);
    try {
      final result = await widget.service.save(
        widget.galleries,
        folder: index,
        folderName: name,
        onSaving: () {
          if (mounted) setState(() => _working = 'batchFavoriteSaving'.tr);
        },
      );
      if (mounted) {
        _outcome = 'batchFavoriteResult'.trArgs(['${result.added}', '${result.skipped}', '${result.unconfirmed}']);
      }
    } catch (_) {
      _outcome = 'batchFavoriteListFailed'.tr;
    } finally {
      if (mounted) setState(() => _working = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final working = _working;
    final outcome = _outcome;
    return PopScope(
      canPop: working == null,
      child: AlertDialog(
        title: Text('chooseFavorite'.tr),
        scrollable: true,
        contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        content: working != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [const LinearProgressIndicator(), const SizedBox(height: 12), Text(working)],
              )
            : outcome != null
                ? Text(outcome)
                : FutureBuilder<List<FavoriteFolder>>(
                    future: _folders,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const LinearProgressIndicator();
                      }
                      if (!snapshot.hasData) {
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('batchFavoriteListFailed'.tr),
                            TextButton(
                              onPressed: () => setState(() => _folders = widget.service.folders()),
                              child: Text('batchFavoriteRetry'.tr),
                            ),
                          ],
                        );
                      }
                      final folders = snapshot.requireData;
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text('batchFavoriteSkipHint'.tr),
                          ),
                          for (int i = 0; i < folders.length; i++)
                            ListTile(
                              dense: true,
                              title: Text(folders[i].name),
                              trailing: Text('${folders[i].count}'),
                              onTap: () => unawaited(_save(i, folders[i].name)),
                            ),
                        ],
                      );
                    },
                  ),
        actions: [
          if (working == null)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(outcome == null ? 'cancel'.tr : 'OK'.tr),
            ),
        ],
      ),
    );
  }
}

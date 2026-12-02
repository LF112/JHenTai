import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/extension/get_logic_extension.dart';
import 'package:jhentai/src/model/gallery_url.dart';
import 'package:jhentai/src/network/eh_request.dart';
import 'package:jhentai/src/service/batch_favorite_service.dart';
import 'package:jhentai/src/setting/eh_setting.dart';
import 'package:jhentai/src/setting/favorite_setting.dart';
import 'package:jhentai/src/setting/user_setting.dart';
import 'package:jhentai/src/widget/eh_batch_favorite_dialog.dart';

import '../../../../../utils/toast_util.dart';
import 'multi_select_download_page_state_mixin.dart';

mixin MultiSelectDownloadPageLogicMixin<T> on GetxController {
  final String itemCardId = 'itemCardId';
  final String bottomAppbarId = 'bottomAppbarId';

  MultiSelectDownloadPageStateMixin get multiSelectDownloadPageState;

  /// Only downloaded/archived entries linked to an online gallery qualify.
  String? favoriteGalleryUrl(int gid);

  Future<void> handleMultiFavorite() async {
    final memberId = userSetting.ipbMemberId.value;
    if (memberId == null) {
      toast('needLoginToOperate'.tr);
      return;
    }

    final galleries = <GalleryUrl>[];
    for (final gid in multiSelectDownloadPageState.selectedGids) {
      final gallery = GalleryUrl.tryParse(favoriteGalleryUrl(gid) ?? '');
      if (gallery == null || gallery.gid != gid) {
        toast('batchFavoriteInvalidSelection'.tr);
        return;
      }
      galleries.add(gallery);
    }
    if (galleries.isEmpty) return;

    final site = ehSetting.site.value;
    final passHash = userSetting.ipbPassHash.value;
    bool isCurrentAccount() =>
        userSetting.ipbMemberId.value == memberId && userSetting.ipbPassHash.value == passHash && ehSetting.site.value == site;

    var wrote = false;
    await Get.dialog<void>(
      EHBatchFavoriteDialog(
        galleries: galleries,
        service: BatchFavoriteService(
          loadPage: ehRequest.requestFavoriteAccountPage,
          isCurrentAccount: isCurrentAccount,
          add: (gallery, folder) async {
            wrote = true;
            await ehRequest.requestAddFavorite<dynamic>(gallery.gid, gallery.token, folder, '');
            await ehRequest.removeCacheByGalleryUrlAndPage(gallery.copyWith(isEH: site == 'EH').url, 0);
          },
        ),
      ),
      barrierDismissible: false,
    );
    if (wrote && isCurrentAccount()) await favoriteSetting.fetchDataFromEH();
  }

  void enterSelectMode() {
    multiSelectDownloadPageState.inMultiSelectMode = true;
    toast('multiSelectHint'.tr);
    updateSafely([bottomAppbarId]);
  }

  void exitSelectMode() {
    Set<int> selectedGids = Set.from(multiSelectDownloadPageState.selectedGids);
    multiSelectDownloadPageState.selectedGids.clear();

    multiSelectDownloadPageState.inMultiSelectMode = false;

    updateSafely([
      bottomAppbarId,
      ...selectedGids.map((gid) => '$itemCardId::$gid').toList(),
    ]);
  }

  void toggleSelectItem(int gid) {
    bool hasSelectedBefore = multiSelectDownloadPageState.selectedGids.isNotEmpty;

    if (multiSelectDownloadPageState.selectedGids.contains(gid)) {
      multiSelectDownloadPageState.selectedGids.remove(gid);
    } else {
      multiSelectDownloadPageState.selectedGids.add(gid);
    }

    bool hasSelectedAfter = multiSelectDownloadPageState.selectedGids.isNotEmpty;

    if (hasSelectedBefore != hasSelectedAfter) {
      updateSafely([bottomAppbarId, '$itemCardId::$gid']);
    } else {
      updateSafely(['$itemCardId::$gid']);
    }
  }

  void selectAllItem();

  void handleTapItem(T item);

  void handleLongPressOrSecondaryTapItem(T item, BuildContext context, {Offset? position});
}

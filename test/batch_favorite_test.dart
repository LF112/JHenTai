import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhentai/src/model/favorite_account_page.dart';
import 'package:jhentai/src/model/gallery_url.dart';
import 'package:jhentai/src/service/batch_favorite_service.dart';
import 'package:jhentai/src/widget/eh_batch_favorite_dialog.dart';

GalleryUrl gallery(int gid) => GalleryUrl(isEH: true, gid: gid, token: '1234567890');

FavoriteAccountPage page(Set<int> gids, {String? next, int total = 2, int destinationCount = 0}) {
  final folders = List<FavoriteFolder>.generate(10, (i) {
    return (
      name: 'Folder $i',
      count: i == 0
          ? total - destinationCount
          : i == 1
              ? destinationCount
              : 0
    );
  });
  return FavoriteAccountPage(folders: folders, gids: gids, next: next);
}

String folderHtml() => '<div class="nosel">${List.generate(11, (i) => '<div class="fp"><div>0</div><div>Folder $i</div></div>').join()}</div>';

void main() {
  test('parses all supported list layouts and the cursor without fetching gallery details', () {
    final link = '<a href="${gallery(12).url}">item</a>';
    for (final html in [
      '<div class="itg gltm"><div class="gl3m glname">$link</div></div>',
      '<div class="itg gltc"><div class="gl3c glname">$link</div></div>',
      '<div class="itg glte"><div class="gl1e"><div>$link</div></div></div>',
      '<div class="itg gld"><div>$link$link</div></div>',
    ]) {
      final parsed = FavoriteAccountPage.fromHtml('${folderHtml()}$html<a id="unext" href="/favorites.php?next=12-34"></a>');
      expect(parsed.folders.map((f) => f.name), List.generate(10, (i) => 'Folder $i'));
      expect(parsed.gids, {12});
      expect(parsed.next, '12-34');
    }
  });

  test('an empty signed-in list is valid, but login and invalid pagination are not', () {
    final parsed = FavoriteAccountPage.fromHtml('${folderHtml()}<a id="unext">&gt;</a>');
    expect(parsed.gids, isEmpty);
    expect(parsed.next, isNull);
    expect(() => FavoriteAccountPage.fromHtml('<form>Login</form>'), throwsFormatException);
    expect(() => FavoriteAccountPage.fromHtml('${folderHtml()}<a id="unext" href="?unexpected">Next</a>'), throwsFormatException);
  });

  test('scans all folders across pages before deduped writes and verifies the destination', () async {
    final calls = <String>[];
    final service = BatchFavoriteService(
      loadPage: ({next, folder}) async {
        calls.add('read:$next:$folder');
        if (folder != null) return page({9}, total: 3, destinationCount: 1);
        return next == null ? page({6}, next: '2') : page({7});
      },
      add: (gallery, folder) async => calls.add('add:${gallery.gid}:$folder'),
      isCurrentAccount: () => true,
    );
    final result = await service.save([gallery(9), gallery(6), gallery(7), gallery(9)], folder: 1, folderName: 'Folder 1', onSaving: () {});
    expect(calls, ['read:null:null', 'read:2:null', 'add:9:1', 'read:null:1']);
    expect(result, (added: 1, skipped: 2, unconfirmed: 0));
  });

  test('does not write if every selection is already favorited', () async {
    final service = BatchFavoriteService(
      loadPage: ({next, folder}) async => page({4, 5}),
      add: (_, __) async => fail('Duplicate write'),
      isCurrentAccount: () => true,
    );
    expect(
      await service.save([gallery(4)], folder: 1, folderName: 'Folder 1', onSaving: () => fail('Unexpected saving')),
      (added: 0, skipped: 1, unconfirmed: 0),
    );
  });

  test('fails without writes on missing pages, cursor loops, renamed folders, or read errors', () async {
    for (final load in <LoadFavoritePage>[
      ({next, folder}) async => page({6}),
      ({next, folder}) async => page({6}, next: '2'),
      ({next, folder}) async => page({6}, total: 1),
      ({next, folder}) async => throw StateError('offline'),
    ].indexed) {
      final service = BatchFavoriteService(loadPage: load.$2, add: (_, __) async => fail('Unsafe write'), isCurrentAccount: () => true);
      await expectLater(
        service.save([gallery(9)], folder: 1, folderName: load.$1 == 2 ? 'Old name' : 'Folder 1', onSaving: () {}),
        throwsStateError,
      );
    }
  });

  test('reconciles a timed-out write and does not continue sending blindly', () async {
    final writes = <int>[];
    final service = BatchFavoriteService(
      loadPage: ({next, folder}) async => folder == null ? page({8, 9}) : page({10}, total: 3, destinationCount: 1),
      add: (gallery, _) async {
        writes.add(gallery.gid);
        throw TimeoutException('No response');
      },
      isCurrentAccount: () => true,
    );
    expect(
      await service.save([gallery(8), gallery(10), gallery(11)], folder: 1, folderName: 'Folder 1', onSaving: () {}),
      (added: 1, skipped: 1, unconfirmed: 1),
    );
    expect(writes, [10]);
  });

  test('server replies without persisting an addition: never report success', () async {
    final service = BatchFavoriteService(
      loadPage: ({next, folder}) async => folder == null ? page({8, 9}) : page({}),
      add: (_, __) async {},
      isCurrentAccount: () => true,
    );
    expect(
      await service.save([gallery(10)], folder: 1, folderName: 'Folder 1', onSaving: () {}),
      (added: 0, skipped: 0, unconfirmed: 1),
    );
  });

  test('account or active site changing invalidates the snapshot before writing', () async {
    bool current = true;
    final service = BatchFavoriteService(
      loadPage: ({next, folder}) async {
        current = false;
        return page({8, 9});
      },
      add: (_, __) async => fail('Wrote to the wrong account'),
      isCurrentAccount: () => current,
    );
    await expectLater(service.save([gallery(10)], folder: 1, folderName: 'Folder 1', onSaving: () {}), throwsStateError);
  });

  testWidgets('dialog loads live folder names, choosing one triggers dedupe and update', (tester) async {
    final calls = <String>[];
    final service = BatchFavoriteService(
      loadPage: ({next, folder}) async {
        calls.add('read:$folder');
        return folder == null ? page({7, 8}) : page({9}, destinationCount: 1, total: 3);
      },
      add: (gallery, folder) async => calls.add('add:${gallery.gid}:$folder'),
      isCurrentAccount: () => true,
    );
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: EHBatchFavoriteDialog(service: service, galleries: [gallery(7), gallery(9)])));
    await tester.pumpAndSettle();
    expect(calls, ['read:null']);
    await tester.tap(find.text('Folder 1'));
    await tester.pumpAndSettle();
    expect(calls, ['read:null', 'read:null', 'add:9:1', 'read:1']);
    expect(find.text('batchFavoriteResult'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

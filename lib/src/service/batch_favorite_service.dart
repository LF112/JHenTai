import '../model/favorite_account_page.dart';
import '../model/gallery_url.dart';

typedef LoadFavoritePage = Future<FavoriteAccountPage> Function({String? next, int? folder});
typedef BatchFavoriteResult = ({int added, int skipped, int unconfirmed});

class BatchFavoriteService {
  final LoadFavoritePage loadPage;
  final Future<void> Function(GalleryUrl gallery, int folder) add;
  final bool Function() isCurrentAccount;

  const BatchFavoriteService({required this.loadPage, required this.add, required this.isCurrentAccount});

  void _checkAccount() {
    if (!isCurrentAccount()) throw StateError('Favorites account changed');
  }

  Future<List<FavoriteFolder>> folders() async {
    _checkAccount();
    final page = await loadPage();
    _checkAccount();
    return page.folders;
  }

  Future<BatchFavoriteResult> save(
    Iterable<GalleryUrl> galleries, {
    required int folder,
    required String folderName,
    required void Function() onSaving,
  }) async {
    if (folder < 0 || folder >= 10) throw RangeError.range(folder, 0, 9);
    final selected = <int, GalleryUrl>{for (final gallery in galleries) gallery.gid: gallery};
    final existing = await _findExisting(selected.keys.toSet(), expectedFolder: folder, folderName: folderName);
    final pending = selected.values.where((gallery) => !existing.contains(gallery.gid));
    if (existing.length == selected.length) return (added: 0, skipped: existing.length, unconfirmed: 0);

    onSaving();
    final attempted = <int>{};
    for (final gallery in pending) {
      if (!isCurrentAccount()) break;
      attempted.add(gallery.gid);
      try {
        await add(gallery, folder);
      } catch (_) {
        // A write may have reached the server before the connection failed.
        // Do not retry it blindly or keep sending writes after the first error.
        break;
      }
    }

    Set<int> confirmed = {};
    if (attempted.isNotEmpty && isCurrentAccount()) {
      try {
        confirmed = await _findExisting(attempted, expectedFolder: folder, folderName: folderName, onlyInFolder: true);
      } catch (_) {
        // If verification fails, report these additions as unconfirmed.
      }
    }
    return (added: confirmed.length, skipped: existing.length, unconfirmed: selected.length - existing.length - confirmed.length);
  }

  Future<Set<int>> _findExisting(
    Set<int> selected, {
    required int expectedFolder,
    required String folderName,
    bool onlyInFolder = false,
  }) async {
    final seen = <int>{};
    final matches = <int>{};
    final cursors = <String>{};
    int? total;
    String? next;
    do {
      _checkAccount();
      final page = await loadPage(next: next, folder: onlyInFolder ? expectedFolder : null);
      _checkAccount();
      if (page.folders[expectedFolder].name != folderName) throw StateError('Favorite folder changed');
      final count = onlyInFolder ? page.folders[expectedFolder].count : page.folders.fold(0, (sum, folder) => sum + folder.count);
      total ??= count;
      if (count != total) throw StateError('Favorites changed during pagination');
      seen.addAll(page.gids);
      matches.addAll(page.gids.where(selected.contains));
      if (matches.length == selected.length) return matches;
      next = page.next;
      if (next != null && (!cursors.add(next) || (count > 0 && page.gids.isEmpty))) {
        throw StateError('Incomplete favorites pagination');
      }
    } while (next != null);
    if (seen.length != total) throw StateError('Incomplete favorites list');
    return matches;
  }
}

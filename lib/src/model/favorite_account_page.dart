import 'package:html/parser.dart' show parse;

import 'gallery_url.dart';

typedef FavoriteFolder = ({String name, int count});

/// Only parse the fields required for account-wide duplicate detection.
class FavoriteAccountPage {
  final List<FavoriteFolder> folders;
  final Set<int> gids;
  final String? next;

  const FavoriteAccountPage({required this.folders, required this.gids, this.next});

  static FavoriteAccountPage fromHtml(String html) {
    final document = parse(html);
    final tags = document.querySelectorAll('.nosel > .fp');
    // Same ten folders plus the aggregate entry as the standard Favorites page.
    if (tags.length != 11) {
      throw const FormatException('Invalid favorites page');
    }
    final folders = tags.take(10).map((tag) {
      final name = tag.querySelector('div:last-child')?.text.trim();
      final count = int.tryParse(tag.querySelector('div:first-child')?.text.trim().replaceAll(',', '') ?? '');
      if (name == null || name.isEmpty || count == null || count < 0) {
        throw const FormatException('Invalid favorite folder');
      }
      return (name: name, count: count);
    }).toList();

    final gids = <int>{};
    for (final (container, linkSelector) in [
      ('.itg.gltm', '.gl3m.glname > a'),
      ('.itg.gltc', '.gl3c.glname > a'),
      ('.itg.glte', '.gl1e > div > a'),
      ('.itg.gld', 'a'),
    ]) {
      final list = document.querySelector(container);
      if (list == null) {
        continue;
      }
      for (final link in list.querySelectorAll(linkSelector)) {
        final gallery = GalleryUrl.tryParse(link.attributes['href'] ?? '');
        if (gallery != null) {
          gids.add(gallery.gid);
        }
      }
    }

    final href = document.querySelector('#unext')?.attributes['href'];
    final next = href == null ? null : Uri.tryParse(href)?.queryParameters['next'];
    if (href != null && href != '#' && (next == null || !RegExp(r'^[\d-]+$').hasMatch(next))) {
      throw const FormatException('Invalid favorites pagination');
    }
    return FavoriteAccountPage(folders: folders, gids: gids, next: next);
  }
}

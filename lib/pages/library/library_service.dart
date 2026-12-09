import 'package:collection/collection.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:tsukuyomi/database/database.dart';
import 'package:tsukuyomi/pages/library/library_repository.dart';
import 'package:tsukuyomi/pages/source/source_repository.dart';

part 'library_service.g.dart';

/// 书架分组的图源信息
typedef LibrarySource = ({int id, String name});

@riverpod
Stream<List<DatabaseManga>> favoriteMangasStream(FavoriteMangasStreamRef ref) {
  return ref.watch(libraryRepositoryProvider).watchFavoriteMangas();
}

@riverpod
Set<({int source, String url})> favoriteMangaKeys(FavoriteMangaKeysRef ref) {
  final mangas = ref.watch(favoriteMangasStreamProvider.select((value) => value.valueOrNull ?? const []));
  return {for (final manga in mangas) (source: manga.source, url: manga.url)};
}

@riverpod
Future<Map<LibrarySource, List<DatabaseManga>>> favoriteMangasGroupBySource(FavoriteMangasGroupBySourceRef ref) async {
  final repository = ref.watch(sourceRepositoryProvider);
  final mangas = await ref.watch(favoriteMangasStreamProvider.future);
  if (mangas.isEmpty) return {};
  final groups = groupBy(mangas, (manga) => manga.source);
  final names = await repository.querySourceNames(groups.keys);
  return groups.map((id, mangas) => MapEntry((id: id, name: names[id] ?? '$id'), mangas));
}

import 'dart:convert';
import 'dart:developer';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tsukuyomi/constants/assets.dart';
import 'package:tsukuyomi/database/database.dart';
import 'package:tsukuyomi_source/tsukuyomi_source.dart';

class MockDatabase {
  MockDatabase._({required this.sources, required this.mangas});

  final List<DatabaseSource> sources;

  final List<MangaTableCompanion> mangas;
}

class MockSource {
  MockSource._({required this.name, required this.source, this.mangas, required this.enabled});

  factory MockSource.fromJson(Map<String, dynamic> json) => MockSource._(
    name: json['name'],
    source: json['source'],
    mangas: json['mangas'],
    enabled: json['enabled'],
  );

  final String name;

  final String source;

  final String? mangas;

  final bool enabled;

  late final id = name.hashCode;

  late final nameWithPath = '$name\n$source';

  Future<DatabaseSource> loadSource() async {
    final script = await rootBundle.loadString(source);
    return DatabaseSource(id: id, name: nameWithPath, source: base64.encode(utf8.encode(script)));
  }

  Future<List<MangaTableCompanion>> loadMangas() async {
    final path = mangas;
    if (path == null) return [];
    final decoded = jsonDecode(await rootBundle.loadString(path)) as List<dynamic>;
    return [for (final manga in decoded) MockManga.fromJson(manga).toInsertable(id)];
  }
}

class MockManga {
  MockManga._({
    required this.url,
    required this.title,
    required this.cover,
    required this.auto,
    required this.status,
    required this.description,
    required this.authors,
    required this.tags,
    required this.languages,
  });

  factory MockManga.fromJson(Map<String, dynamic> json) => MockManga._(
    url: json['url'],
    title: json['title'],
    cover: json['cover'],
    auto: json['auto'] == true,
    status: json['status'] == null ? null : SourceMangaStatus.fromJson(json['status']),
    description: json['description'],
    authors: (json['authors'] as List<dynamic>?)?.map((e) => SourceMangaAuthor.fromJson(e)).toList(),
    tags: (json['tags'] as List<dynamic>?)?.map((e) => SourceMangaTag.fromJson(e)).toList(),
    languages: (json['languages'] as List<dynamic>?)?.cast<String>(),
  );

  final String url;

  final String title;

  final String cover;

  final bool auto;

  final SourceMangaStatus? status;

  final String? description;

  final List<SourceMangaAuthor>? authors;

  final List<SourceMangaTag>? tags;

  final List<String>? languages;

  MangaTableCompanion toInsertable(int source) {
    return MangaTableCompanion.insert(
      source: source,
      url: url,
      title: title.trim(),
      cover: cover.trim(),
      favorite: const Value(true),
      auto: Value(auto),
      status: Value.absentIfNull(status),
      description: Value.absentIfNull(description),
      authors: Value.absentIfNull(authors),
      tags: Value.absentIfNull(tags),
      languages: Value.absentIfNull(languages),
    );
  }
}

Future<MockDatabase> getMockDatabase() async {
  try {
    final index = await _loadIndex();
    final decoded = jsonDecode(index) as List<dynamic>;
    final sources = decoded.map((e) => MockSource.fromJson(e as Map<String, dynamic>)).where((e) => e.enabled).toList();
    return MockDatabase._(
      sources: [for (final entry in sources) await entry.loadSource()],
      mangas: [for (final entry in sources) ...await entry.loadMangas()],
    );
  } catch (error, stackTrace) {
    log('Failed to load mock database', error: error, stackTrace: stackTrace);
    return MockDatabase._(sources: [], mangas: []);
  }
}

Future<String> _loadIndex() async {
  for (final path in const [Assets.sourcesIndex, Assets.exampleIndex]) {
    try {
      return await rootBundle.loadString(path);
    } on FlutterError {
      continue;
    }
  }
  log('Failed to load ${Assets.sourcesIndex} and ${Assets.exampleIndex}');
  return '[]';
}

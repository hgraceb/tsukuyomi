import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart'; // ignore: depend_on_referenced_packages

Future<Directory> useTemporaryDocumentsDirectory() async {
  final documents = await Directory.systemTemp.createTemp('tsukuyomi-download-');
  final paths = PathProviderPlatform.instance;
  PathProviderPlatform.instance = _DownloadPaths(documents.path);
  addTearDown(() async {
    PathProviderPlatform.instance = paths;
    await documents.delete(recursive: true);
  });
  return documents;
}

class _DownloadPaths extends PathProviderPlatform {
  _DownloadPaths(this.path);

  final String path;

  @override
  Future<String> getApplicationDocumentsPath() async => path;
}

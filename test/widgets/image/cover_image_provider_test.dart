import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/file.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi/widgets/image/cover_image_provider.dart';

import '../../fixtures/cover_cache.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (width, height, expected) in [
    (400, 300, (200, 150)),
    (200, 400, (100, 200)),
    (80, 120, (80, 120)),
  ]) {
    test('Decode a ${width}x$height cover without stretching or upscaling', () async {
      const url = 'https://example.test/cover.png';
      final image = await createTestImage(width: width, height: height);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final file = FileInfo(_ImageFile(data!.buffer.asUint8List()), FileSource.Cache, DateTime(2100), url);
      final cache = CoverCache(response: Stream.value(file));
      final provider = CoverImageProvider(CachedNetworkImageProvider(url, cacheManager: cache), size: const Size(100.0, 150.0));

      final frame = Completer<ImageInfo>();
      final stream = provider.resolve(ImageConfiguration.empty);
      final listener = ImageStreamListener((info, _) => frame.complete(info), onError: frame.completeError);
      stream.addListener(listener);
      addTearDown(() => stream.removeListener(listener));
      addTearDown(() => provider.evict());
      final info = await frame.future;
      addTearDown(info.dispose);
      expect((info.image.width, info.image.height), expected);
      expect(cache.requests, [url]);
    });
  }
}

class _ImageFile extends Fake implements File {
  _ImageFile(this.bytes);

  final Uint8List bytes;

  @override
  Future<Uint8List> readAsBytes() async => bytes;
}

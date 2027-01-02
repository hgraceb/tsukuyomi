import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sliver_tools/sliver_tools.dart';
import 'package:tsukuyomi/core/core.dart';
import 'package:tsukuyomi/extension/extension.dart';
import 'package:tsukuyomi/l10n/l10n.dart';
import 'package:tsukuyomi/pages/webview/webview_page.dart';
import 'package:tsukuyomi/widgets/widgets.dart';

import 'manga_controller.dart';

/// 漫画详情页面
class MangaPage extends ConsumerStatefulWidget {
  const MangaPage({super.key, required this.mangaId});

  final String mangaId;

  @override
  ConsumerState<MangaPage> createState() => _MangaPageState();
}

class _MangaPageState extends ConsumerState<MangaPage> {
  @override
  Widget build(BuildContext context) {
    final provider = mangaControllerProvider(widget.mangaId);
    final controller = ref.read(provider.notifier);

    return _MangaPageRefreshIndicator(
      provider: provider,
      controller: controller,
      builder: (scrollController) => TsukuyomiAsyncScaffold(
        provider: provider,
        scrollController: scrollController,
        scrollPhysics: const CustomBouncingScrollPhysics(start: false),
        sliverAppBar: (builder) => _MangaPageSliverAppBar(controller: controller, builder: builder),
        sliversBody: (builder) => [
          _MangaPageSliverBody(mangaId: widget.mangaId, controller: controller, builder: builder),
        ],
      ),
    );
  }
}

class _MangaPageRefreshIndicator extends ConsumerStatefulWidget {
  const _MangaPageRefreshIndicator({required this.controller, required this.builder, required this.provider});

  final MangaController controller;

  final TsukuyomiRefreshIndicatorBuilder builder;

  final ProviderBase<AsyncValue<MangaState>> provider;

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _MangaPageRefreshIndicatorState();
}

class _MangaPageRefreshIndicatorState extends ConsumerState<_MangaPageRefreshIndicator> {
  final _refreshIndicatorKey = GlobalKey<TsukuyomiRefreshIndicatorState>();

  @override
  void initState() {
    super.initState();
    // 如果章节数据列表为空则尝试自动刷新一次
    late final ProviderSubscription<AsyncValue<MangaState>> subscription;
    subscription = ref.listenManual(widget.provider, (previous, next) {
      final chapters = next.unwrapPrevious().valueOrNull?.chapters;
      if (chapters == null) return;
      if (chapters.isEmpty) _refreshIndicatorKey.currentState?.show();
      subscription.close();
    });
  }

  @override
  Widget build(BuildContext context) {
    return TsukuyomiRefreshIndicator(
      key: _refreshIndicatorKey,
      builder: widget.builder,
      onRefresh: widget.controller.refreshChapters,
    );
  }
}

class _MangaPageSliverAppBar extends StatelessWidget {
  const _MangaPageSliverAppBar({required this.controller, required this.builder});

  final MangaController controller;

  final SliverDataBuilder<MangaState> builder;

  Widget _buildBackground(Widget image) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 背景越宽、屏幕像素比越低，越需要模糊放大后的封面
        final scale = constraints.maxWidth / kDefaultMaxCoverWidth / MediaQuery.devicePixelRatioOf(context);
        final blur = ((scale - 1.0) * 2.0).clamp(0.0, 8.0);
        return ClipRect(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black, Colors.transparent],
              stops: [0.5, 1.0],
            ).createShader(rect),
            child: ImageFiltered(
              enabled: blur > 0.0,
              imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.clamp),
              child: Opacity(opacity: 0.2, child: image),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCover(Widget cover, Widget? image) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (image != null) _buildBackground(image),
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16.0, kToolbarHeight + 16.0, 16.0, 16.0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AspectRatio(
                aspectRatio: kCoverAspectRatio,
                child: Card(
                  margin: EdgeInsets.zero,
                  borderOnForeground: false,
                  clipBehavior: Clip.antiAlias,
                  child: cover,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = TsukuyomiLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    return builder(
      select: (state) => state.manga,
      data: (manga) => SliverStack(children: [
        SliverToBoxAdapter(
          child: SizedBox(
            height: MediaQuery.paddingOf(context).top + 260.0,
            child: MangaCoverImage(cover: manga.cover, url: manga.url, builder: _buildCover),
          ),
        ),
        TsukuyomiSliverAppBar(
          title: Text(manga.title),
          actions: [
            if (manga.url.httpUri case final url?) ...[
              IconButton(
                onPressed: () => WebViewPage.open(context, url),
                tooltip: l10n.webView,
                icon: const Icon(Icons.open_in_new),
              ),
            ],
            IconButton(
              onPressed: () => controller.toggleFavorite(manga),
              tooltip: manga.favorite ? l10n.removeFromLibrary : l10n.addToLibrary,
              color: manga.favorite ? colors.secondary : null,
              icon: LibraryBooksIcon(filled: manga.favorite),
            ),
          ],
        ),
      ]),
    );
  }
}

class _MangaPageSliverBody extends StatefulWidget {
  const _MangaPageSliverBody({required this.mangaId, required this.controller, required this.builder});

  final String mangaId;

  final MangaController controller;

  final SliverDataBuilder<MangaState> builder;

  @override
  State<StatefulWidget> createState() => _MangaPageSliverBodyState();
}

class _MangaPageSliverBodyState extends State<_MangaPageSliverBody> with SingleTickerProviderStateMixin {
  late AnimationController _iconController;
  late Animation<double> _iconAnimation;

  @override
  void initState() {
    super.initState();
    _iconController = AnimationController(duration: const Duration(milliseconds: 1500), vsync: this)..repeat(reverse: false);
    _iconAnimation = Tween(begin: 0.0, end: 1.0).animate(_iconController);
  }

  @override
  void dispose() {
    _iconController.dispose();
    super.dispose();
  }

  /// 获取章节副标题
  Widget _getChapterSubtitle(ThemeData theme, MangaChapter chapter) {
    final date = chapter.chapter.date, images = chapter.chapter.images, progress = chapter.chapter.progress;

    return Row(children: [
      if (date.isNotEmpty) Flexible(flex: 2, child: Text(date, overflow: TextOverflow.ellipsis)),
      if (chapter.enabled && images > 0 && progress > 0) ...[
        Flexible(
          flex: 1,
          child: Text(
            '${date.isNotEmpty ? ' · ' : ''}${progress.clamp(1, images)} / $images',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: theme.disabledColor),
          ),
        ),
      ],
    ]);
  }

  /// 获取章节列表项末尾显示的图标
  IconButton _getChapterTrailing(ThemeData theme, MangaChapter chapter) {
    // 下载完成
    if (chapter.downloaded == true) {
      return IconButton(
        icon: const Icon(Icons.check_circle_outline),
        onPressed: () {
          // TODO 显示删除下载的菜单选项
        },
      );
    }
    // 章节下载信息
    final download = chapter.download;
    if (download == null) {
      // 公开章节
      if (chapter.chapter.public) {
        return IconButton(
          icon: const DownloadCircleIcon(),
          onPressed: () => widget.controller.insertDownload(chapter.chapter),
        );
      }
      // 未公开章节
      return const IconButton(
        onPressed: null,
        icon: Icon(Icons.not_interested_outlined),
      );
    }
    // 章节下载进度
    final downloadPercent = chapter.downloadPercent;
    if (downloadPercent == null) {
      // 下载出错
      if (download.error != null) {
        return IconButton(
          color: theme.colorScheme.error,
          icon: const Icon(Icons.refresh_outlined),
          onPressed: () => widget.controller.retryDownload(download),
        );
      }
      // 等待下载
      return IconButton(
        icon: AnimatedWaitingDownloadIcon(animation: _iconAnimation),
        onPressed: () => widget.controller.deleteDownload(download),
      );
    }
    // 正在下载
    return IconButton(
      icon: AnimatedProgressCircleIcon(progress: downloadPercent),
      onPressed: () => widget.controller.deleteDownload(download),
    );
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(
      select: (state) => state.chapters,
      data: (chapters) => SliverPrototypeExtentList.builder(
        prototypeItem: const ListTile(title: Text(''), subtitle: Text('')),
        itemCount: chapters.length,
        itemBuilder: (context, index) {
          final data = chapters[index];
          final chapter = data.chapter;
          final theme = Theme.of(context);

          return InkWell(
            onTap: () {},
            child: TsukuyomiIconButtonListTile(
              enabled: data.enabled,
              textColor: 0 < chapter.images && chapter.images <= chapter.progress ? theme.disabledColor : null,
              title: Text(chapter.title, overflow: TextOverflow.ellipsis),
              subtitle: _getChapterSubtitle(theme, data),
              trailing: _getChapterTrailing(theme, data),
              onTap: () => context.pushNamed(TsukuyomiRouter.chapter.name, params: {
                'mangaId': widget.mangaId,
                'chapterId': '${chapter.id}',
              }),
            ),
          );
        },
      ),
    );
  }
}

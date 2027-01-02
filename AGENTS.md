## 参考项目

### 核心参考

- 修改应用的核心逻辑和页面布局前，若存在 `packages/tsukuyomi_sources/AGENTS.md`，先读取其中的参考项目说明并按需请求
- 修改 `packages/tsukuyomi_sources/` 前先完整读取并遵守其中的 `AGENTS.md`，通过 `assets/sources` 关联目录修改时同样适用
- 需要读取或者更新待办事项时，优先根据 `packages/tsukuyomi_sources/AGENTS.md` 指定的文件路径处理，未指定时再单独确认

### 方案调研

- 调研参考应用时，要沿调用链核对底层实现，涉及第三方库或框架时，查阅对应版本的源码，区分默认行为和自定义逻辑，如：

```markdown
// Bad
看到参考应用的封面和条漫使用同一个图片库，就认为两者的解码方式相同

// Good
检查图片请求和解码器的配置，确认封面沿用默认解码方式，条漫使用自定义解码器分条处理
```

- 评估第三方库或框架的用法时，先核对项目所用版本的官方示例，在首次建议中说明适用的做法及取舍，如：

```markdown
// Bad
发现插件没有历史变化回调，只建议轮询或等待插件更新

// Good
说明官方示例让后退按钮常驻，点击时才查询能否后退，代价是没有上一页时点击无反应
```

- 制作参考应用的交互预览时，核对触发时机、过渡效果和取消行为，在预览中注明简化或自行设定的部分，如：

```markdown
// Bad
只核对图标变化前后的颜色，自定渐变时长后标为参考应用原版

// Good
核对下拉和回推时的变色时机与动画曲线，将额外提供的固定时长标为自定义选项
```

- 确定方案前，先梳理其他页面和功能的关联需求，比较各场景的限制，明确哪些逻辑可以复用、哪些需求应单独处理，如：

```markdown
// Bad
只根据书架封面的大小确定所有图片的解码尺寸

// Good
书架和搜索都需要让封面铺满卡片，可以共用尺寸计算逻辑，阅读页还要支持放大看清文字，单独评估
```

- 制定或调整方案时，回顾已有调研结果，逐项核对参考应用的重要处理逻辑，明确哪些沿用、哪些调整或暂不采用，如：

```markdown
// Bad
调研时已发现参考应用对站点验证有独立处理，最终方案却只考虑 Cookie 的保存和共享

// Good
沿用站点验证识别，同一站点只打开一个验证窗口，用户确认后只重试原操作，后台任务暂不等待验证
```

- 根据实测结果确定方案时，核对测试条件与实际使用场景的差异，区分已验证的现象和尚未确认的原因，如：

```markdown
// Bad
关闭网页后退出应用正常，就认为应用的退出流程没有问题

// Good
在 Windows 发布版中分别测试两种退出顺序，先关闭网页再退出正常，网页仍打开时直接退出会崩溃，原因待查
```

### 功能取舍

- 设计功能或处理评审时，优先沿用参考应用在同一场景的做法，额外处理应有明确的项目需求或已确认的实际问题作为依据，如：

```markdown
// Bad
参考应用没有额外处理，只根据代码评审结果就在封面请求中按目标协议过滤 Referer，并自行接管重定向

// Good
结合参考应用的实际处理方式，拒绝评审结果中的过滤建议，封面请求直接使用作品网址的源地址作为 Referer，重定向交给 HTTP 客户端
```

```markdown
// Bad
把自己在调研时提出的按图源隔离 Cookie 当作已确认的需求

// Good
沿用参考应用的共享存储，按请求网址匹配 Cookie，同一图源使用多个账号的需求单独评估
```

- 即使评审指出的问题可以复现，也应结合触发频率和严重程度，权衡修复成本及对常用场景的影响，收益较低时可以不处理，如：

```markdown
// Bad
为了避免大字号下点击书名时误触重试按钮，调整所有封面的图标位置

// Good
误触后仍可点击封面进入详情，调整图标位置却会影响常用字号下的显示，因此保留原有布局
```

### 图源数据

- 主工程不使用任何真实图源的名称、网址、信息和样本，只放在 `packages/tsukuyomi_sources/`，复现问题只保留触发条件，如：

```markdown
// Bad
把报错的真实图源名直接写进宿主下载测试

// Good
用 Test:Source 验证源名中的半角冒号会被替换
```

## 文档格式

### HTML 文档

- 单文件模式、使用夜间模式显示、侧边栏显示可交互的文档目录、高亮显示代码块
- 如果有不同段落需要交叉引用，可以在鼠标悬浮时添加预览窗口，不要求全部显示，但尽可能地显示关联的核心内容
- 多用可视化的说明方式，如图表、图片、卡片、标签、流程图、树状图、预览图、可交互区域等等方式，不要一味地堆砌文本
- 如果涉及前端页面的改动或者影响可以显示页面预览图，不要求完全一比一还原，但是尽量和实际的布局还有颜色的处理差不多
- 按照不同的重要程度安排整体段落，比较次要的内容可以放后面或者适当用小字或者次要颜色显示，特殊显示不同进度相关内容

### AGENTS 文档

- 行内代码一般只放英文标识符、路径或代码，中文说明使用普通文本或中文引号，如：

```markdown
// Bad
`内容语言`使用`语言代码`

// Good
内容语言使用 `languageCode`
```

- 每一条规则都尽量配套单独的 Bad / Good 示例，不同的规则不要共用同一段示例，如：

```markdown
// Bad
- 第一条示例规则
- 第二条示例规则

// Good
- 第一条示例规则
​```dart
// Bad
// 第一条示例规则的错误示例

// Good
// 第一条示例规则的正确示例
​```
- 第二条示例规则
​```dart
// Bad
// 第二条示例规则的错误示例

// Good
// 第二条示例规则的正确示例
​```
```

- 示例只保留说明当前规则所需的内容，省略无关的命名约定和业务逻辑，例如演示列表判空时只写判断表达式：

```dart
// Bad
if (controller.state.items.isEmpty) return const SizedBox.shrink();

// Good
items.isEmpty
```

## 代码评审

### 问题分类

- 先对代码评审问题进行分类，区分当前改动导致的问题以及旧实现已有问题，如：

```markdown
// Bad
无差别处理所有代码评审问题

// Good
根据优先级评估哪些问题需要在当前分支处理、哪些问题可以立马接着开分支处理、哪些问题建议先记录到待办事项等后续处理
```

### 问题去重

- 先在待办事项列表中检查是否已经有相关待办，如果是完全一样的问题可以先列出等后续一起处理，如：

```
// Bad
待办事项列表中已经记录，还重复进行二次验证或处理

// Good
先在待办事项列表中检查是否已经有相关待办，已有待办等后续统一处理
```

## 版本兼容

### 数据迁移

- 当前开发阶段由维护者整体替换数据库，除非遇到以下命令无法覆盖的情况，否则不必考虑数据库迁移，如：

```dart
final migrator = createMigrator();
for (final table in allTables) {
  await migrator.deleteTable(table.actualTableName);
  await migrator.createTable(table);
}
```

```markdown
// Bad
内置作品改用首话 URL 时，要求编写迁移来合并旧库里的搜索记录并转移阅读进度

// Good
检查新库导入书目后，从搜索打开同一作品会命中已有记录；若此时仍产生重复记录，应当处理
```

### 其他迁移

- 如果有其他任何需要额外代码处理的新旧版本迁移内容，在实现前都要得到明确的答复再处理，如：

```markdown
// Bad
没有经过确认就开始实现新旧目录命名差异的兼容

// Good
先确认是否需要兼容再决定是否实现，比如没有需要兼容的目录的情况就不需要进行额外的代码处理
```

## 代码风格

### 核心规则

- 保持代码一致性，优先参考相近层级下的代码风格，遵守没有明文规定但是从现有代码可以推测出的默认代码风格，如：

```dart
// Bad
// 中文代码注释，末尾添加中文句号。

// Good
// 中文代码注释，默认不加末尾句号
```

```dart
// Bad: 在 eval 子目录的单元测试中使用 isNull 进行测试
await expectLater(() => eval(source), isNull);

// Good: 在 eval 子目录的单元测试中优先使用 println 进行测试，isNull 在此子目录一般不用于直接验证中间结果
await expectLater(() => eval(source), println([null]));
```

```dart
// Bad: 随机放置 class、riverpod、freezed 等定义的顺序
@freezed
class DownloadEnqueueResult with _$DownloadEnqueueResult {
  const factory DownloadEnqueueResult({
    @Default(0) int count,
  }) = _DownloadEnqueueResult;
}

@riverpod
DownloadService downloadService(DownloadServiceRef ref) {
  return DownloadService._(ref: ref);
}

class DownloadService {
  DownloadService._({required this.ref});

  final DownloadServiceRef ref;
}

// Good: 参考现有 class、riverpod、freezed 相关文件的定义顺序
class DownloadService {
  DownloadService._({required this.ref});

  final DownloadServiceRef ref;
}

@riverpod
DownloadService downloadService(DownloadServiceRef ref) {
  return DownloadService._(ref: ref);
}

@freezed
class DownloadEnqueueResult with _$DownloadEnqueueResult {
  const factory DownloadEnqueueResult({
    @Default(0) int count,
  }) = _DownloadEnqueueResult;
}
```

- 沿用 Flutter 组件自带的无障碍行为，只有需求明确要求支持屏幕阅读器时，才添加专用语义标签和朗读文案，如：

```dart
// Bad
Semantics(label: l10n.inLibrary, child: const LibraryBooksIcon())

// Good
const LibraryBooksIcon()
```

- 在多处或较深的组件树中使用主题颜色、本地化文案时，优先在当前作用域提取为局部变量，如：

```dart
// Bad
color: manga.favorite ? Theme.of(context).colorScheme.secondary : null,
tooltip: manga.favorite ? TsukuyomiLocalizations.of(context)!.removeFromLibrary : TsukuyomiLocalizations.of(context)!.addToLibrary,

// Good
final colors = Theme.of(context).colorScheme;
final l10n = TsukuyomiLocalizations.of(context)!;
// 构建详情按钮时
color: manga.favorite ? colors.secondary : null,
tooltip: manga.favorite ? l10n.removeFromLibrary : l10n.addToLibrary,
```

- 按钮和提示文案优先复用简短的通用名称，操作对象明确时省略页面或功能名称，如：

```dart
// Bad
tooltip: l10n.refreshWebPage, // 刷新网页

// Good
tooltip: l10n.refresh, // 刷新
```

### 方法顺序

- 静态方法单独成组，实例方法优先按私有方法、公有方法、重写方法分组排列，组件的生命周期方法集中放在 `build` 前，如：

```dart
// Bad
void clear() => _controller.clear();

@override
void dispose() => super.dispose();

void _search(String text) => widget.onSearch(text.trim());

@override
Widget build(BuildContext context) => TextField(controller: _controller, onSubmitted: _search);

// Good
void _search(String text) => widget.onSearch(text.trim());

void clear() => _controller.clear();

@override
void dispose() => super.dispose();

@override
Widget build(BuildContext context) => TextField(controller: _controller, onSubmitted: _search);
```

- Riverpod 控制器优先将初始化状态的 `build` 放在自定义方法之前，如：

```dart
// Bad
String _normalize(String text) => text.trim();

void search(String text) => state = _normalize(text);

@override
String build() => '';

// Good
@override
String build() => '';

String _normalize(String text) => text.trim();

void search(String text) => state = _normalize(text);
```

### 组件目录

- 与应用强关联的公共组件和配套文件放在 `lib/core/widgets/`，通用组件按功能放在 `lib/widgets/` 的对应子目录，如：

```dart
// Bad
// lib/widgets/widgets.dart
export 'icon/tsukuyomi_logo.dart';

// Good
// lib/core/core.dart
export 'widgets/tsukuyomi_logo.dart';

// lib/widgets/widgets.dart
export 'icon/icon_path.dart';
```

### 项目依赖

- 在 `pubspec.yaml` 中新增依赖时，参考相邻依赖的注释，用简短的中文说明核心功能，避免限定具体页面或使用场景，如：

```yaml
# Bad
# 封面加载流光
shimmer: 3.0.0

# Good
# 流光动画
shimmer: 3.0.0
```

### 页面控制

- Controller 内部使用的计数器和缓存可以放在私有实例字段中，页面需要展示的数据优先通过 `state` 发布和订阅，如：

```dart
// Bad
List<DatabaseChapter> chapters = []; // MangaController
final visibleChapters = ref.watch(provider.notifier).chapters; // MangaPage

// Good
List<DatabaseChapter> _chapters = []; // MangaController
final visibleChapters = ref.watch(provider.select((state) => state.valueOrNull?.chapters)); // MangaPage
```

- 优先通过 `select` 订阅 provider 实际使用的值，前后选值按 `==` 比较，普通列表即使内容相同，新建后也会触发更新，如：

```dart
// Bad
final mangas = ref.watch(favoriteMangasStreamProvider).valueOrNull ?? const [];

// Good
final mangas = ref.watch(favoriteMangasStreamProvider.select((value) => value.valueOrNull ?? const []));
```

- 异步操作后只需读取一次时用 `ref.read`，需要用 `ref.watch` 持续订阅时，确保发起订阅的 provider 尚未释放，如：

```dart
// Bad
final sourceId = await loadSourceId();
return ref.watch(sourceServiceProvider).getSourceOrNull(sourceId);

// Good
final sourceId = await loadSourceId();
return ref.read(sourceServiceProvider).getSourceOrNull(sourceId);
```

- Controller 按轮次分配从 1 开始的编号时，私有字段保存当前编号，优先递增再取本次的值，如：

```dart
// Bad
int _nextSearchId = 1;
// 开始搜索时
final searchId = _nextSearchId++;

// Good
int _searchId = 0;
// 开始搜索时
final searchId = ++_searchId;
```

- 页面状态由 Controller 的 `build()` 统一初始化时，沿用相邻字段的 `required` 写法，在构造状态时显式传入初始值，如：

```dart
// Bad
@Default(0) int customCount, // DebugScaffoldState
// build() 中构造状态时
return DebugScaffoldState(buildCount: buildCount, serviceCount: serviceCount);

// Good
required int customCount, // DebugScaffoldState
// build() 中构造状态时
return DebugScaffoldState(buildCount: buildCount, customCount: 0, serviceCount: serviceCount);
```

### 桥接声明

- 函数签名使用三引号字符串单独成行，与 `DartClass` 保持一致，如：

```dart
// Bad
List<DartDeclaration> get $mangaDetails {
  return [
    DartFunction('normalizeMangaLanguages', normalizeMangaLanguages, 'external List<String> normalizeMangaLanguages(Iterable<String> values);'),
  ];
}

// Good
DartFunction get _$normalizeMangaLanguages => DartFunction('normalizeMangaLanguages', normalizeMangaLanguages, '''
external List<String> normalizeMangaLanguages(Iterable<String> values);
''');

List<DartDeclaration> get $mangaDetails {
  return [
    _$normalizeMangaLanguages,
  ];
}
```

### 文档注释

- 说明类、方法或字段的用途时用 `///`，私有成员同样适用，解释实现细节时用 `//`，如：

```dart
// Bad
// 清除站点会话
void _clearSession() {
  /// 防止旧请求写回 Cookie
  _generation++;
  _cookies.clear();
}

// Good
/// 清除站点会话
void _clearSession() {
  // 防止旧请求写回 Cookie
  _generation++;
  _cookies.clear();
}
```

- 为通用组件、字段和常量写注释时，用简短的中文说明核心功能，避免限定具体页面或调用场景，如：

```dart
// Bad
/// 书架封面的最大宽度，搜索封面也按此宽度解码
const kDefaultMaxCoverWidth = 176.0;

// Good
/// 漫画封面默认最大逻辑像素宽度
const kDefaultMaxCoverWidth = 176.0;
```

- 文档注释只写一行简短说明，优先遵循代码即文档的风格，尽量不分段或者补充示例，也不把长说明压成一行，如：

```dart
// Bad
/// 内容语言
///
/// 当前漫画在该源中已知的正文语言代码，例如 `ja`、`zh-Hans`
/// 代码格式由 [normalizeMangaLanguages] 校验
final List<String>? languages;

// Good
/// 内容语言
final List<String>? languages;
```

- 为同组字段添加注释时，沿用相邻注释的句式和长度，意思同样清楚时优先对齐字数，如：

```dart
// Bad
/// 当前这次搜索的编号
required int searchId,

/// 正在搜索的漫画源
required Set<int> loadings,

// Good
/// 当前搜索轮次编号
required int searchId,

/// 正在搜索的漫画源
required Set<int> loadings,
```

### 类型推断

- 优先使用类型推断，只有无法推断或推断结果与预期不同时才显式指定类型，如：

```dart
// Bad
const double size = 24.0;
final double radius = size / 2;

// Good
const size = 24.0;
final radius = size / 2;
```

### 数字格式

- 类型为 `double` 且数值为整数时，优先使用 `.0` 表示浮点数，如：

```dart
// Bad
const EdgeInsets.all(20);

// Good
const EdgeInsets.all(20.0);
```

### 代码换行

- 方法和回调能写成单行表达式时优先用 `=>`，回调需要多行块体时，外层方法也用块体，如：

```dart
// Bad
void _hide() {
  setState(() => _visible = false);
}

// 赋值表达式会让 setState 的回调返回 Future
void _retry() => setState(() => _future = load());

// Good
void _hide() => setState(() => _visible = false);

void _retry() {
  setState(() {
    _future = load();
  });
}
```

- 单行代码的 `// ignore:` 注释统一放在对应代码行末尾，不单独换行，避免打断连续的 `import` 等语句，如：

```dart
// Bad
// ignore: depend_on_referenced_packages
import 'package:sqlite3/open.dart';

// Good
import 'package:sqlite3/open.dart'; // ignore: depend_on_referenced_packages
```

- 定义 Widget 字段时优先使用换行进行分割，增强代码的可阅读性，如：

```dart
// Bad
class Foo {
  Foo({required this.bar, required this.baz});

  final int bar;
  final String baz;
}

// Good
class Foo {
  Foo({required this.bar, required this.baz});

  final int bar;

  final String baz;
}
```

- 优先使用 ...[] 语法与组件内部的 if 进行配合使用对齐代码，增强代码的可阅读性，如：

```dart
// Bad
Row(
  children: [
    if (title case final title?)
      Text(title),
  ],
);

// Good
Row(
  children: [
    if (title case final title?) ...[
      Text(title),
    ],
  ],
);
```

- 优先使用 ...{} 语法与代码内部的 if 进行配合使用对齐代码，增强代码的可阅读性，如：

```dart
// Bad: for 和 if 的层级不易于阅读
return (
  positionalCallbacks: {
    for (var i = 0; i < positional.length; i++)
      if (positional[i].type is FunctionType) i,
  },
);

// Bad: 没有触发换行规则的时候为 i 添加了多余的 ...{} 层级显示
return (
  positionalCallbacks: {
    for (var i = 0; i < positional.length; i++) ...{
      if (positional[i].type is FunctionType) ...{
        i,
      },
    },
  },
);

// Good: 使用 ...{} 语法显示正确的层级
return (
  positionalCallbacks: {
    for (var i = 0; i < positional.length; i++) ...{
      if (positional[i].type is FunctionType) i,
    },
  },
);
```

- 在使用 ?: 表达式的时候尽量避免内联过长的判断或者处理导致多余的格式化换行，如：

```dart
// Bad
final catching = handler.start <= ip && ip < handler.end
    ? handler.catchings.firstWhereOrNull((catching) => catching.match(exit.error))
    : null;

// Good
final isInTryBody = handler.start <= ip && ip < handler.end;
final catching = isInTryBody ? handler.catchings.firstWhereOrNull((catching) => catching.match(exit.error)) : null;
```

- 在使用链式表达式的时候尽量避免内联过长的判断或者处理导致多余的格式化换行，如：

```dart
// Bad
final unsupportedClasses = declarations
    .where((e) => e.hasUnsupportedTypeRelations || hasUnsupportedSuperclassAlias(e))
    .map((e) => e.declaredElement)
    .toSet();

// Good
final unsupportedDeclarations = declarations.where((e) => e.hasUnsupportedTypeRelations || hasUnsupportedSuperclassAlias(e));
final unsupportedClasses = unsupportedDeclarations.map((e) => e.declaredElement).toSet();
```

- 链式调用的末尾方法需要多行参数时，优先提取接收对象或参数，避免链式调用和参数同时展开，如：

```dart
// Bad
final id = await container
    .read(mangaServiceProvider)
    .insertSourceManga(
      source,
      HttpSourceManga(url: 'url', name: 'title', cover: 'cover'),
    );

// Good
final service = container.read(mangaServiceProvider);
final id = await service.insertSourceManga(source, HttpSourceManga(url: 'url', name: 'title', cover: 'cover'));
```

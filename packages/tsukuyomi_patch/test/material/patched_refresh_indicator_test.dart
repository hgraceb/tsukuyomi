import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsukuyomi_patch/material.dart';

void main() {
  testWidgets('The arrow expands between 40% and 100% of the pull and follows the drag back', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await _pumpIndicator(tester, controller: controller, onRefresh: () async {});

    const start = Offset(200.0, 100.0);
    final gesture = await tester.startGesture(start);
    Future<double?> pullTo(double distance) async {
      await gesture.moveTo(start + Offset(0.0, distance));
      await tester.pump();
      return tester.widget<RefreshProgressIndicator>(find.byType(RefreshProgressIndicator)).value;
    }

    expect(await pullTo(40.0), closeTo(0.1, 0.001));
    expect(await pullTo(70.0), closeTo(0.186, 0.002));
    expect(await pullTo(99.0), closeTo(0.319, 0.002));
    expect(await pullTo(100.0), closeTo(0.33, 0.001));
    expect(await pullTo(70.0), closeTo(0.186, 0.002));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('The indicator fades both ways and vibrates each time the drag reaches the threshold', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final haptics = _recordHaptics(tester);
    await _pumpIndicator(tester, controller: controller, onRefresh: () async {});

    final gesture = await tester.startGesture(const Offset(200.0, 100.0));
    await gesture.moveBy(const Offset(0.0, 80.0));
    await tester.pump();
    expect(_indicatorOpacity(tester), closeTo(0.3, 0.01));
    expect(haptics, isEmpty);

    await gesture.moveBy(const Offset(0.0, 20.0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 75));
    expect(_indicatorOpacity(tester), closeTo(0.40, 0.01));
    await tester.pump(const Duration(milliseconds: 75));
    expect(_indicatorOpacity(tester), closeTo(0.65, 0.01));
    await gesture.moveBy(const Offset(0.0, 10.0));
    await tester.pump(const Duration(milliseconds: 150));
    expect(_indicatorOpacity(tester), 1.0);
    expect(haptics, ['HapticFeedbackType.selectionClick']);

    await gesture.moveBy(const Offset(0.0, -20.0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(_indicatorOpacity(tester), closeTo(0.65, 0.01));
    await tester.pump(const Duration(milliseconds: 150));
    expect(_indicatorOpacity(tester), closeTo(0.3, 0.01));
    expect(haptics, hasLength(1));

    await gesture.moveBy(const Offset(0.0, 20.0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(haptics, ['HapticFeedbackType.selectionClick', 'HapticFeedbackType.selectionClick']);
  });

  testWidgets('One drag can hide and reopen the indicator without scrolling the list', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    var refreshCount = 0;
    await _pumpIndicator(tester, controller: controller, onRefresh: () async => refreshCount++);

    final indicator = find.descendant(of: find.byType(PatchedRefreshIndicator), matching: find.byType(SizeTransition));
    final item = find.byKey(const ValueKey('item'));
    final itemTop = tester.getTopLeft(item).dy;
    final gesture = await tester.startGesture(const Offset(200.0, 100.0));
    await gesture.moveBy(const Offset(0.0, 200.0));
    await tester.pump();
    expect(tester.getSize(indicator).height, greaterThan(0.0));

    await gesture.moveBy(const Offset(0.0, -220.0));
    await tester.pump();
    expect(tester.getSize(indicator).height, 0.0);
    expect(controller.offset, 0.0);
    expect(tester.getTopLeft(item).dy, itemTop);
    expect(refreshCount, 0);

    await gesture.moveBy(const Offset(0.0, 220.0));
    await tester.pump();
    expect(tester.getSize(indicator).height, greaterThan(0.0));
    expect(controller.offset, 0.0);
    expect(tester.getTopLeft(item).dy, itemTop);
    expect(refreshCount, 0);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(refreshCount, 1);
  });

  testWidgets('Releasing at the resting position refreshes without pulling to the limit', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    var refreshCount = 0;
    await _pumpIndicator(tester, controller: controller, onRefresh: () async => refreshCount++);

    final gesture = await tester.startGesture(const Offset(200.0, 100.0));
    await gesture.moveBy(const Offset(0.0, 100.0));
    await tester.pump();
    expect(tester.getTopLeft(find.byType(RefreshProgressIndicator)).dy, closeTo(40.0, 0.01));

    await gesture.up();
    await tester.pumpAndSettle();
    expect(refreshCount, 1);
  });

  for (final distance in [90.0, 100.0]) {
    testWidgets('Inertial overscroll does not change the refresh decision: distance=$distance', (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      var refreshCount = 0;
      await _pumpIndicator(tester, controller: controller, onRefresh: () async => refreshCount++);

      final gesture = await tester.startGesture(const Offset(200.0, 100.0));
      await gesture.moveBy(Offset(0.0, distance));
      await tester.pump();

      // 模拟滚动结束前的惯性越界，不能计入手指下拉的距离
      final context = tester.element(find.byType(Scrollable));
      OverscrollNotification(metrics: controller.position, context: context, overscroll: -20.0).dispatch(context);
      await gesture.up();
      await tester.pumpAndSettle();

      expect(refreshCount, distance >= 100.0 ? 1 : 0);
    });
  }

  // 视口高 600，下拉 100 时指示器到达刷新停留位置
  for (final remaining in [165.0, 120.0, 100.0, 99.0, 50.0, 0.0]) {
    for (final frame in [8, 16]) {
      testWidgets('A fling uses the drag distance at release: remaining=$remaining, frame=${frame}ms', (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        var refreshCount = 0;
        await _pumpIndicator(tester, controller: controller, onRefresh: () async => refreshCount++);

        final gesture = await tester.startGesture(const Offset(200.0, 100.0));
        await gesture.moveBy(const Offset(0.0, 240.0));
        await tester.pump();

        // 快速上滑并立即松手，让列表进入惯性滚动
        final delta = Offset(0.0, (remaining - 240.0) / 5);
        var time = const Duration(milliseconds: 100);
        for (var i = 0; i < 5; i++) {
          time += const Duration(milliseconds: 8);
          await gesture.moveBy(delta, timeStamp: time);
          await tester.pump(const Duration(milliseconds: 8));
        }
        await gesture.up(timeStamp: time);
        await tester.pump();
        await tester.pump(Duration(milliseconds: frame));
        await tester.pumpAndSettle();

        expect(refreshCount, remaining >= 100.0 ? 1 : 0);
        expect(find.byType(RefreshProgressIndicator), findsNothing);
      });
    }
  }

  testWidgets('Calling show refreshes once without drag feedback', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final haptics = _recordHaptics(tester);
    var refreshCount = 0;
    await _pumpIndicator(tester, controller: controller, onRefresh: () async => refreshCount++);

    final state = tester.state<PatchedRefreshIndicatorState>(find.byType(PatchedRefreshIndicator));
    final refresh = state.show();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 75));
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    await tester.pump(const Duration(milliseconds: 85));
    expect(_indicatorOpacity(tester), 1.0);
    await tester.pumpAndSettle();
    await refresh;
    expect(refreshCount, 1);
    expect(haptics, isEmpty);
  });

  testWidgets('Calling show during a partial drag starts a new refresh each time', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final haptics = _recordHaptics(tester);
    var refreshCount = 0;
    await _pumpIndicator(tester, controller: controller, onRefresh: () async => refreshCount++);

    final state = tester.state<PatchedRefreshIndicatorState>(find.byType(PatchedRefreshIndicator));
    for (var i = 1; i <= 2; i++) {
      final gesture = await tester.startGesture(const Offset(200.0, 100.0));
      await gesture.moveBy(const Offset(0.0, 80.0));
      await tester.pump();
      final refresh = state.show();
      await tester.pumpAndSettle();
      await refresh;
      expect(refreshCount, i);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(refreshCount, i);
    }
    expect(haptics, isEmpty);
  });
}

double _indicatorOpacity(WidgetTester tester) {
  final opacity = find.descendant(of: find.byType(RefreshProgressIndicator), matching: find.byType(Opacity));
  return tester.widget<Opacity>(opacity).opacity;
}

List<String> _recordHaptics(WidgetTester tester) {
  final haptics = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments as String);
    return null;
  });
  return haptics;
}

Future<void> _pumpIndicator(WidgetTester tester, {required ScrollController controller, required Future<void> Function() onRefresh}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: PatchedRefreshIndicator(
          scrollController: controller,
          onRefresh: onRefresh,
          child: ListView(
            controller: controller,
            physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
            children: const [SizedBox(key: ValueKey('item'), height: 1200.0)],
          ),
        ),
      ),
    ),
  );
}

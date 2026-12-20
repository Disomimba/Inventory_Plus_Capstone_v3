import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inventory_plus/ui/widgets/hover_image_preview.dart';

void main() {
  const preview = ValueKey('hover-image-preview');

  Widget app(String url, {VoidCallback? onTap}) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: InkWell(
          onTap: onTap,
          child: HoverImagePreview(
            imageUrl: url,
            caption: 'Claw Hammer',
            child: const SizedBox(
              key: ValueKey('thumb'),
              width: 40,
              height: 40,
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('hovering the thumbnail opens the photo full screen', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(app('missing-photo.png', onTap: () => taps++));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey('thumb'))));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(preview), findsNothing, reason: 'waits briefly first');

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(preview), findsOneWidget);
    expect(find.text('Claw Hammer'), findsOneWidget);
    final size = tester.getSize(find.byKey(preview));
    expect(size, tester.view.physicalSize / tester.view.devicePixelRatio);

    // The preview doesn't block the row: a click still reaches it.
    await mouse.down(tester.getCenter(find.byKey(const ValueKey('thumb'))));
    await mouse.up();
    await tester.pump();
    expect(taps, 1);

    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(find.byKey(preview), findsNothing);
  });

  testWidgets('press and hold shows the photo on touch screens', (
    tester,
  ) async {
    await tester.pumpWidget(app('missing-photo.png'));
    final touch = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('thumb'))),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(preview), findsOneWidget);
    await touch.up();
    await tester.pump();
    expect(find.byKey(preview), findsNothing);
  });

  testWidgets('items without a photo show no preview', (tester) async {
    await tester.pumpWidget(app(''));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey('thumb'))));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(preview), findsNothing);
  });
}

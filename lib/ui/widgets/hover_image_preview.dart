import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

/// Wraps a small item thumbnail so its photo opens full screen while the
/// mouse rests on it, and closes as soon as the mouse leaves. On touch
/// screens, press and hold the thumbnail instead; letting go closes it.
///
/// The preview ignores the pointer, so taps on the row underneath (add to
/// cart, open details) keep working. Items without a photo show no preview.
class HoverImagePreview extends StatefulWidget {
  const HoverImagePreview({
    super.key,
    required this.imageUrl,
    required this.child,
    this.caption,
    this.delay = const Duration(milliseconds: 250),
  });

  final String imageUrl;
  final Widget child;

  /// Shown under the enlarged photo, usually the item name.
  final String? caption;

  /// How long the mouse must rest on the thumbnail before the preview opens,
  /// so moving the cursor across a list doesn't flash photos.
  final Duration delay;

  @override
  State<HoverImagePreview> createState() => _HoverImagePreviewState();
}

class _HoverImagePreviewState extends State<HoverImagePreview> {
  OverlayEntry? _entry;
  Timer? _timer;

  bool get _hasImage => widget.imageUrl.trim().isNotEmpty;

  @override
  void didUpdateWidget(covariant HoverImagePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) _hide();
  }

  @override
  void dispose() {
    _hide();
    super.dispose();
  }

  void _scheduleShow() {
    _timer?.cancel();
    _timer = Timer(widget.delay, _show);
  }

  void _show() {
    _timer?.cancel();
    if (_entry != null || !mounted || !_hasImage) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    _entry = OverlayEntry(
      builder: (_) => _FullScreenPreview(
        image: _imageProvider(widget.imageUrl.trim()),
        caption: widget.caption,
      ),
    );
    overlay.insert(_entry!);
  }

  void _hide() {
    _timer?.cancel();
    _timer = null;
    _entry?.remove();
    _entry = null;
  }

  static ImageProvider _imageProvider(String url) {
    if (kIsWeb || url.startsWith('http')) return NetworkImage(url);
    return FileImage(File(url));
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasImage) return widget.child;
    return MouseRegion(
      onEnter: (event) {
        // Touch "hovers" are handled by the long press below.
        if (event.kind == PointerDeviceKind.mouse) _scheduleShow();
      },
      onExit: (_) => _hide(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPressStart: (_) => _show(),
        onLongPressEnd: (_) => _hide(),
        onLongPressCancel: _hide,
        child: widget.child,
      ),
    );
  }
}

class _FullScreenPreview extends StatelessWidget {
  const _FullScreenPreview({required this.image, this.caption});

  final ImageProvider image;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final caption = this.caption?.trim();
    return Positioned.fill(
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          key: const ValueKey('hover-image-preview'),
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 140),
          builder: (context, value, child) =>
              Opacity(opacity: value, child: child),
          child: Material(
            type: MaterialType.transparency,
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.72),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: size.width * 0.9,
                            maxHeight: size.height * 0.82,
                          ),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image(
                                  image: image,
                                  fit: BoxFit.contain,
                                  loadingBuilder: (context, child, progress) =>
                                      progress == null
                                      ? child
                                      : const SizedBox(
                                          width: 160,
                                          height: 160,
                                          child: Center(
                                            child: CircularProgressIndicator(),
                                          ),
                                        ),
                                  errorBuilder: (context, error, stack) =>
                                      const SizedBox(
                                        width: 220,
                                        height: 140,
                                        child: Center(
                                          child: Text(
                                            'Photo could not be loaded',
                                            style: TextStyle(
                                              color: Color(0xFF756D67),
                                            ),
                                          ),
                                        ),
                                      ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (caption != null && caption.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          caption,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
